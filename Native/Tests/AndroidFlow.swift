import Foundation
@main struct AndroidFlow {
    static func main() throws {
        var state=""
        @discardableResult func step(_ key:String,_ index:Int=0,_ fields:[String:String]=[:]) throws -> [String:Any] {
            let data=try JSONEncoder().encode(fields)
            let input=String(decoding:data,as:UTF8.self)
            let result=hafi(state,key,Int32(index),input)!
            defer{free(result)}
            let response=try JSONSerialization.jsonObject(with:Data(String(cString:result).utf8)) as! [String:Any]
            state=response["session"] as! String
            return response
        }
        try step("start");try step("signup")
        try step("auth",0,["login":"+257 00000001","secret":"test"])
        let bad=try step("verify",0,["otp":"000000"])
        precondition(bad["route"] as! String=="otp")
        try step("verify",0,["otp":Market.otp])
        let fresh=try step("register",0,["first":"Test","last":"User"])
        precondition(fresh["signed"] as! Bool)
        try step("shop");try step("add")
        let generated=try step("generate",0,["name":"Window repair"])
        let labels=generated["blocks"] as! [[String:Any]]
        precondition(labels.contains{($0["title"] as? String)?.contains("AI suggested")==true})
        let values=["name":"Window repair","summary":"Glass","description":"Glass fitting","price":"10000","rate":"18.50"]
        try step("saveListing",0,values)
        try step("edit"); try step("saveListing",0,["price":"20000"])
        try step("toggle");try step("toggle")
        let shop=try step("shop")
        let store=try JSONDecoder().decode(Market.self,from:Data((shop["storage"] as! String).utf8))
        precondition(store.shop.listings[0].total==23700)
        try step("remove");try step("role",1);try step("details",0)
        try step("purchase")
        let invoice=try step("invoice",0)
        precondition((invoice["invoice"] as! [String]).count==10)
        try step("shop");try step("reports")
        for i in 0..<5 {try step("period",i)}
        try step("profile");try step("weekday",1);try step("month",1)
        try step("logout")
        let result=try step("auth",0,["login":"25700000001","secret":"test"])
        precondition(result["signed"] as! Bool)
        try step("ask")
        func desk(_ response:[String:Any])throws->Desk {
            let data=try JSONSerialization.data(withJSONObject:response["state"]!)
            return try JSONDecoder().decode(Desk.self,from:data)
        }
        let voice=try desk(step("dictated",0,["result":"Nahitaji fundi wa umeme leo"]))
        precondition(voice.draft.category=="Electrical" && voice.draft.urgency==1)
        try step("located",0,["result":"Kinama"])
        for i in 0...5 {try step("attached",0,["result":"test\(i).jpg","red":"200","green":"200","blue":"200"])}
        let photos=try desk(step("review"))
        precondition(photos.draft.photos.count==5)
        let removed=try desk(step("removePhoto",0,["address":"Home","qty":"3","low":"2000","high":"90000"]))
        precondition(removed.draft.photos.count==4 && removed.draft.address=="Home")
        let sent=try desk(step("submit"))
        precondition(sent.selected?.status=="Has responses" && sent.selected?.amount==3 && sent.selected?.photos?.count==4)
        try step("chat",0)
        try step("sendChat",0,["message":"When?"])
        let chat=try desk(step("back"))
        precondition(chat.selected?.quotes[0].chat==["When?"])
        try step("pick",0)
        let done=try desk(step("collect"))
        precondition(done.selected?.collected==true)
        try step("history")
        try step("ask")
        let review=try desk(step("submit",0,["askText":"forfait"]))
        precondition(!review.draft.question.isEmpty && review.page=="ask")
        print("Android bridge checks passed for registration, OTP, listing management, purchase and invoice, filters, availability, and returning login.")
    }
}
