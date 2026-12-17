import Foundation
import HafiKernel

// Shared field catalogue. Payment details never enter the general-purpose form.
extension ShopDetails {
    static let sections=["General data","Contact and location","Operations","Legal and tax · Private","Payout · Private","Verification and status","Audit history · Private"]
    static let fields:[[(String,String)]]=[
        [("name","Shop name"),("short","Short / search name"),("category","Category"),("sub","Sub-categories"),("summary","Short description"),("description","Full description"),("year","Year started")],
        [("phone","Shop phone"),("whatsapp","WhatsApp (optional)"),("email","Private email (optional)"),("address","Street address"),("area","Neighbourhood"),("city","City"),("country","Country"),("pin","Map pin · latitude, longitude"),("serviceArea","Service radius (km) or neighbourhoods")],
        [("start","Opening hour · 0–23"),("end","Closing hour · 1–24"),("fee","Seller delivery fee (FBu)"),("minimum","Minimum order (FBu, optional)"),("response","Typical response time"),("lead","Typical lead time")],
        [("registration","Registration number (optional)"),("tin","Tax identification number (TIN)"),("rate","Default listing tax (%)"),("terms","Invoice notes and terms")]
    ]
    func field(_ key:String)->String {
        switch key {
        case "phone":return billing.phone
        case "address":return billing.address
        case "tin":return billing.tin
        case "terms":return billing.terms
        default:return self[key]
        }
    }
    mutating func edit(_ key:String,_ text:String){
        switch key {
        case "phone":billing.phone=text
        case "address":billing.address=text
        case "tin":billing.tin=text
        case "terms":billing.terms=text
        default:values[key]=text
        }
    }
    mutating func toggle(_ key:String,_ index:Int) {
        switch key {
        case "lang":if languages.contains(index){languages.removeAll{$0==index}}else{languages.append(index)}
        case "days":if days.contains(index){days.removeAll{$0==index}}else{days.append(index)}
        case "delivery":
            let method=Delivery.allCases[index]
            if delivery.contains(method){delivery.removeAll{$0==method}}else{delivery.append(method)}
        case "business":business.toggle()
        case "vat":billing.vat.toggle()
        case "withholding":withholding.toggle()
        default:break
        }
    }
    func badges(_ a:AccountInfo)->String {
        (a.verified && Market.identity(billing.phone)==a.phone ? "✓ Phone verified":"Phone unverified")+" · ID and business verification coming soon"
    }
}
extension AccountService {
    static func language(_ m:inout Market,_ index:Int) {
        m.me.account.language=index
        if m.desk.english != (index != 1){m.desk.perform("language")}
        m.desk.preferredLanguage=index
        m.desk.draft.language=index
    }
    static func reset(_ m:inout Market,phone:String,otp:String,new:String,confirm:String,valid:Bool)->String? {
        guard let id=lookup(m,phone),m.members[id].account.phone==Market.identity(phone) else{return "Use your verified phone number."}
        let previous=m.current
        defer {m.current=previous}
        m.current=id
        return change(&m,current:"",new:new,confirm:confirm,valid:valid,resetOTP:otp)
    }
}
