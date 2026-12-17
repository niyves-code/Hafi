import Foundation

// Store civil days as integer day numbers on the Bujumbura calendar (UTC+2).
enum Days {
    static let names = ["Mon","Tue","Wed","Thu","Fri","Sat","Sun"]
    static let months = ["Jan","Feb","Mar","Apr","May","Jun","Jul","Aug","Sep","Oct","Nov","Dec"]
    static let filters = ["Weekly","Monthly","3 Months","6 Months","Yearly"]
    static var today: Int { Int((Date().timeIntervalSince1970 + 7200) / 86400) }
    static var calendar: Calendar {
        var c = Calendar(identifier:.gregorian)
        c.timeZone = TimeZone(secondsFromGMT:0)!
        return c
    }
    static func date(_ d:Int) -> Date { Date(timeIntervalSince1970:Double(d)*86400) }
    static func day(_ y:Int,_ m:Int,_ d:Int) -> Int {
        Int(calendar.date(from:DateComponents(year:y,month:m,day:d))!.timeIntervalSince1970/86400)
    }
    static func parts(_ d:Int) -> (year:Int,month:Int,day:Int) {
        let c = calendar.dateComponents([.year,.month,.day],from:date(d))
        return (c.year!,c.month!,c.day!)
    }
    static func start(_ d:Int,_ offset:Int=0) -> Int {
        let c = parts(d)
        return day(c.year,c.month+offset,1)
    }
    static func weekday(_ d:Int) -> Int { ((d+3)%7+7)%7 }
    static func text(_ d:Int,monthOnly:Bool=false) -> String {
        let c = parts(d)
        return (monthOnly ? "" : "\(c.day) ") + months[c.month-1] + " \(c.year)"
    }
    static func period(_ index:Int,until d:Int) -> ClosedRange<Int> {
        let first:Int
        switch index {
        case 0: first = d-weekday(d)
        case 1: first = start(d)
        case 2: first = start(d,-2)
        case 3: first = start(d,-5)
        default: first = day(parts(d).year,1,1)
        }
        return first...d
    }
}

struct Listing: Codable, Equatable, Identifiable {
    var id = UUID().uuidString
    var name = "", summary = "", details = ""
    var rates:[ServiceRate]?
    var walletShop:String?
    var stock:Int?
    var remaining:Int {stock ?? OrderConfig.initialStock}
    // Last stock movement or seller confirmation, and the last freshness reminder. Epoch seconds.
    var stockChecked: Double?, stockReminded: Double?
    var unit:String?,discount:Int?
    var saleUnit:String {unit?.isEmpty==false ? unit!:(service ? "service":"item")}
    var price = 0, rate = 0 // BIF and basis points
    var service = true, available = true, enabled = true
    var photo:Attachment?
    var generated:Bool?
    // Set from the seller's offer or photo when the name alone doesn't identify the item.
    var category: String?, itemKey: String?
    // A new listing asks for its count. The legacy default appears only for older listings.
    var stockField: String { stock.map(String.init) ?? (name.isEmpty ? "" : String(remaining)) }
    var kind: String {service ? "Service" : "Goods"}
    var status:String { !enabled ? "Disabled" : bookable ? "Available" : "Unavailable" }
    var percent:String {rate%100 == 0 ? String(rate/100) : String(Double(rate)/100)}
    var net:Int {price-(discount ?? 0)}
    var tax:Int {TaxConfig.tax(net,rate)}
    var total:Int {net+tax}
    static func parseRate(_ raw:String)->Int? {
        let value=raw.replacingOccurrences(of:",",with:".")
        let parts=value.split(separator:".",omittingEmptySubsequences:false)
        guard (1...2).contains(parts.count),let a=Int(parts[0]),(0...100).contains(a) else{return nil}
        let tail=parts.count==2 ? String(parts[1]) : ""
        guard tail.count<=2,tail.allSatisfy({$0.isNumber}),let b=Int((tail+"00").prefix(2)),a*100+b<=10000 else{return nil}
        return a*100+b
    }
    var valid:Bool {
        [name,summary,details].allSatisfy{!$0.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty}
        && validRates && (0...999999999).contains(price) && (0...price).contains(discount ?? 0) && (0...10000).contains(rate)
    }
}

