import Foundation
import HafiKernel

struct ShopDetails:Codable,Equatable {
    var values=[String:String]()
    var logo:Attachment?,banner:Attachment?
    var days=[Int](),languages=[0],delivery=[Delivery.pickup,.seller,.rider]
    var status=1,business=false,withholding=false
    var billing=BillingProfile()
    var lastFour="",network=0,holder=""
    var audit=[String]()
    subscript(key:String)->String {
        get {values[key] ?? ""}
        set {values[key]=newValue.trimmingCharacters(in:.whitespacesAndNewlines)}
    }
    var fee:Int {Int(self["fee"]) ?? 0}
    var tax:Int {Listing.parseRate(self["rate"]) ?? TaxConfig.defaultVAT}
    var missing:[String] {
        let ready:[String:Bool]=["Name":!self["name"].isEmpty,"Category":!self["category"].isEmpty,
            "Logo":logo != nil,"Phone":Market.phoneOK(Market.identity(billing.phone)),
            "Location":!self["area"].isEmpty && !billing.address.isEmpty && !self["city"].isEmpty && !self["country"].isEmpty,
            "Working day":!days.isEmpty,"Payout":lastFour.count==4 && !holder.isEmpty]
        return ProfileConfig.required.filter{ready[$0] != true}
    }
    var completeness:String {
        let count=ProfileConfig.required.count
        let percent=100*(count-missing.count)/max(1,count)
        return "\(percent)% complete"+(missing.isEmpty ? "":" · Missing "+missing.joined(separator:", "))
    }
    var payout:String {lastFour.isEmpty ? "Not set":ShopService.networks[network]+" •••• "+lastFour}
    var methods:String {delivery.map{$0.rawValue}.joined(separator:" · ")}
}
enum ShopService {
    static let networks=["Lumicash","EcoCash"]
    static let statuses=["Active","Temporarily closed","Archived"]
    static func code(_ m:Market,_ owner:Int,_ key:String)->String {
        let base=String(format:"S%04d",owner+1)
        if let n=m.members[owner].branches?.firstIndex(where:{$0.id==key}) {return base+"B\(n+1)"}
        return base
    }
    static func get(_ m:Market,_ owner:Int,_ key:String=WalletService.primary)->ShopDetails {
        let member=m.members[owner],p=member.profile
        var d=member.shops?[key] ?? ShopDetails()
        if member.shops?[key]==nil {
            d["name"]=member.branches?.first{$0.id==key}?.name ?? p.name
            d["area"]=p.area;d["country"]="Burundi";d["city"]="Bujumbura"
            d["rate"]=String(Double(TaxConfig.defaultVAT)/100)
            d.days=p.days;d["start"]="8";d["end"]="19"
            d["year"]=String(Days.parts(p.opened ?? Days.today).year)
        }
        if key==WalletService.primary {
            d["name"]=p.name;d["area"]=p.area;d.days=p.days
            d.billing=p.billing;d["fee"]=String(p.deliveryFee ?? 0)
        }
        return d
    }
    static func provider(_ m:Market,_ id:Int,_ key:String)->Provider {
        var p=m.members[id].profile
        if key != WalletService.primary {
            let d=get(m,id,key)
            p.name=d["name"];p.area=d["area"];p.days=d.days;p.billing=d.billing;p.deliveryFee=d.fee
        }
        return p
    }
    static func open(_ m:Market,_ owner:Int,_ key:String=WalletService.primary)->Bool {
        let member=m.members[owner]
        guard member.active else{return false}
        // Legacy seed records are upgraded after the order fixtures are created.
        if member.shops==nil {return member.identity.isEmpty || owner==0}
        let d=get(m,owner,key)
        return d.status==0 && d.missing.isEmpty
    }
    static func save(_ m:inout Market,key:String,details:ShopDetails,number:String="",proof:String="",otp:String="",today:Int=Days.today)->String? {
        guard m.me.active,WalletService.shops(m).contains(where:{$0.id==key}) else{return "Shop unavailable."}
        let old=get(m,m.current,key)
        var d=details
        for (k,v) in details.values {d[k]=v}
        guard !d["name"].isEmpty,let start=Int(d["start"]),let end=Int(d["end"]),start>=0,end<=24,start<end,
              (0...999999999).contains(Int(d["fee"]) ?? -1),Listing.parseRate(d["rate"]) != nil,
              d["minimum"].isEmpty || (0...999999999).contains(Int(d["minimum"]) ?? -1),
              statuses.indices.contains(d.status),networks.indices.contains(d.network) else{return "Check shop name, hours, amounts and tax rate."}
        if !d["pin"].isEmpty {
            let xy=d["pin"].split(separator:",").compactMap{Double($0.trimmingCharacters(in:.whitespaces))}
            if d["pin"].split(separator:",",omittingEmptySubsequences:false).count != 2 || xy.count != 2 || !(-90...90).contains(xy[0]) || !(-180...180).contains(xy[1]) {return "Use latitude, longitude for the map pin."}
        }
        d.lastFour=old.lastFour;d.audit=old.audit
        let changed = !number.isEmpty || d.network != old.network || d.holder != old.holder
        if changed {
            if !old.lastFour.isEmpty && !((!proof.isEmpty && proof==m.me.verifier) || (otp==Market.otp && m.me.account.verified)){
                return "Verify payout changes with your password or phone code."
            }
            let digits=Market.identity(number)
            guard Market.phoneOK(digits) else{return "Re-enter a valid payout number."}
            d.lastFour=String(digits.suffix(4))
        }
        if !d.lastFour.isEmpty && ![d["name"],m.me.fullName].contains(where:{$0.caseInsensitiveCompare(d.holder) == .orderedSame}){
            return "Account holder must match the owner or business name."
        }
        if d.status==0 && !d.missing.isEmpty{return "Before publishing · "+d.completeness}
        if d.delivery.isEmpty && d.status==0{return "Choose at least one delivery method."}
        for (what,didChange) in [("Tax ID",d.billing.taxID != old.billing.taxID),("VAT registration",d.billing.vat != old.billing.vat),("Payout details",changed)] where didChange {
            d.audit.insert(Days.text(today)+" · "+what+" changed",at:0)
        }
        if key==WalletService.primary {
            m.shop.name=d["name"];m.shop.area=d["area"];m.shop.days=d.days
            m.shop.billing=d.billing;m.shop.deliveryFee=d.fee
        }else if let i=m.me.branches?.firstIndex(where:{$0.id==key}){
            m.me.branches?[i]=WalletService.Shop(id:key,name:d["name"])
        }
        if m.me.shops==nil {m.me.shops=[:]}
        m.me.shops?[key]=d
        return nil
    }
    // Public fields are an explicit allowlist, separate from the owner form.
    static func summary(_ m:Market,_ seller:Int,_ key:String)->[String] {
        let d=get(m,seller,key)
        let verified=m.members[seller].account.verified && Market.identity(d.billing.phone)==m.members[seller].account.phone
        return [statuses[d.status],d["short"],d["category"],d["sub"],d["summary"],d["description"],
            "Shop "+code(m,seller,key)+" · Since "+d["year"],
            d.languages.map{ProfileConfig.languages[$0]}.joined(separator:" · "),
            verified ? "✓ Phone verified":"",d.billing.phone,d["whatsapp"].isEmpty ? "":"WhatsApp "+d["whatsapp"],
            [d.billing.address,d["area"],d["city"],d["country"]].joined(separator:", "),d["pin"],d["serviceArea"],
            d["start"]+":00 – "+d["end"]+":00",d.methods,
            "Delivery fee · "+WalletService.money(d.fee),
            d["minimum"].isEmpty ? "":"Minimum · "+d["minimum"]+" FBu",
            d["response"].isEmpty ? "":"Responds in "+d["response"],
            d["lead"].isEmpty ? "":"Lead time · "+d["lead"]].filter{!$0.isEmpty}
    }
    static func chat(_ m:inout Market,_ seller:Int,_ key:String)->String? {
        guard seller != m.current,open(m,seller,key),!ChatService.blocked(m,seller) else{return nil}
        for room in ChatService.roomList(m) where room.seller==seller && room.buying && room.pending {
            let ask=m.desk.orders[room.order]
            if ask.orderOnly == true && ask.targetShop == key && ask.enquiryKey == nil { return room.id }
        }
        let id=UUID().uuidString,d=get(m,seller,key)
        let q=Quote(shop:d["name"],total:0,minutes:0,thread:id,seller:seller)
        let r=Request(part:"Shop enquiry · "+d["name"],amount:1,area:m.me.account.area,due:3,quotes:[q],orderOnly:true,key:UUID().uuidString,direct:seller,targetShop:key)
        m.desk.orders.append(r)
        return id
    }
}
