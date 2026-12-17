import Foundation
@testable import HafiAndroid
@testable import HafiLegacy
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
        func deskFromResponse(_ response:[String:Any])throws->Desk {
            let data=try JSONSerialization.data(withJSONObject:response["state"]!)
            return try JSONDecoder().decode(Desk.self,from:data)
        }
        try step("start");try step("signup")
        try step("auth",0,["login":"+257 00000001","secret":"test"])
        let bad=try step("verify",0,["otp":"000000"])
        precondition(bad["route"] as! String=="otp")
        try step("verify",0,["otp":Market.otp])
        let fresh=try step("register",0,["first":"Test","last":"User"])
        precondition(fresh["signed"] as! Bool)
        precondition(fresh["tabs"] as? [String]==["Ask","Requests","Shop","Profile","More"])
        precondition(fresh["initials"] as? String=="TU")
        for (key,index) in [("ask",0),("history",1),("shop",2),("more",4)] {
            let previous=try step(key)
            if key=="more" {
                let actions=(previous["blocks"] as! [[String:Any]]).compactMap{$0["action"] as? String}
                precondition(!actions.contains("profile") && actions.contains("settings") && actions.contains("logout"))
            }
            let profile=try step("profile")
            precondition(profile["tab"] as? Int==3 && profile["route"] as? String=="profile")
            precondition((profile["blocks"] as! [[String:Any]]).contains{$0["kind"] as? String=="calendar"})
            let back=try step("back")
            precondition(back["tab"] as? Int==index && back["route"] as? String==previous["route"] as? String)
        }
        try step("ask")
        try step("profile")
        let withAvatar=try step("attached",0,["result":"portrait.jpg"])
        precondition(withAvatar["avatar"] as? String=="portrait.jpg")
        let clearedAvatar=try step("removePhoto")
        precondition(clearedAvatar["avatar"] as? String=="")
        let afterEdit=try step("saveProfile",0,["first":"Alex"])
        precondition(afterEdit["tab"] as? Int==0 && afterEdit["initials"] as? String=="AU")
        let original=state
        try step("more");try step("settings");try step("changePassword")
        let next=UUID().uuidString
        try step("secureSave",0,["authProof":"test","nextProof":next,"matchProof":next,"valid":"1"])
        try step("phoneNumber");try step("phoneCode",0,["newNumber":"25700001112"])
        try step("phoneVerify",0,["otp":Market.otp])
        try step("profile");try step("profileImage",1,["result":"banner.jpg"])
        precondition(state.contains("banner.jpg"))
        try step("removeImage",1)
        precondition(!state.contains("banner.jpg"))
        try step("shop");try step("shops");try step("shopProfile")
        try step("profileImage",0,["result":"logo.jpg"])
        try step("shopStatus",0)
        let edited=try step("saveShop",0,["s.name":"Demo Goods","s.phone":"25700001112","s.address":"Kinama","s.category":"Goods","holder":"Demo Goods","destinationNumber":"25700012345"])
        let shopState=try JSONDecoder().decode(Market.self,from:Data((edited["storage"] as! String).utf8))
        precondition(ShopService.open(shopState,shopState.current) && !state.contains("25700012345"))
        let page=try step("reviews",shopState.current)
        precondition(!String(describing:page["blocks"]).contains("2345"))
        try step("more");try step("settings");try step("deleteWarning");try step("blockers");try step("deleteFinal")
        let pending=try step("deleteNow",0,["word":"DELETE","authProof":next])
        precondition(pending["route"] as? String=="grace")
        try step("logout")
        let reactivated=try step("auth",0,["login":"25700001112","secret":next])
        precondition(reactivated["route"] as? String=="grace")
        let restored=try step("restore")
        precondition(restored["route"] as? String=="core")
        state=original
        print("Android settings, media, reauthentication, publication, deletion and restore passed.")
        print("Five tabs, initials, calendar, Profile save, More menu and Back passed.")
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
        try step("remove");try step("role",1)
        let goods=store.visible.firstIndex{!$0.1.service && $0.0 != store.current}!
        let seller=store.visible[goods].0
        try step("details",goods)
        let cart=try step("purchase")
        precondition(cart["orderPage"] as! String=="cart")
        try step("o.more",0)
        try step("o.checkout",seller)
        try step("o.delivery",2)
        try step("o.tender",2)
        try step("o.pay",0,["destination":"Avenue de la Paix"])
        try step("o.token",1)
        let processing=try step("o.approvePayment")
        precondition(processing["progress"] as! Bool)
        let failed=try step("o.result")
        precondition(failed["orderPage"] as! String=="failed")
        try step("o.retry");try step("o.approvePayment")
        let success=try step("o.result")
        precondition(success["orderPage"] as! String=="success")
        let buyerLedger=try JSONDecoder().decode(Market.self,from:Data((success["storage"] as! String).utf8))
        precondition(buyerLedger.trades[0].payment.state == .held && buyerLedger.trades[0].delivery == .rider)
        precondition(!buyerLedger.trades[0].thread.isEmpty && buyerLedger.trades[0].products[0].quantity==2)
        try step("o.details")
        let invoice=try step("o.bill")
        precondition((invoice["invoice"] as! [String]).count==2)
        let reference=try step("billRef")
        precondition(reference["orderPage"] as? String=="detail")
        let reopened=try step("back")
        precondition(reopened["route"] as? String=="document")
        let originalOrder=try step("back")
        precondition(originalOrder["orderPage"] as? String=="detail")
        let linkedRoom=try step("o.chat")
        precondition(linkedRoom["route"] as? String=="chat")
        let fromRoom=try step("chatOrder")
        precondition(fromRoom["orderPage"] as? String=="detail")
        let roomAgain=try step("back")
        precondition(roomAgain["route"] as? String=="chat")
        try step("back")
        let refund=try step("o.cancel")
        let refunded=try JSONDecoder().decode(Market.self,from:Data((refund["storage"] as! String).utf8))
        precondition(refunded.trades[0].stage == .refunded && refunded.trades[0].credit != nil)
        try step("heart",seller);try step("bookmark",seller)
        let menu=try step("more")
        precondition((menu["blocks"] as! [[String:Any]]).contains{($0["action"] as? String)=="favorites"})
        let saved=try step("favorites")
        precondition((saved["blocks"] as! [[String:Any]]).contains{($0["title"] as? String)=="Ask again"})
        let again=try deskFromResponse(step("again",seller))
        precondition(again.draft.target==seller)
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
        // Clear the earlier Ask Again text before comparing dictation (append) to typing (replace).
        try step("interpret", 0, ["askText": "", "answer": ""])
        let askStart = state
        for request in [
            "2 bags of rice in Kinama today under 15000 FBu",
            "Deux sacs de riz à Kinama aujourd’hui, maximum 15000 BIF",
            "Nahitaji mifuko miwili ya mchele Kinama leo, bajeti 15000",
            "Nkeneye imifuko ibiri y’umuceri i Kinama uyu musi, 15000 FBu",
        ] {
            let spoken = try desk(step("dictated", 0, ["result": request]))
            state = askStart
            let typed = try desk(step("interpret", 0, ["askText": request]))
            precondition(typed.draft == spoken.draft && typed.draft.high == "15000")
            state = askStart
            let single = try desk(step("submit", 0, ["askText": request]))
            precondition(single.orders.count == typed.orders.count + 1 && single.page == "offers")
            precondition(single.selected?.budgetHigh == 15000 && single.selected?.unit == "bag")
            state = askStart
        }
        let matchView = try step("interpret", 0, ["askText": "Rice in Kinama"])
        let matchRow = (matchView["blocks"] as! [[String: Any]]).first {
            ($0["action"] as? String)?.hasPrefix("matchChat.") == true
        }!
        let action = matchRow["action"] as! String
        let enquiry = try step(action)
        precondition(enquiry["route"] as? String == "chat")
        let backToAsk = try desk(step("back"))
        precondition(backToAsk.page == "ask" && backToAsk.draft.text == "Rice in Kinama")
        let reopenedEnquiry = try desk(step(action))
        precondition(reopenedEnquiry.orders.count == backToAsk.orders.count)
        // Feature 4: sold-out mangoes show the seeded past seller. Consent opens an empty chat
        // with an editable prompt. Nothing is sent and nothing can be bought.
        state = askStart
        func blocks(_ response: [String: Any]) -> [[String: Any]] { response["blocks"] as! [[String: Any]] }
        let prompt = "This seller sold it before. Would you like to ask if they have more?"
        let mangoes = blocks(try step("interpret", 0, ["askText": "Mangoes in Kinama"]))
        precondition(mangoes.contains { $0["title"] as? String == "Nothing found right now" })
        precondition(
            mangoes.contains {
                $0["title"] as? String == "Odette Niyonzima" && ($0["detail"] as? String)?.contains(prompt) == true
            })
        precondition(!mangoes.contains { ($0["action"] as? String)?.hasPrefix("matchChat.") == true })
        let askMore = mangoes.first { ($0["action"] as? String)?.hasPrefix("pastSeller.") == true }!
        precondition(askMore["title"] as? String == "Ask if they have more")
        let pastChat = try step(askMore["action"] as! String)
        precondition(pastChat["route"] as? String == "chat")
        let pastBlocks = blocks(pastChat)
        precondition(
            pastBlocks.first { $0["action"] as? String == "message" }?["detail"] as? String
                == "Hello, do you have mango available now?")
        precondition(
            !pastBlocks.contains { $0["kind"] as? String == "bubble" || $0["action"] as? String == "acceptOffer" }
                && pastBlocks.contains { $0["title"] as? String == "Awaiting offer" })
        let backFromPast = try desk(step("back"))
        precondition(backFromPast.page == "ask" && backFromPast.draft.text == "Mangoes in Kinama")
        let askedAgain = try desk(step(askMore["action"] as! String))
        precondition(askedAgain.orders.count == backFromPast.orders.count)
        // With no history, the buyer is offered to edit the Ask or area instead.
        state = askStart
        let eggs = blocks(try step("interpret", 0, ["askText": "Eggs in Kinama"]))
        precondition(
            eggs.contains {
                $0["title"] as? String == "Nothing found right now"
                    && ($0["detail"] as? String)?.contains("Edit your Ask or try another area") == true
            } && !eggs.contains { ($0["action"] as? String)?.hasPrefix("pastSeller.") == true })
        // A missing neighbourhood is a question, not a stock miss.
        state = askStart
        let unplaced = blocks(try step("interpret", 0, ["askText": "Mangoes", "address": ""]))
        precondition(!unplaced.contains { $0["title"] as? String == "Nothing found right now" })
        // Buyer search shows the same fallback and returns to Shop from the chat.
        state = askStart
        try step("shop")
        try step("role", 1)
        let searched = blocks(try step("shopSearch", 0, ["query": "mangoes", "shopArea": "Kinama"]))
        precondition(searched.contains { $0["title"] as? String == "Nothing found right now" })
        let searchMore = searched.first { ($0["action"] as? String)?.hasPrefix("pastShop.") == true }!
        let searchChat = try step(searchMore["action"] as! String)
        precondition(
            searchChat["route"] as? String == "chat"
                && blocks(searchChat).first { $0["action"] as? String == "message" }?["detail"] as? String
                    == "Hello, do you have mango available now?"
        )
        let backToShop = try step("back")
        precondition(backToShop["route"] as? String == "shop")
        // Feature 5: a seller describes an offer. Fields fill, corrections stay, a missing count is
        // asked for, and nothing is saved until the seller confirms the summary.
        state = askStart
        func field(_ list: [[String: Any]], _ key: String) -> String? {
            list.first { $0["kind"] as? String == "field" && $0["action"] as? String == key }?["detail"] as? String
        }
        func titled(_ list: [[String: Any]], _ title: String) -> Bool {
            list.contains { $0["title"] as? String == title }
        }
        func market(_ response: [String: Any]) throws -> Market {
            try JSONDecoder().decode(Market.self, from: Data((response["storage"] as! String).utf8))
        }
        let shopBefore = try market(try step("shop")).shop.listings
        let editor = blocks(try step("add"))
        precondition(field(editor, "listingOffer") == "" && field(editor, "stock") == nil)
        precondition(
            editor.contains { $0["kind"] as? String == "tools" && $0["action"] as? String == "offer" }
                && titled(editor, "What are you selling?"))
        // Denied or cancelled dictation returns no transcript and changes nothing.
        let silent = blocks(try step("dictated"))
        precondition(field(silent, "name") == "" && titled(silent, "What are you selling?"))
        let french = blocks(try step("voiceLanguage", 1))
        precondition(french.contains { $0["action"] as? String == "offer" && $0["index"] as? Int == 1 })
        let filled = blocks(try step("dictated", 0, ["result": "Mangoes, 500 each"]))
        precondition(field(filled, "listingOffer") == "Mangoes, 500 each" && field(filled, "name") == "Mangoes")
        precondition(
            field(filled, "price") == "500" && field(filled, "unit") == "piece" && field(filled, "stock") == "")
        precondition(
            titled(filled, "How many are in stock?")
                && titled(filled, "AI suggested · name, price, unit, type. Check before saving."))
        let uncounted = blocks(
            try step("saveListing", 0, ["summary": "Fresh mangoes", "description": "Ripe mangoes from Kinama"]))
        precondition(
            uncounted.contains {
                $0["kind"] as? String == "error" && $0["title"] as? String == "How many are in stock?"
            })
        // A typed price is the seller's own and survives the next dictation.
        let corrected = blocks(try step("dictated", 0, ["result": "40 in stock", "price": "450"]))
        precondition(field(corrected, "price") == "450" && field(corrected, "stock") == "40")
        precondition(field(corrected, "listingOffer") == "Mangoes, 500 each 40 in stock")
        let confirmation = try step("saveListing")
        let reviewBlocks = blocks(confirmation)
        precondition(confirmation["route"] as? String == "editor" && !titled(reviewBlocks, "Save listing"))
        precondition(titled(reviewBlocks, "Check before saving · Mangoes · 450 BIF per piece · 40 in stock"))
        precondition(
            reviewBlocks.contains {
                $0["title"] as? String == "Confirm and save" && $0["action"] as? String == "saveListing"
            })
        let unconfirmed = try market(confirmation)
        precondition(unconfirmed.shop.listings == shopBefore)
        let editing = blocks(try step("keepEditing"))
        precondition(titled(editing, "Save listing") && !titled(editing, "Confirm and save"))
        try step("saveListing")
        let published = try step("saveListing")
        precondition(published["route"] as? String == "shop")
        let mango = try market(published).shop.listings.first { $0.name == "Mangoes" }!
        precondition(mango.price == 450 && mango.unit == "piece" && mango.stock == 40 && !mango.service)
        precondition(mango.itemKey == "mango" && mango.category == "Groceries" && mango.summary == "Fresh mangoes")
        // Back discards the draft.
        state = askStart
        try step("shop")
        try step("add")
        try step("dictated", 0, ["result": "Rice 2,000 per kg, 10 kg available"])
        let discarded = try step("back")
        let afterBack = try market(discarded)
        precondition(discarded["route"] as? String == "shop" && afterBack.shop.listings == shopBefore)
        // A photo alone names the item. A spoken item replaces that suggestion and raises a check.
        try step("add")
        let pictured = blocks(try step("attached", 0, ["result": "p.jpg", "nameHint": "rice.jpg"]))
        precondition(field(pictured, "name") == "Rice" && titled(pictured, "What is the price?"))
        let spoken = blocks(try step("dictated", 0, ["result": "Mangoes, 500 each"]))
        precondition(field(spoken, "name") == "Mangoes" && titled(spoken, "The photo looks like rice. Check the name."))
        print(
            "Android listing creation passed dictation, corrections, missing stock, review, confirmation, cancel and photos."
        )
        // Feature 6: rating a completed purchase changes the seller component and the order of the same Ask.
        state = askStart
        func shops(_ list: [[String: Any]]) -> [String] {
            list.compactMap { block in
                guard (block["action"] as? String)?.hasPrefix("matchChat.") == true,
                    let detail = block["detail"] as? String
                else { return nil }
                return detail.components(separatedBy: " · ").first
            }
        }
        func row(_ list: [[String: Any]], _ shop: String) -> String {
            list.first {
                ($0["action"] as? String)?.hasPrefix("matchChat.") == true
                    && ($0["detail"] as? String)?.hasPrefix(shop + " · ") == true
            }?["detail"] as? String ?? ""
        }
        // The seeded milk purchase belongs to the demo buyer. Use the same per-process demo identity as the store.
        try step("logout")
        let milkBuyer = try step("auth", 0, ["login": Market.email, "secret": Market().me.verifier])
        precondition(milkBuyer["signed"] as! Bool)
        try step("ask")
        let unratedMilk = blocks(try step("interpret", 0, ["askText": "Fresh milk in Kinama"]))
        precondition(shops(unratedMilk) == ["Laiterie Amahoro", "Ferme Ubuntu"])
        precondition(row(unratedMilk, "Ferme Ubuntu").hasPrefix("Ferme Ubuntu · No ratings"))
        try step("shop")
        try step("role", 1)
        try step("ordersBuyer")
        let completedOrders = blocks(try step("o.tab", 1))
        let milkOrder = completedOrders.first {
            $0["action"] as? String == "o.open" && ($0["title"] as? String)?.contains("Fresh milk") == true
        }!
        let milkDetail = blocks(try step("o.open", milkOrder["index"] as! Int))
        precondition(milkDetail.contains { $0["action"] as? String == "o.rate" && $0["title"] as? String == "Rate" })
        try step("o.rate")
        try step("stars", 4)
        try step("serviceStars", 4)
        let ratedOrder = try step("saveReview")
        precondition(ratedOrder["route"] as? String == "orders" && ratedOrder["orderPage"] as? String == "detail")
        let ratedBlocks = blocks(ratedOrder)
        precondition(
            ratedBlocks.contains { $0["action"] as? String == "o.rate" && $0["title"] as? String == "Edit rating" }
                && titled(ratedBlocks, "Your rating counts toward this shop’s ranking."))
        let milkStore = try market(ratedOrder)
        let milkReviews = milkStore.purchases.filter { $0.provider == "Ferme Ubuntu" && $0.review?.shop == 5 }
        precondition(milkReviews.count == 1)
        try step("ask")
        let ratedMilk = blocks(try step("interpret", 0, ["askText": "Fresh milk in Kinama"]))
        precondition(shops(ratedMilk) == ["Ferme Ubuntu", "Laiterie Amahoro"])
        precondition(row(ratedMilk, "Ferme Ubuntu").hasPrefix("Ferme Ubuntu · 5.0 ★ · 1 ratings"))
        // The public list shows the counted review. An open return removes it from the list and the stars.
        let ferme = milkStore.members.firstIndex { $0.profile.name == "Ferme Ubuntu" }!
        func reviewCards(_ list: [[String: Any]]) -> Int {
            list.filter { $0["kind"] as? String == "card" && ($0["title"] as? String)?.hasPrefix("Shop ") == true }
                .count
        }
        let listedReviews = blocks(try step("reviews", ferme))
        precondition(reviewCards(listedReviews) == 1 && titled(listedReviews, "5 ★   ·   1"))
        try step("shop")
        try step("role", 1)
        try step("ordersBuyer")
        let milkRow = blocks(try step("o.tab", 1)).first {
            $0["action"] as? String == "o.open" && ($0["title"] as? String)?.contains("Fresh milk") == true
        }!
        try step("o.open", milkRow["index"] as! Int)
        try step("o.return")
        let returnedMilk = blocks(try step("o.send", 0, ["reason": "Sour"]))
        precondition(titled(returnedMilk, "Rating paused while a return or dispute is open."))
        let hiddenReviews = blocks(try step("reviews", ferme))
        precondition(
            reviewCards(hiddenReviews) == 0
                && titled(hiddenReviews, "No ratings yet. Reviews appear after a completed purchase."))
        print("Android ratings passed a verified rating that moves the rated seller ahead in the same Ask.")
        state = askStart
        let unclear = try desk(step("attached", 0, ["result": "test.jpg"]))
        precondition(!unclear.draft.question.isEmpty)
        state = askStart
        try step("attached", 0, ["result": "test.jpg", "nameHint": "rice.png"])
        let photoOnly = try desk(step("submit", 0, ["address": "Kinama"]))
        precondition(photoOnly.selected?.itemKey == "rice" && photoOnly.page == "offers")
        state = askStart
        let voice = try desk(step("dictated", 0, ["result": "Nahitaji fundi wa umeme wiki hii"]))
        precondition(voice.draft.category == "Electrical" && voice.draft.urgency == 2)
        try step("located",0,["result":"Kinama"])
        for i in 0...5 {try step("attached",0,["result":"test\(i).jpg","red":"200","green":"200","blue":"200"])}
        let photos = try desk(step("interpret"))
        precondition(photos.draft.photos.count==5)
        let removed = try desk(
            step("removePhoto", 0, ["address": "Kinama · Home", "qty": "3", "low": "2000", "high": "90000"]))
        precondition(removed.draft.photos.count == 4 && removed.draft.address == "Kinama · Home")
        let sent=try desk(step("submit"))
        precondition(sent.selected?.status=="Has responses" && sent.selected?.amount==3 && sent.selected?.photos?.count==4)
        try step("chat",0)
        let linkedAsk=try desk(step("chatAsk"))
        precondition(linkedAsk.page=="offers" && linkedAsk.selected?.key==sent.selected?.key)
        let sameThread=try step("back")
        precondition(sameThread["route"] as? String=="chat")
        try step("sendChat",0,["message":"When?"])
        let chat=try desk(step("back"))
        precondition(chat.selected?.quotes[0].messages?.first?.body=="When?")
        let direct=try step("pick",0)
        precondition(direct["orderPage"] as! String=="checkout")
        try step("o.pay",0,["destination":"Kinama"])
        try step("o.approvePayment")
        let booked=try step("o.result")
        precondition(booked["orderPage"] as! String=="success")
        try step("history")
        try step("ask")
        let review=try desk(step("submit",0,["askText":"forfait"]))
        precondition(!review.draft.question.isEmpty && review.page=="ask")
        try step("history");try step("requestTabs",1)
        try step("filterCategory",1);try step("filterDistance",0);try step("filterUrgency",1)
        try step("respond",0)
        let response=try step("respondNow",0,["message":"I can help","offer":"12000"])
        precondition(response["route"] as! String=="chat")
        try step("newPrice",0,["offer":"10000"])
        try step("voiceNote",0,["result":"demo.m4a"])
        try step("attached",0,["result":"demo.jpg"])
        try step("located",0,["result":"Kinama"])
        try step("chats")
        let filtered=try step("findChat",0,["chatQuery":"Aline"])
        precondition((filtered["blocks"] as! [[String:Any]]).contains{($0["kind"] as? String)=="thread"})
        try step("openRoom",0)
        try step("reportUser")
        let blocked=try step("blockUser")
        precondition((blocked["blocks"] as! [[String:Any]]).contains{($0["title"] as? String)=="Messaging blocked"})
        // Use the same per-process demo identity as the store, including on clean checkouts.
        try step("logout")
        let demo=Market()
        let signedIn=try step("auth",0,["login":Market.email,"secret":demo.me.verifier])
        precondition(signedIn["signed"] as! Bool)
        try step("shop");try step("role",0);try step("listBills");try step("billStatus",1)
        let draft=try step("showDocument",0)
        precondition((draft["invoice"] as! [String]).isEmpty)
        func firstSale(_ result:[String:Any])throws->Bill {
            let books=try JSONDecoder().decode(Market.self,from:Data((result["storage"] as! String).utf8))
            return InvoiceService.list(books,sales:true).first{$0.reference=="DEMO-SALE-0"}!
        }
        try step("due",Days.today+14)
        let issued=try step("issue",0,["terms":"Due in two weeks","withholding":"200"])
        let doc=try firstSale(issued)
        precondition(doc.kind == .invoice && doc.total==106000 && doc.due==Days.today+14)
        let pdf=issued["invoice"] as! [String]
        precondition(pdf.count==2 && Data(base64Encoded:pdf[1])!.starts(with:Data("%PDF".utf8)))
        let partial=try firstSale(step("partialPayment",0,["received":"6000"]))
        precondition(partial.state == .partial && partial.balance==100000)
        let paid=try firstSale(step("payInFull"))
        precondition(paid.state == .paid && paid.balance==0)
        let credit=try firstSale(step("credit"))
        precondition(credit.original==doc.id && credit.total == -106000)
        try step("related")
        try step("documents");try step("createDocument")
        let manual=try step("draftOrder",0)
        precondition(manual["route"] as! String=="document" && (manual["invoice"] as! [String]).isEmpty)
        try step("shop");try step("role",1);try step("listBills");try step("billStatus",2)
        try step("showDocument",0)
        let translated=try step("billLanguage",1)
        precondition((translated["invoice"] as! [String]).count==2)
        let problem=try step("problem")
        precondition(problem["route"] as! String=="chat")
        try step("shop");try step("role",0);try step("ordersRider")
        try step("o.open",1);try step("o.job");try step("o.pickup")
        let rider=try step("o.advance")
        let delivered=try JSONDecoder().decode(Market.self,from:Data((rider["storage"] as! String).utf8))
        precondition(delivered.trades.contains{$0.rider==0 && $0.stage == .delivered})
        try step("ordersSeller");try step("o.open",0)
        let accepted=try step("o.accept")
        precondition((accepted["alerts"] as! [[String:Any]]).count==1)
        try step("ordersBuyer");try step("o.tab",1);try step("o.open",0)
        try step("o.rate");try step("stars",4);try step("serviceStars",3)
        try step("attached",0,["result":"review.jpg"])
        let rated=try step("saveReview",0,["review":"Very helpful"])
        let ratedStore=try JSONDecoder().decode(Market.self,from:Data((rated["storage"] as! String).utf8))
        precondition(ratedStore.purchases.contains{$0.review?.shop==5 && $0.review?.service==4 && $0.review?.photo?.file=="review.jpg"})
        try step("shop");try step("role",0);try step("add")
        let providerFields=["name":"Office rental","summary":"Quiet office","description":"Private room with Wi-Fi"]
        try step("chats",0,providerFields.merging(["scrollY":"540"]){a,_ in a})
        let backToListing=try step("back")
        precondition(backToListing["route"] as? String=="editor" && backToListing["restoreOffset"] as? Int==540)
        let refreshed=try step("refresh")
        precondition((refreshed["blocks"] as! [[String:Any]]).contains{$0["detail"] as? String=="Private room with Wi-Fi"})
        try step("newRate",0,providerFields)
        try step("rateType",1)
        try step("rateMode",1,["rateDays":"4","ratePrice":"10000","rateVAT":"18","rateNote":"Includes internet"])
        try step("saveRate")
        try step("newRate")
        try step("saveRate",0,["ratePrice":"5000","rateMin":"2","rateVAT":"0"])
        try step("toggleRate",1)
        let durationSave=try step("saveListing")
        let offerings=try JSONDecoder().decode(Market.self,from:Data((durationSave["storage"] as! String).utf8))
        let savedRate=offerings.shop.listings[0]
        precondition(savedRate.name=="Office rental" && savedRate.activeRates.count==1)
        precondition(savedRate.activeRates[0].amount()==47200 && savedRate.activeRates[0].note=="Includes internet")
        try step("role",1)
        let results=try step("rateFilter",2,["query":"equipment","priceLow":"80000","priceHigh":"90000"])
        let matching=(results["blocks"] as! [[String:Any]]).filter{($0["action"] as? String)=="details"}
        precondition(matching.count==1 && (matching[0]["detail"] as! String).contains("88 500 FBu / 3 days"))
        try step("details",matching[0]["index"] as! Int)
        let pricing=try step("purchase")
        precondition((pricing["blocks"] as! [[String:Any]]).contains{($0["title"] as? String)=="Total · 88 500 FBu"})
        try step("o.units",1)
        try step("o.pay",0,["destination":"Kinama"])
        try step("o.approvePayment")
        let paidDuration=try step("o.result")
        let receipts=try JSONDecoder().decode(Market.self,from:Data((paidDuration["storage"] as! String).utf8))
        let equipment=receipts.trades[0]
        precondition(equipment.periodLabel=="6 days" && equipment.total==177000)
        precondition(InvoiceService.get(receipts,equipment.bill!)?.lines.first?.quantity==6)
        try step("more")
        let alerts=try step("alerts")
        let notice=(alerts["blocks"] as! [[String:Any]]).first{$0["action"] as? String=="noticeOrder"}!
        let noticeID=(notice["items"] as! [String])[0]
        let target=try step("noticeOrder",0,["result":noticeID])
        let linked=receipts.notifiedOrder(noticeID)!
        precondition(target["orderPage"] as? String=="detail" && linked.id==equipment.id)
        let alertsAgain=try step("back")
        precondition(alertsAgain["route"] as? String=="alerts")
        let foreign=receipts.orderNotices.first{$0.user != receipts.current}!
        let denied=try step("noticeOrder",0,["result":foreign.id])
        precondition(denied["route"] as? String=="alerts" && receipts.notifiedOrder(foreign.id)==nil)
        // The demo shop's stale listing appears as a stock reminder that opens its editor and can be confirmed once.
        let stockRow = (denied["blocks"] as! [[String: Any]]).first { $0["action"] as? String == "noticeStock" }!
        precondition((stockRow["title"] as! String).contains("PVC elbow 25 mm"))
        // A sale earlier in this flow moved its stock, which answered that reminder. Age the dates by a week.
        precondition(!(denied["blocks"] as! [[String: Any]]).contains { $0["action"] as? String == "confirmStock" })
        var session = try JSONSerialization.jsonObject(with: Data(state.utf8)) as! [String: Any]
        var agedStore = session["market"] as! [String: Any]
        var members = agedStore["members"] as! [[String: Any]]
        var profile = members[0]["profile"] as! [String: Any]
        var listings = profile["listings"] as! [[String: Any]]
        let k = listings.firstIndex { $0["name"] as? String == "PVC elbow 25 mm" }!
        listings[k]["stockChecked"] = OrderService.now - OrderConfig.staleStock - 60
        listings[k].removeValue(forKey: "stockReminded")
        profile["listings"] = listings
        members[0]["profile"] = profile
        agedStore["members"] = members
        session["market"] = agedStore
        state = String(decoding: try JSONSerialization.data(withJSONObject: session), as: UTF8.self)
        let due = try step("alerts")
        precondition(
            (due["blocks"] as! [[String: Any]]).filter { $0["action"] as? String == "confirmStock" }.count == 1)
        let stockEditor = try step("noticeStock", stockRow["index"] as! Int)
        precondition(stockEditor["route"] as? String == "editor")
        let stockAlerts = try step("back")
        precondition(stockAlerts["route"] as? String == "alerts")
        let confirmRow = (stockAlerts["blocks"] as! [[String: Any]]).first {
            $0["action"] as? String == "confirmStock"
        }!
        let confirmed = try step("confirmStock", confirmRow["index"] as! Int)
        let confirmedBlocks = confirmed["blocks"] as! [[String: Any]]
        precondition(
            !confirmedBlocks.contains { $0["action"] as? String == "confirmStock" }
                && confirmedBlocks.contains { $0["action"] as? String == "noticeStock" })
        let stocked = try JSONDecoder().decode(Market.self, from: Data((confirmed["storage"] as! String).utf8))
        let elbow = stocked.members[0].profile.listings.first { $0.name == "PVC elbow 25 mm" }!
        precondition(stocked.current == 0 && !stocked.stockCheckDue(elbow.id))
        // A device notification for a stock notice opens the same editor.
        let stockNotice = stocked.orderNotices.first { $0.kind == .stockCheck && $0.user == 0 }!
        let tapped = try step("noticeOrder", 0, ["result": stockNotice.id])
        precondition(tapped["route"] as? String == "editor")
        try step("back")
        try step("shop");try step("role",0)
        let wallet=try step("ordersWallet")
        precondition(wallet["orderPage"] as? String=="wallet")
        let branch=try step("o.walletShop",2)
        precondition((branch["blocks"] as! [[String:Any]]).contains{$0["detail"] as? String=="Atelier Gihosha"})
        try step("o.walletShop",0)
        let history=try step("o.walletLog")
        let line=(history["blocks"] as! [[String:Any]]).first{$0["action"] as? String=="o.walletOrder"}!
        let sale=try step("o.walletOrder",line["index"] as! Int)
        precondition((sale["blocks"] as! [[String:Any]]).contains{$0["title"] as? String=="Seller receives"})
        let returnedLog=try step("back")
        precondition(returnedLog["orderPage"] as? String=="walletLog")
        try step("back");try step("o.walletStatement")
        let previous=try step("o.walletMonth",1)
        precondition((previous["blocks"] as! [[String:Any]]).contains{($0["detail"] as? String)?.contains("HF-GH-104")==true})
        try step("back");try step("o.walletSettle")
        let invalidPhone=try step("o.walletConfirm",0,["walletPhone":""])
        precondition((invalidPhone["blocks"] as! [[String:Any]]).contains{$0["kind"] as? String=="error"})
        try step("o.walletNetwork",1)
        let cleared=try step("o.walletConfirm",0,["walletPhone":BillingParty(receipts.me).phone])
        let settled=try JSONDecoder().decode(Market.self,from:Data((cleared["storage"] as! String).utf8))
        precondition(WalletService.balance(settled).owed==0 && WalletService.history(settled).last!.kind == .settlement)
        try step("o.walletWithdraw")
        let payout=try step("o.walletConfirm")
        let paidOut=try JSONDecoder().decode(Market.self,from:Data((payout["storage"] as! String).utf8))
        precondition(WalletService.balance(paidOut).net==0 && WalletService.history(paidOut).last!.kind == .payout)
        let ownerRoot=try step("back")
        precondition(ownerRoot["route"] as? String=="shop")
        try step("reports")
        for i in Days.filters.indices {
            let report=try step("period",i)
            let rows=report["blocks"] as! [[String:Any]]
            precondition(rows.contains{$0["title"] as? String=="Net earnings"})
        }
        let spending=try step("sales",0)
        precondition(!(spending["blocks"] as! [[String:Any]]).contains{$0["title"] as? String=="Hafi commission"})
        print("Android wallet navigation, monthly statements, mobile money transfers and seller reports passed.")
        print("Back, linked orders, invoice reference, chat, draft restore, refresh and private alerts passed.")
        print("Android duration setup, daily calculation, filters, checkout and invoice passed.")
        print("Android goods, service, Ask payment, decline and retry, refund, rider and seller passed.")
        print("Android billing passed for seller and buyer, PDF, payments, credits, manual draft and problem chat.")
        print("Android favorites, reviews, nearby filters, seller chat, media actions, offer, moderation and search passed.")
        print("Android past sellers passed for Ask and search, consent, prefilled chat, no history and missing area.")
        print("Android bridge checks passed for registration, OTP, listing management, purchase and invoice, filters, availability, and returning login.")
    }
}