struct Provider: Codable, Equatable {
    var name:String, area:String
    var days:[Int] = [0,1,2,3,4]
    var listings:[Listing] = []
    var stars:Double?, km:Double?
    var deliveryFee:Int?,rideFee:Int?,vehicle:String?
    var billingInfo:BillingProfile?
    var avatar:Attachment?
    var sampleCounts:[Int]?, opened:Int?
    var reputation:String {
        guard let stars,let km else{return "New provider"}
        return "★ \(stars)  ·  \(km) km"
    }
    func open(_ date:Int)->Bool {days.contains(Days.weekday(date))}
    mutating func toggle(_ index:Int){
        if let i=days.firstIndex(of:index){days.remove(at:i)}else{days.append(index);days.sort()}
    }
}

struct Member: Codable, Equatable {
    var identity:String, verifier:String, first:String, middle:String, last:String
    var profile:Provider
    var desk = Desk(english:true)
    var blocked:Set<Int>?,reported:Set<Int>?
    var bookmarks:Set<Int>?, favorites:Set<Int>?
    var notifications = true
    var branches:[WalletService.Shop]?
    var details:AccountInfo?,shops:[String:ShopDetails]?,erased:Bool?
    var initials:String {
        [first,last].compactMap { name in
            name.trimmingCharacters(in:.whitespacesAndNewlines).first.map { String($0).uppercased() }
        }.joined()
    }
    var fullName:String {[first,middle,last].filter{!$0.isEmpty}.joined(separator:" ")}
}

struct Record: Codable, Equatable, Identifiable {
    var id:String, buyer:Int, seller:Int, provider:String, area:String, item:String, date:Int, amount:Int, tax:Int
    var issued:Bool, sample:Bool=false
    var cancelled:Bool?, rating:Int?, category:String?
    var askID:String?,billingLines:[BillLine]?,withheld:Int?
    var review:Review?, listingID:String?
    var outcome:String {cancelled==true ? "Cancelled · No charge":"Completed"+(rating.map{" · You rated \($0)/5"} ?? "")}
    var total:Int {cancelled==true ? 0:amount+tax-(withheld ?? 0)}
}

struct Summary {
    var range:ClosedRange<Int>
    var entries:[Record]
    var amount:Int {entries.reduce(0){$0+$1.amount}}
    var tax:Int {entries.reduce(0){$0+$1.tax}}
    var withholding:Int {entries.reduce(0){$0+($1.withheld ?? 0)}}
    var total:Int {amount+tax-withholding}
    var label:String {Days.text(range.lowerBound)+" – "+Days.text(range.upperBound)}
    var breakdown:[(String,Int)] {
        Dictionary(grouping:entries,by:{$0.provider+" · "+$0.area}).map{ key,items in
            (key,items.reduce(0){$0+$1.total})
        }.sorted{$0.0<$1.0}
    }
}

struct Market: Codable, Equatable {
    var wallet:WalletService?
    var orderStore:[Trade]?,cartStore:[CartItem]?,noticeStore:[OrderNotice]?
    var trades:[Trade] {get{orderStore ?? []} set{orderStore=newValue}}
    var basket:[CartItem] {get{cartStore ?? []} set{cartStore=newValue}}
    var orderNotices:[OrderNotice] {get{noticeStore ?? []} set{noticeStore=newValue}}
    var documentStore:[Bill]?
    var seedVersion:Int?
    static let otp = "123456"
    var members:[Member]
    var records:[Record] = []
    var current=0
    var me:Member {get{members[current]} set{members[current]=newValue}}
    var shop:Provider {get{me.profile} set{me.profile=newValue}}
    var desk:Desk {get{me.desk} set{me.desk=newValue}}
    var purchases:[Record] {records.filter{$0.buyer==current}}
    var visible:[(Int,Listing)] {
        members.indices.flatMap { i in
            members[i].profile.listings.filter{$0.enabled && members[i].active && (i==current || ShopService.open(self,i,$0.walletShop ?? WalletService.primary))}.map{(i,$0)}
        }
    }
    init(old:Desk?=nil, today:Int=Days.today) {
        members=[]
        installSeeds(today:today)
        if let old {members[0].desk=old}
    }
    static func identity(_ s:String)->String {
        let v=s.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
        if v.contains("@"){return v}
        guard v.allSatisfy({"0123456789 +()-".contains($0)}) else{return ""}
        return v.filter{$0.isNumber}
    }
    static func phoneOK(_ s:String)->Bool { (7...15).contains(s.count) && s.allSatisfy{$0.isNumber} }
    mutating func login(_ id:String,_ token:String)->Bool {
        AccountService.login(&self,id,token)
    }
    mutating func register(_ phone:String,_ token:String,_ names:[String])->Bool {
        let clean=names.map{$0.trimmingCharacters(in:.whitespacesAndNewlines)}
        guard Self.phoneOK(phone),!token.isEmpty,AccountService.lookup(self,phone)==nil,
              clean.count==3,!clean[0].isEmpty,!clean[2].isEmpty else{return false}
        current=members.count
        members.append(Member(identity:phone,verifier:token,first:clean[0],middle:clean[1],last:clean[2],profile:Provider(name:clean[0]+"’s shop",area:"Kinama",opened:Days.today)))
        me.details=me.account;me.shops=[:]
        return true
    }
    // Units held by placed orders whose stock is not taken yet. Unplaced drafts hold nothing.
    func reserved(_ listing: String, seller: Int? = nil, excluding order: String? = nil) -> Int {
        trades.filter {
            $0.seller == (seller ?? current) && $0.placed != nil && !$0.closed && !$0.stockTaken && $0.id != order
        }.reduce(0) { count, o in
            guard let i = o.listingIDs.firstIndex(of: listing), o.products.indices.contains(i) else { return count }
            return count + o.products[i].quantity
        }
    }
    // Ask, search, cart, checkout and payment all use this count.
    func unreserved(_ item: Listing, seller: Int, excluding order: String? = nil) -> Int {
        max(0, item.remaining - reserved(item.id, seller: seller, excluding: order))
    }
    func inUse(_ listing:String)->Bool {
        trades.contains{$0.seller==current && !$0.closed && $0.listingIDs.contains(listing) && ($0.completed==nil || $0.canReturn(OrderService.now))}
    }
    func canSave(_ listing:Listing)->Bool {
        guard listing.valid,listing.remaining>=reserved(listing.id) else{return false}
        if let id=listing.walletShop,me.branches?.contains(where:{$0.id==id}) != true {return false}
        if let old=shop.listings.first(where:{$0.id==listing.id}),old.service != listing.service && inUse(old.id) {return false}
        return true
    }
    mutating func save(_ listing:Listing) {
        guard canSave(listing) else{return}
        var saved = listing
        // A name that identifies a known item outranks an earlier photo or dictation clue.
        if let named = LocalAIProvider.item(in: saved.name) {
            saved.itemKey = named
            saved.category = AIService.category(saved.name)
        }
        // Saving goods from the editor confirms the stock count shown there.
        if !saved.service {
            saved.stockChecked = OrderService.now
        } else {
            saved.stockChecked = nil
            saved.stockReminded = nil
        }
        if let i = shop.listings.firstIndex(where: { $0.id == listing.id }) {
            shop.listings[i] = saved
        } else {
            shop.listings.insert(saved, at: 0)
        }
    }
    mutating func log(seller:Int,item:Listing,date:Int,issued:Bool=false,sample:Bool=false){
        let owner=members[seller].profile
        records.insert(Record(id:UUID().uuidString,buyer:current,seller:seller,provider:owner.name,area:owner.area,item:item.name,date:date,amount:item.net,tax:item.tax,issued:issued,sample:sample,billingLines:[BillLine(item)],listingID:item.id),at:0)
    }
    mutating func recordPickup(_ r:Request){
        guard let choice=r.chosen,r.quotes.indices.contains(choice) else{return}
        let q=r.quotes[choice]
        let doc=documents.first{$0.ask != nil && $0.ask==r.key && $0.kind != .credit}
        records.insert(Record(id:UUID().uuidString,buyer:current,seller:q.seller ?? -1,provider:q.shop,area:r.area,item:r.label,date:Days.today,amount:q.total-(q.tax ?? 0),tax:q.tax ?? 0,issued:doc?.issued != nil,category:r.category,askID:r.key,billingLines:doc?.lines,listingID:q.listingID),at:0)
    }
    func report(_ period:Int,sales:Bool=false,today:Int=Days.today)->Summary {
        let range=Days.period(period,until:today)
        return Summary(range:range,entries:InvoiceService.entries(self,range,sales:sales))
    }
}
