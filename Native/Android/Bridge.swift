import Foundation
@testable import HafiLegacy

// Only presentation state goes on the Back stack. Restoring a screen must
// never roll back a payment, read flag or other change to the marketplace.
private struct ReturnPoint:Codable {
    var page:String,corePage:String,current:Int,selected:Int,thread:String
    var draft:[String:String],flow:OrderFlow,billID:String,returnToOrder:Bool
    var offset:Int, destination="", entry=""
}
private struct Screen: Codable {
    var trail=[ReturnPoint]()
    var restoreOffset:Int?
    var returning:Bool {
        guard let last=trail.last,last.destination==page else{return false}
        return page != "orders" || flow.page==last.entry || flow.page=="detail" && last.entry=="checkout"
    }
    var flow=OrderFlow(),returnToOrder=false
    var market:Market
    var billingSales=false,billFrench=false,billID="",verified=""
    var paymentMethod=PayMethod.cash,billFilters=BillFilter()
    var due:Int?
    var shopEdit=ShopDetails(),branch=WalletService.primary,publicKey=WalletService.primary
    var resetOutside=false,reasonIndex=0,feedback=""
    var pendingNumber=""
    var page="signin",buyer=false, sales=false,period=4, month=Days.start(Days.today)
    var draft=[String:String]()
    var phone="",token="",error=""
    var listing=Listing()
    // Unsaved suggestions from the seller's offer. Saving them needs one explicit confirmation.
    var offer = ListingDraft()
    var reviewing = false
    var rateEdit:RateDraft?,pricingID:String?
    var priceFilter=RateFilter()
    var shopArea: String?
    var thread="",chatOrigin="core",chatQuery="",jobID="",slot=0
    var filters=NearbyFilters()
    var requestTabs:Block {Block("choice","","","requestTabs",["My Asks","Nearby Asks"],page=="nearby" ? 1:0)}
    var selected=0
    var shopQuery="", reviewOrigin="shop", reviewedShop=0
    var rating=0,serviceRating=0, reviewPhoto:Attachment?
    var origin="more"
    var signed:Bool { !["signin","signup","otp","names","grace"].contains(page) && !resetOutside }
    var core:Desk {get{market.desk} set{market.desk=newValue}}
    var tab:Int {
        if ["chat","chats","nearby","response"].contains(page){return 1}
        if page=="profile"{return 3}
        if page=="core" {return core.tab}
        if ["historyBills","reports","invoice"].contains(page) {return origin=="more" ? 4:2}
        if ["more","alerts","settings","favorites","phoneNumber","phoneCode","emailEdit","changePassword",
            "resetPhone","resetCode","help","reportIssue","termsPage","privacyPage","deleteWarning","blockers","deleteFinal"].contains(page) {return 4}
        return 2
    }
    var back:String {
        if page=="grace"{return "logout"}
        if resetOutside{return "signin"}
        if returning {return "pop"}
        switch page {
        case "rateEditor":return "cancelRate"
        case "orders":return flow.back ? "o.back":"shop"
        case "documents":return "shop"
        case "document","unbilled":return returnToOrder ? "resumeOrder":"documents"
        case "orderRef":return "document"
        case "response":return "nearby"
        case "chat":return "conversationBack"
        case "reviews":return "reviewsBack"
        case "rating":return "ratingBack"
        case "favorites":return "more"
        case "signin":return "exit"
        case "signup":return "signin"
        case "otp":return "signup"
        case "names":return "otp"
        case "details","editor":return "shop"
        case "invoice":return "historyBills"
        case "profile","reports","historyBills":return origin
        case "alerts","settings":return "more"
        case "core":return core.page=="ask" ? "exit":core.page=="offers" ? "history":core.page=="quote" ? "shop":"ask"
        default:return "ask"
        }
    }
    var invoice:Record? {market.purchases.indices.contains(selected) ? market.purchases[selected]:nil}
    mutating func handleAsk(_ key:String,_ index:Int,_ inputs:[String:String])->Bool {
        var d=core.draft
        if let text=inputs["askText"]{d.text=text}
        if let answer=inputs["answer"]{d.answer=answer}
        if let address=inputs["address"],address != d.address{d.address=address;d.edit("Location")}
        if let qty=inputs["qty"],qty != d.quantity{d.quantity=qty;d.edit("Quantity")}
        if let value = inputs["low"], value != d.low {
            d.low = value
            d.edit("Minimum budget")
        }
        if let value = inputs["high"], value != d.high {
            d.high = value
            d.edit("Maximum budget")
        }
        switch key {
        case "dictated":d.text=[d.text,inputs["result"] ?? ""].filter{!$0.isEmpty}.joined(separator:" ")
        case "located":d.address=inputs["result"] ?? "";d.edit("Location")
        case "attached":if d.photos.count<5,let photo=attachment(inputs){d.photos.append(photo)}
        case "removePhoto":if d.photos.indices.contains(index){d.photos.remove(at:index)}
        case "voiceLanguage":d.language=index
        case "category":d.category=AIService.categories[index];d.edit("Category")
        case "urgency":d.urgency=index;d.edit("Urgency")
        default:break
        }
        core.warning = ""
        if key == "submit" {
            market.submit(d)
        } else {
            if !d.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !d.photos.isEmpty
                || !d.reviewed.isEmpty
            {
                AIService.suggest(&d)
            }
            core.draft = d
        }
        if key.hasPrefix("matchChat.") {
            let id = String(key.dropFirst("matchChat.".count))
            if let room = ChatService.enquire(&market, id: id) {
                thread = room
                chatOrigin = "core"
                page = "chat"
                draft = [:]
            } else {
                core.warning = "Listing unavailable. Try another seller."
            }
            return true
        }
        if key.hasPrefix("pastSeller.") {
            let id = String(key.dropFirst("pastSeller.".count))
            openPastSeller(ChatService.askPastSeller(&market, id: id, draft: core.draft), core.draft, origin: "core")
            if page != "chat" { core.warning = "This seller is no longer available. Review your Ask." }
            return true
        }
        return [
            "interpret", "dictated", "located", "attached", "removePhoto", "voiceLanguage", "category", "urgency",
            "submit",
        ].contains(key)
    }
    // The buyer consented by tapping. The prompt waits in the message field until they send it.
    mutating func openPastSeller(_ room: String?, _ request: AskDraft, origin: String) {
        guard let room else { return }
        thread = room
        chatOrigin = origin
        page = "chat"
        let empty = ChatService.room(market, room)?.messages.isEmpty ?? true
        draft = empty ? ["message": ChatService.pastSellerPrompt(request)] : [:]
    }
    func pastSellerBlocks(_ outcome: SearchOutcome, action: String, empty: String) -> [Block] {
        switch outcome {
        case .found, .unresolved: return []
        case .noOpenings:
            return [Block("note", "No open times nearby for this service. Try a later time or another area.")]
        case .nothingFound(let sellers):
            var b = [Block("card", "Nothing found right now", sellers.isEmpty ? empty : "")]
            for past in sellers {
                let detail =
                    market.reputation(past.seller) + " · " + past.distanceLabel
                    + "\nThis seller sold it before. Would you like to ask if they have more?"
                b.append(Block("card", past.shop, detail))
                b.append(Block("link", "Ask if they have more", "", action + past.id))
            }
            return b
        }
    }
    func attachment(_ inputs:[String:String])->Attachment? {
        guard let file=inputs["result"],!file.contains("/") else{return nil}
        return AIService.photo(
            file: file, name: inputs["nameHint"] ?? "", red: Int(inputs["red"] ?? "") ?? 0,
            green: Int(inputs["green"] ?? "") ?? 0, blue: Int(inputs["blue"] ?? "") ?? 0)
    }
    // Reads the editor fields so corrections count, then fills only what the seller hasn't set.
    mutating func prefillListing() {
        func text(_ name: String) -> String { (draft[name] ?? "").trimmingCharacters(in: .whitespacesAndNewlines) }
        listing.name = text("name")
        listing.unit = text("unit")
        var price = text("price")
        var stock = text("stock")
        offer.text = text("listingOffer")
        AIService.prefill(&offer, listing: &listing, price: &price, stock: &stock)
        draft["name"] = listing.name
        draft["unit"] = listing.unit ?? ""
        draft["price"] = price
        draft["stock"] = stock
        reviewing = false
    }
    var askBlocks:[Block] {
        let d=core.draft
        var b=[Block("hero",core.askTitle,"Goods & services near you")]
        if !core.warning.isEmpty{b.append(Block("error",core.warning))}
        b.append(Block("field","Your Ask",d.text,"askText"))
        b.append(Block("tools",AIService.languages[d.language],"","",AIService.languages,d.language))
        if !d.photos.isEmpty {b.append(Block("photos","","","removePhoto",d.photos.map{$0.file}))}
        let question = d.needsArea == true ? "" : d.question
        if !question.isEmpty || !d.answer.isEmpty {
            b.append(Block("field", question.isEmpty ? "Extra detail" : question, d.answer, "answer"))
        }
        b.append(Block("period",d.label("Category"),d.category,"category",AIService.categories,AIService.categories.firstIndex(of:d.category) ?? 0))
        b.append(
            Block(
                "field", d.needsArea == true ? d.question : d.label("Location"), d.address, "address", ["neighbourhood"]
            ))
        b.append(Block("link","Use current location","","locate"))
        b.append(Block("choice",d.label("Urgency"),"","urgency",core.times,d.urgency))
        b.append(Block("field",d.label("Quantity"),d.quantity,"qty"))
        b.append(Block("field", d.label("Minimum budget") + " · BIF", d.low, "low"))
        b.append(Block("field", d.label("Maximum budget") + " · BIF", d.high, "high"))
        // Only a finished analysis of the current draft can report a stock miss.
        let outcome = d.reviewed == d.fingerprint ? market.askOutcome(d) : .unresolved
        b += pastSellerBlocks(
            outcome, action: "pastSeller.",
            empty: "No nearby seller has sold this before. Edit your Ask or try another area.")
        let matches: [Match] = if case .found(let list) = outcome { list } else { [] }
        if !matches.isEmpty {
            b.append(Block("note", "AI suggested · Tap a listing to chat, or send your Ask to nearby sellers."))
            for match in matches {
                let q = match.quote
                let detail =
                    q.shop + " · " + market.reputation(match.seller) + "\n" + core.money(q.total)
                    + " · " + match.distanceLabel + "\n" + (q.reason ?? "")
                b.append(Block("row", match.item.name, detail, "matchChat." + match.id, [], 0))
            }
        }
        b.append(Block("button",d.target==nil ? "Send Ask":"Ask selected provider","","submit"))
        b.append(Block("note","Local demo · Responses are simulated"))
        return b
    }
    private mutating func restorePrevious() -> Bool {
        guard returning,let p=trail.popLast() else{return false}
        page=p.page;core.page=p.corePage;core.current=p.current;selected=p.selected
        draft=p.draft;thread=p.thread;flow=p.flow;billID=p.billID
        returnToOrder=p.returnToOrder;restoreOffset=p.offset;error=""
        return true
    }
    mutating func navigate(_ key:String,_ index:Int,_ fields:[String:String]){
        var inputs=fields
        let offset=Int(inputs.removeValue(forKey:"scrollY") ?? "") ?? 0
        restoreOffset=nil
        feedback=""
        if page=="grace" {
            if key=="restore" && AccountService.restore(&market){page="core"}
            if key=="back" || key=="logout"{self=Screen(market:market)}
            return
        }
        if page=="shopProfile" {
            for (k,v) in fields where k.hasPrefix("s."){shopEdit.edit(String(k.dropFirst(2)),v)}
        }
        if ["secureSave","deleteNow","saveShop","phoneVerify"].contains(key) {
            securityAction(key,fields)
            if key=="saveShop" && error.isEmpty {restoreOffset=0}
            return
        }
        if key=="back",restorePrevious(){return}
        if ["ask","shop","history","more","again","logout"].contains(key){trail=[]}
        let links=[
            "chats","openRoom","chat","problem","chatOrder","askOrder","purchase","pick","acceptOffer",
            "billRef", "historyDocument", "verifyLink", "noticeOrder", "noticeStock", "noticeAsk", "noticePurchase",
            "chatAsk",
            "o.chat","o.bill","o.credit","o.rate","details","edit","add","reviews","showDocument","invoice",
            "rating","ordersBuyer","ordersSeller","ordersRider","ordersFees","ordersWallet","ordersCart","listBills",
            "shops","shopProfile","phoneNumber","phoneCode","emailEdit","changePassword","resetPhone","resetCode","help","reportIssue","termsPage","privacyPage","deleteWarning","blockers","deleteFinal","shopChat",
            "profile","reports","historyBills","favorites","settings","alerts","respond","open","newRate","editRate"
        ]
        let refresh=key=="refresh" || key=="orderTick"
        if signed && (refresh || links.contains(key)) {
            if page=="core",core.page=="ask" {_=handleAsk("refresh",0,inputs)}
            else if page=="rateEditor" {_=rateAction("ratePreview",0,inputs)}
            else if page=="orders" {for (k,v) in inputs {flow.fields[k]=v}}
            else if page != "core" {for (k,v) in inputs where k != "result" {draft[k]=v}}
            if refresh {
                if page=="chats",let query=inputs["chatQuery"] {chatQuery=query}
                if page=="shop" && buyer {
                    shopQuery=inputs["query"] ?? shopQuery
                    shopArea = inputs["shopArea"] ?? shopArea
                    priceFilter.low=inputs["priceLow"] ?? priceFilter.low
                    priceFilter.high=inputs["priceHigh"] ?? priceFilter.high
                }
                return
            }
            var point=ReturnPoint(page:page,corePage:core.page,current:core.current,selected:selected,thread:thread,draft:draft,flow:flow,billID:billID,returnToOrder:returnToOrder,offset:offset)
            perform(key,index,inputs)
            if page != point.page || core.page != point.corePage || billID != point.billID {
                // Limit cyclic order → chat → order links in the transient session.
                if trail.count>=24 {trail.removeFirst()}
                point.destination=page;point.entry=flow.page
                trail.append(point)
            }
        } else {
            let old=page
            perform(key,index,inputs)
            if page != old,trail.last?.destination==old {
                if key=="respondNow" {trail[trail.count-1].destination=page}
                else if trail.last?.page==page {restoreOffset=trail.removeLast().offset}
            }
        }
    }
    mutating func perform(_ key:String,_ index:Int,_ inputs:[String:String]){
        let k = key=="back" ? back:key
        error=""
        if signed && orderAction(k,index,inputs){return}
        if page=="core" && core.page=="ask" && handleAsk(k,index,inputs){return}
        if page=="core",let input=inputs["core"] {
            if core.page=="ask" {core.part=input}
            if core.page=="quote"{core.price=input}
        }
        if signed && page=="rateEditor" && rateAction(k,index,inputs){return}
        if page=="shop" && buyer {
            if let low=inputs["priceLow"] {priceFilter.low=low}
            if let high=inputs["priceHigh"] {priceFilter.high=high}
            if let q=inputs["query"] {shopQuery=q}
            shopArea = inputs["shopArea"] ?? shopArea
        }
        if page != "core" {for (k,v) in inputs where !["result","nameHint","red","green","blue","core","secret","otp"].contains(k){draft[k]=v}}
        func text(_ name:String)->String {(draft[name] ?? "").trimmingCharacters(in:.whitespacesAndNewlines)}
        if page == "shop" && buyer && k.hasPrefix("pastShop.") {
            let request = market.searchDraft(shopQuery, area: shopArea, filter: priceFilter)
            let id = String(k.dropFirst("pastShop.".count))
            let room = ChatService.askPastSeller(
                &market, id: id, draft: request, browsing: true, filter: priceFilter)
            openPastSeller(room, request, origin: "shop")
            if room == nil { error = "This seller is no longer available. Refresh your search." }
            return
        }
        if profileAction(k,index,inputs){return}
        if handleDocument(k,index,inputs){return}
        let names=[text("first"),text("middle"),text("last")]
        switch k {
        case "noticeOrder":
            let id = inputs["result"] ?? ""
            if let order = market.notifiedOrder(id) {
                openFlow(order)
            } else if let item = market.notifiedListing(id),
                let i = market.shop.listings.firstIndex(where: { $0.id == item.id })
            {
                perform("edit", i, [:])
            } else {
                page = "alerts"
                error = "Order unavailable for this account."
            }
        case "noticeStock":
            guard market.shop.listings.indices.contains(index) else {
                page = "alerts"
                error = "Listing unavailable for this account."
                return
            }
            perform("edit", index, [:])
        case "confirmStock":
            guard market.shop.listings.indices.contains(index),
                OrderService.confirmStock(&market, listing: market.shop.listings[index].id)
            else { return }
            feedback = "Stock confirmed · " + market.shop.listings[index].name
        case "noticeAsk":
            guard core.orders.indices.contains(index) else{return}
            core.perform("open",value:index);page="core"
        case "noticePurchase":
            guard market.purchases.indices.contains(index) else{return}
            if let b=market.issuedDocument(market.purchases[index]) {showBill(b.id)}
            else {selected=index;page="invoice"}
        case "chatAsk":
            guard let room=ChatService.room(market,thread) else{return}
            if room.buying {core.perform("open",value:room.order);page="core"}
            else {page="chatRequest"}
        case "signin","signup":page=k;draft=[:];token="";resetOutside=false
        case "auth":
            phone=Market.identity(text("login"))
            token=inputs["secret"] ?? ""
            if page=="signin" {
                if market.login(phone,token){page="core";draft=[:];token=""}
                else {error="Check your email or phone and password."}
            } else if Market.phoneOK(phone) && !token.isEmpty {
                guard AccountService.lookup(market,phone)==nil else{error="Already registered. Sign in instead.";return}
                page="otp"
            } else {error="Use a phone number with 7–15 digits and a password."}
        case "verify":if inputs["otp"]==Market.otp {page="names"}else{error="Use the six-digit demo code."}
        case "register":
            if market.register(phone,token,names){page="core";token="";draft=[:]}
            else{error="Enter first and last names."}
        case "otp":page="otp"
        case "logout":self=Screen(market:market)
        case "ask","history","shop","more":
            page=["more","shop"].contains(k) ? k:"core";core.perform(k);draft=[:]
        case "role":buyer=index==1;page="shop"
        case "settings","alerts","historyBills","reports","profile":
            if ["shop","more"].contains(page){origin=page;sales=page=="shop" && !buyer}
            page=k
            if k=="profile" {
                month=Days.start(Days.today)
                draft=["first":market.me.first,"middle":market.me.middle,"last":market.me.last,"neighbourhood":market.me.account.area]
            }
        case "saveProfile":
            guard !names[0].isEmpty,!names[2].isEmpty else{error="Enter first and last names.";return}
            market.me.first=names[0];market.me.middle=names[1];market.me.last=names[2]
            market.me.account.area=text("neighbourhood")
            if !restorePrevious(){page=origin}
        case "weekday":market.shop.toggle(index)
        case "notifications":market.me.notifications.toggle()
        case "month":month=Days.start(month,index)
        case "edit","add":
            listing=k=="add" ? Listing():market.shop.listings[index]
            if k=="add" && market.shop.billing.qualified{listing.rate=ShopService.get(market,market.current).tax}
            draft = [
                "stock": listing.stockField, "unit": listing.unit ?? "", "discount": String(listing.discount ?? 0),
                "name": listing.name, "summary": listing.summary, "description": listing.details,
                "price": String(listing.price), "rate": listing.percent,
            ]
            offer = ListingDraft(listing, price: draft["price"] ?? "", stock: draft["stock"] ?? "")
            reviewing = false
            page="editor"
        case "chat":
            if let id=ChatService.open(&market,index){thread=id;chatOrigin="core";page="chat";draft=[:]}
        case "chats":page=k;draft=[:];chatQuery=""
        case "findChat":chatQuery=text("chatQuery")
        case "openRoom":
            let rooms=ChatService.roomList(market,query:chatQuery)
            guard rooms.indices.contains(index) else{return}
            thread=rooms[index].id;chatOrigin="chats";page="chat";draft=[:];ChatService.markRead(&market,thread)
        case "conversationBack":page=chatOrigin;draft=[:]
        case "sendChat":
            if ChatService.send(&market,thread,text:text("message")){draft=[:]}
        case "voiceNote":
            if let file=inputs["result"],!file.contains("/") {_=ChatService.send(&market,thread,audio:file)}
        case "located":
            if page=="chat" && !ChatService.send(&market,thread,location:inputs["result"] ?? ""){error="Accept an offer before sharing your location."}
        case "newPrice":
            if ChatService.send(&market,thread,offer:Int(text("offer")) ?? 0){draft=[:]}
            else{error="Enter a price and check your working days."}
        case "acceptOffer":
            if ChatService.accept(&market,thread),let o=market.trades.first(where:{$0.thread==thread}) {openFlow(o)}
        case "blockUser":ChatService.toggleBlock(&market,thread)
        case "reportUser":ChatService.report(&market,thread)
        case "pick":
            guard let request=core.selected,request.quotes.indices.contains(index) else{return}
            let q=request.quotes[index]
            if let id=q.thread{ChatService.accept(&market,id)}
            else if let seller=q.seller,ChatService.blocked(market,seller){return}
            else {InvoiceService.accepted(&market,order:core.current,quote:index)}
            if let o=market.trades.first(where:{$0.ask==request.key}) {openFlow(o)}
        case "requestTabs","nearby":
            core.perform("history")
            page=k=="nearby" || index==1 ? "nearby":"core";draft=[:]
        case "filterCategory":filters.category=index
        case "filterDistance":filters.distance=index
        case "filterUrgency":filters.urgency=index
        case "respond":
            let jobs=ChatService.nearby(market,filter:filters)
            guard jobs.indices.contains(index) else{return}
            let job=jobs[index]
            if let id=job.room {thread=id;chatOrigin="nearby";page="chat";ChatService.markRead(&market,id)}
            else{jobID=job.id;slot=0;page="response";draft=[:]}
        case "slot":slot=index
        case "respondNow":
            let slots=ChatService.slots(market.shop)
            guard let job=ChatService.nearby(market,filter:filters).first(where:{$0.id==jobID}),slots.indices.contains(slot),
                  let id=ChatService.respond(&market,job,price:Int(text("offer")) ?? 0,slot:slots[slot],text:text("message")) else{
                error="Choose a working day and enter a price and message.";return
            }
            thread=id;chatOrigin="nearby";page="chat";draft=[:]
        case "attached":
            if page=="chat"{if let p=attachment(inputs){_=ChatService.send(&market,thread,photo:p)}}
            else if page=="profile"{market.shop.avatar=attachment(inputs)}
            else if page=="rating"{reviewPhoto=attachment(inputs)}else{listing.photo=attachment(inputs)}
            if page == "editor" { prefillListing() }
        case "removePhoto":if page=="profile"{market.shop.avatar=nil}else if page=="rating"{reviewPhoto=nil}else{listing.photo=nil}
            if page == "editor" { prefillListing() }
        case "dictated" where page == "editor":
            let spoken = inputs["result"] ?? ""
            draft["listingOffer"] = [text("listingOffer"), spoken].filter { !$0.isEmpty }.joined(separator: " ")
            prefillListing()
        case "prefill": prefillListing()
        case "voiceLanguage" where page == "editor": core.draft.language = index
        case "keepEditing": reviewing = false
        case "shopSearch":shopQuery=text("query")
        case "favorites":page=k
        case "heart","bookmark":market.toggleSave(index,favorite:k=="heart")
        case "again":market.askAgain(index,shopKey:page=="reviews" ? publicKey:nil);page="core";draft=[:]
        case "reviews":
            publicKey=page=="shopProfile" ? branch:page=="details" ? market.visible[selected].1.walletShop ?? WalletService.primary:WalletService.primary
            reviewOrigin=page;reviewedShop=index;page=k;draft=[:];month=Days.start(Days.today)
        case "reviewsBack":page=reviewOrigin;draft=[:]
        case "flagFake","flagAbuse":market.reportReview(market.records[index].id,k=="flagFake" ? "Fake":"Abusive")
        case "ownerReply":
            if !market.replyReview(market.records[index].id,text("reply"+String(index))){error="Enter a reply. Only one reply per review."}
        case "rating":
            if let record=invoice,market.eligible(record){
                rating=record.review?.shop ?? 0;serviceRating=record.review?.service ?? 0
                reviewPhoto=record.review?.photo;draft=["review":record.review?.text ?? ""];page=k
            }
        case "ratingBack":page=returnToOrder ? "orders":"invoice";draft=[:]
        case "stars":rating=index+1
        case "serviceStars":serviceRating=index+1
        case "saveReview":
            if let r=invoice,market.rate(r.id,shop:rating,service:serviceRating,text:text("review"),photo:reviewPhoto){page=returnToOrder ? "orders":"invoice";draft=[:]}
            else{error="Rate the shop and the service on a completed order within the edit window."}
        case "generate":
            listing.name=text("name")
            guard !listing.name.isEmpty else{error="Enter a name first.";return}
            let generated=AIService.describe(listing,area:market.shop.area)
            draft["summary"]=generated.0;draft["description"]=generated.1;listing.generated=true
        case "rateFilter":priceFilter.type=index
        case "resetPrices":priceFilter=RateFilter()
        case "selectDuration":
            let item=market.visible[selected].1
            if item.activeRates.indices.contains(index) {pricingID=item.activeRates[index].id}
        case "newRate","editRate":
            if k=="editRate",let options=listing.rates,options.indices.contains(index) {rateEdit=RateDraft(options[index])}
            else {
                let used=Set((listing.rates ?? []).map{$0.package})
                let unit=RateUnit.allCases.first{!used.contains($0.rawValue)} ?? .day
                rateEdit=RateDraft(ServiceRate(unit:unit,price:0,tax:Listing.parseRate(text("rate")) ?? listing.rate))
            }
            page="rateEditor"
        case "toggleRate":
            if let rates=listing.rates,rates.indices.contains(index){listing.rates?[index].enabled.toggle()}
        case "listingWallet":
            let shops=WalletService.shops(market)
            if shops.indices.contains(index){
                listing.walletShop=index==0 ? nil:shops[index].id
                let d=ShopService.get(market,market.current,shops[index].id)
                if listing.name.isEmpty{draft["rate"]=d.billing.qualified ? d["rate"]:"0"}
            }
        case "kind":
            listing.service = index == 0
            reviewing = false
        case "availability":listing.available.toggle()
        case "publish":listing.enabled.toggle()
        case "saveListing":
            listing.name=text("name");listing.summary=text("summary");listing.details=text("description")
            listing.unit=text("unit");listing.discount=text("discount").isEmpty ? 0:Int(text("discount")) ?? -1
            offer.observe(listing, price: text("price"), stock: text("stock"))
            listing.price=Int(text("price")) ?? -1;listing.rate=Listing.parseRate(text("rate")) ?? -1
            if let problem = offer.problem {
                reviewing = false
                error = problem
                return
            }
            if !listing.service {
                guard let count=Int(text("stock")),(market.reserved(listing.id)...999999999).contains(count) else{error="Check stock and pending orders.";return}
                listing.stock=count
            }
            listing.syncBasePrice()
            guard market.canSave(listing) else {
                reviewing = false
                error = "Check price, tax and stock. Keep the listing type for open orders."
                return
            }
            // AI suggestions are saved only after the seller confirms the summary.
            if offer.needsReview && !reviewing {
                reviewing = true
                return
            }
            market.save(listing)
            reviewing = false
            page = "shop"
            draft = [:]
        case "toggle":market.shop.listings[index].enabled.toggle()
        case "remove":if market.inUse(market.shop.listings[index].id){error="Finish open orders before removing this listing."}else{market.shop.listings.remove(at:index)}
        case "details":
            let visible = market.visible
            guard visible.indices.contains(index) else { return }
            let (seller, item) = visible[index]
            if page == "shop" {
                guard
                    let current = market.rankedSearch(shopQuery, area: shopArea, filter: priceFilter).first(where: {
                        $0.seller == seller && $0.item.id == item.id
                    })
                else {
                    error = "Listing unavailable. Refresh your search."
                    return
                }
                pricingID = current.quote.duration?.id
            } else {
                pricingID = item.cheapest()?.id
            }
            selected = index
            page = k
            month = Days.start(Days.today)
        case "purchase":
            let (seller,item)=market.visible[selected]
            guard seller != market.current else{return}
            flow=OrderFlow();flow.product(&market,seller,item)
            if let i=item.activeRates.firstIndex(where:{$0.id==pricingID}) {flow.update(&market,"o.option",i)}
            page="orders";draft=[:]
        case "invoice":selected=index;page=k
        case "period":period=index
        case "sales":sales=index==1
        case "language":AccountService.language(&market,core.english ? 1:0)
        case "area":core.perform(k,value:index)
        default:
            if (k=="undo" || k=="close") && !InvoiceService.withdraw(&market){return}
            if k=="collect",let r=core.selected,InvoiceService.canReopen(market,r),r.collected==nil {market.recordPickup(r)}
            page="core"
            if k=="reply" {buyer=false}
            core.perform(k,value:index,provider:market.shop)
        }
    }
    var blocks:[Block] {
        if page=="rateEditor" {return rateBlocks()}
        if page=="orders" {return flow.blocks(market)}
        if ["document","documents","unbilled","orderRef"].contains(page){return documentBlocks()}
        if page=="core" && core.page=="ask"{return askBlocks}
        if page=="core" && core.page=="history" {
            return [Block("hero","Requests","Your Asks and nearby opportunities"),requestTabs]+Array(core.blocks.dropFirst())
        }
        if page=="core" && core.page != "quote" {
            if let r=core.selected,let order=market.trades.first(where:{$0.ask != nil && $0.ask==r.key}) {
                return core.blocks.filter{!["undo","close","collect"].contains($0.action)}+[Block("button",order.placed==nil && !order.closed ? "Continue checkout":"View order","","askOrder")]
            }
            if let r=core.selected,!InvoiceService.canReopen(market,r){return core.blocks.filter{!["undo","close"].contains($0.action)}}
            return core.blocks
        }
        var b=[Block]()
        func hero(_ name:String,_ sub:String){b.append(Block("hero",name,sub))}
        func row(_ name:String,_ sub:String,_ key:String,_ i:Int=0){b.append(Block("row",name,sub,key,[],i))}
        func button(_ title:String,_ key:String,_ i:Int=0,link:Bool=false){b.append(Block(link ? "link":"button",title,"",key,[],i))}
        func choice(_ title:String,_ key:String,_ labels:[String],_ i:Int){b.append(Block("choice",title,"",key,labels,i))}
        func note(_ s:String){b.append(Block("note",s))}
        func card(_ a:String,_ c:String){b.append(Block("card",a,c))}
        func field(_ label:String,_ key:String){b.append(Block("field",label,draft[key] ?? "",key))}
        func toggle(_ label:String,_ key:String,_ value:Bool){b.append(Block("switch",label,"",key,[],value ? 1:0))}
        func person(){field("First name","first");field("Middle name (optional)","middle");field("Last name","last")}
        func calendar(_ p:Provider,_ seller:Int?=nil){
            let busy=market.blockedHours(seller ?? market.current)
            let states=(month..<Days.start(month,1)).map{String(BookingCalendar.dayState($0,busy))}
            b.append(Block("calendar",Days.text(month,monthOnly:true),String(states.count),"month",p.days.map{String($0)}+["busy:"+states.joined()],Days.weekday(month)))
        }
        func saves(_ id:Int){
            if id != market.current {
                button(market.me.favorites?.contains(id)==true ? "♥  Remove favorite":"♡  Favorite","heart",id,link:true)
                button(market.me.bookmarks?.contains(id)==true ? "Remove bookmark":"Bookmark","bookmark",id,link:true)
            }
        }
        func price(_ n:Int)->String {core.money(n)}
        switch page {
        case "nearby":
            hero("Requests","Open Asks near "+market.shop.area)
            b.append(requestTabs)
            let cats=NearbyFilters.categories,distances=filters.distanceLabels,times=["Any time"]+Array(core.times.prefix(3))
            b.append(Block("period","Category",cats[filters.category],"filterCategory",cats,filters.category))
            b.append(Block("period","Distance",distances[filters.distance],"filterDistance",distances,filters.distance))
            b.append(Block("period","Urgency",times[filters.urgency],"filterUrgency",times,filters.urgency))
            let jobs=ChatService.nearby(market,filter:filters)
            if jobs.isEmpty{note("No nearby Asks. Increase the distance or change the category.")}
            for (i,job) in jobs.enumerated(){
                b.append(portrait(job.buyer))
                card(job.title,job.description+"\n"+core.times[job.due]+" · "+ChatService.age(job.posted))
                if !job.photos.isEmpty{b.append(Block("photos","","","",job.photos.map{$0.file}))}
                button(job.room==nil ? "Respond":"Open chat","respond",i)
            }
        case "response":
            if let job=ChatService.nearby(market,filter:filters).first(where:{$0.id==jobID}){
                hero(job.title,job.description)
                let days=ChatService.slots(market.shop)
                if days.indices.contains(slot) {
                    field("Price · BIF","offer")
                    b.append(Block("period","Available",days[slot],"slot",days,slot))
                    field("Short message","message");button("Send response","respondNow")
                } else{note("Set working days in your profile to respond.")}
            }
        case "chatRequest":
            if let room=ChatService.room(market,thread){
                let r=market.members[room.buyer].desk.orders[room.order]
                hero(room.title,room.area)
                card(r.status,r.info+" · "+core.times[r.due])
                if let photos=r.photos {b.append(Block("photos","","","",photos.map{$0.file}))}
            }
        case "chats":
            hero("Chats","Conversations linked to your Asks and orders")
            b.append(Block("field","Search by name",chatQuery,"chatQuery"))
            button("Search","findChat",link:true)
            let rooms=ChatService.roomList(market,query:chatQuery)
            if rooms.isEmpty {note(chatQuery.isEmpty ? "Start a chat from an Ask response or order.":"No chats found. Clear the name and search again.")}
            for (i,r) in rooms.enumerated(){
                let last=r.messages.last
                b.append(Block("thread",r.name,r.blocked ? "Blocked":last?.preview ?? r.title,"openRoom",[r.avatar?.file ?? "",last?.stamp ?? "",String(r.blocked ? 0:r.unread)],i))
            }
        case "chat":
            if let room=ChatService.room(market,thread){
                hero(room.name,room.subtitle)
                card(room.quote.total==0 ? "Awaiting offer":price(room.quote.total),room.quote.info)
                if market.trades.contains(where:{$0.thread==thread && ($0.placed != nil || $0.buyer==market.current)}){button("View order","chatOrder")}
                else {button("View Ask","chatAsk",link:true)}
                if room.pending && !room.blocked {
                    if room.buying {if room.quote.total>0{button("Accept offer","acceptOffer")}}
                    else {field("New price · BIF","offer");button("Send offer","newPrice",link:true)}
                }
                for (i,message) in room.messages.enumerated(){
                    let sender=message.sender==market.current ? "You":room.name
                    b.append(Block("bubble",sender+" · "+message.stamp,message.body,"",[],message.sender==market.current ? 1:0))
                    if let p=message.photo{b.append(Block("photos","","","",[p.file]))}
                    if message.audio != nil {button("Play voice note","playVoice",i,link:true)}
                }
                if !room.blocked {
                    field("Message","message")
                    b.append(Block("chatTools","","","",room.messages.map{$0.audio ?? ""}))
                    button("Send","sendChat")
                } else {note("Messaging blocked");b.append(Block("audioFiles","","","",room.messages.map{$0.audio ?? ""}))}
                button(market.me.blocked?.contains(room.peer)==true ? "Unblock":"Block user","blockUser",link:true)
                if market.me.reported?.contains(room.peer)==true {note("Reported · Local demo")}
                else {button("Report user","reportUser",link:true)}
            }
        case "core": b=core.blocks;calendar(market.shop)
        case "signin","signup":
            hero(page=="signin" ? "Welcome back":"Create your account","One account to buy and sell")
            choice("","authMode",["Sign In","Sign Up"],page=="signin" ? 0:1)
            field(page=="signin" ? "Email or phone":"Phone number","login");field("Password","secret")
            button(page=="signin" ? "Sign In":"Sign Up","auth")
            if page=="signin"{button("Forgot password?","resetPhone",link:true)}
            button("Sign in with Google","social",link:true);button("Sign in with Apple","social",link:true)
            note("Local demo · Use test credentials only")
        case "otp":
            hero("Verify your phone",phone);card("Demo code   "+Market.otp,"No SMS is sent.")
            field("Six-digit code","otp");button("Verify code","verify")
        case "names":hero("Your name","Your buyer and provider profile");person();button("Continue","register")
        case "more":
            hero(core.tabs[4],market.me.fullName)
            row("Favorites","Saved and bookmarked shops","favorites")
            row("Chats","Messages and price offers","chats")
            row("Notifications",market.me.notifications ? "Activity enabled":"Off","alerts")
            row("Settings","Account, security and preferences","settings")
            row("History & invoices","View purchases and download PDFs","historyBills")
            row("Reports","Spending, sales and taxes","reports")
            button("Sign Out","logout",link:true)
        case "alerts":
            hero("Notifications","On this device")
            toggle("In-app notifications","notifications",market.me.notifications)
            if market.me.notifications {
                button("Enable device notifications","enablePush",link:true)
                let notices = NotificationService.inbox(market)
                var asked = Set<String>()
                for n in notices where n.kind != nil {
                    guard let i = market.shop.listings.firstIndex(where: { $0.id == n.listing }) else { continue }
                    row(n.message, n.detail, "noticeStock", i)
                    // One confirm action per open reminder, under its newest notice.
                    if n.kind == .stockCheck, market.stockCheckDue(market.shop.listings[i].id),
                        asked.insert(market.shop.listings[i].id).inserted
                    {
                        button("Still in stock", "confirmStock", i, link: true)
                    }
                }
                for n in notices where n.kind == nil {
                    b.append(Block("row", n.message, n.detail, "noticeOrder", [n.id]))
                }
                if market.purchases.isEmpty && core.orders.isEmpty {note("No activity yet. Start an Ask to see updates here.")}
                for (i,r) in core.orders.enumerated() where market.me.account.alerts[2] && r.orderOnly != true {row(r.label,"\(r.quotes.count) quotes","noticeAsk",i)}
                for (i,r) in market.purchases.enumerated() where market.me.account.alerts[3]{row(r.issued ? "Invoice ready":"Purchase",r.item,"noticePurchase",i)}
            }
        case "settings","profile","shops","shopProfile","phoneNumber","phoneCode","emailEdit","changePassword","resetPhone","resetCode","help","reportIssue","termsPage","privacyPage","deleteWarning","blockers","deleteFinal","grace":
            b=profileBlocks()
        case "shop":
            hero("Shop",buyer ? "Discover services and goods":market.shop.name)
            choice("","role",["Shop owner","Buyer"],buyer ? 1:0)
            if buyer {
                row("My Orders","Track deliveries and bookings","ordersBuyer")
                row("Cart","Goods by seller","ordersCart")
            }else{
                row("Shop Profile","Manage your shops and calendars","shops")
                row("Order management","New orders, fulfilment and returns","ordersSeller")
                row("Delivery jobs","Pickup and delivery","ordersRider")
                row("Delivery settings","Fees and vehicle","ordersFees")
                row("Seller Wallet","Balances, commission and payouts","ordersWallet")
            }
            row("Invoices",buyer ? "Receipts, tax invoices and credit notes":"Drafts, payments and credit notes","listBills")
            if buyer {
                card(price(market.purchases.reduce(0){$0+$1.total}),"Total spent · All time")
                row("History & invoices","Where you spent · Download PDFs","historyBills")
                row("Reports","Spending and taxes","reports")
                b.append(Block("field","Search shops or services",shopQuery,"query"))
                b.append(
                    Block(
                        "field", "Near · Neighbourhood or coordinates", shopArea ?? market.me.account.area, "shopArea"))
                b.append(Block("period","Pricing type",RateFilter.names[priceFilter.type],"rateFilter",RateFilter.names,priceFilter.type))
                b.append(Block("field","Minimum · FBu",priceFilter.low,"priceLow"))
                b.append(Block("field","Maximum · FBu",priceFilter.high,"priceHigh"))
                note("Minimum booking total including VAT")
                button("Search","shopSearch",link:true)
                if priceFilter.active {button("Clear filters","resetPrices",link:true)}
                if !priceFilter.valid {note("Check your budget range.")}
                let outcome = market.searchOutcome(shopQuery, area: shopArea, filter: priceFilter)
                let matches: [Match] = if case .found(let list) = outcome { list } else { [] }
                if case .unresolved = outcome { note("No matches. Try another area or clear the filters.") }
                b += pastSellerBlocks(
                    outcome, action: "pastShop.",
                    empty: "No nearby seller has sold this before. Edit your search or try another area.")
                let visible = market.visible
                for match in matches {
                    guard let index = visible.firstIndex(where: { $0.0 == match.seller && $0.1.id == match.item.id })
                    else { continue }
                    let detail =
                        match.quote.shop + " · " + market.reputation(match.seller) + " · "
                        + match.distanceLabel + " · " + match.item.priceLabel(priceFilter)
                    row(match.item.name, detail, "details", index)
                }
            }else{
                button("Add listing","add")
                for (i,item) in market.shop.listings.enumerated(){
                    row(item.name,item.kind+" · "+item.status+" · "+item.priceLabel(),"edit",i)
                    b.append(Block("manage",item.enabled ? "Disable":"Enable","","",[],i))
                }
                row("Shop reviews",market.reputation(market.current),"reviews",market.current)
                row("Sales & taxes","Reports","reports")
                row("Nearby Asks","Respond to other buyers","nearby")
                calendar(market.shop)
            }
        case "editor":
            hero("Listing","Edit your service or product")
            field("Describe what you sell", "listingOffer")
            b.append(
                Block(
                    "tools", AIService.languages[core.draft.language], "", "offer", AIService.languages,
                    core.draft.language))
            button("Fill listing", "prefill", link: true)
            if !offer.question.isEmpty { note(offer.question) }
            if !offer.conflict.isEmpty { note(offer.conflict) }
            let suggested = ["Name", "Price", "Unit", "Stock", "Type"].filter { offer.suggested.contains($0) }
            if !suggested.isEmpty {
                note("AI suggested · " + suggested.joined(separator: ", ").lowercased() + ". Check before saving.")
            }
            choice("Type","kind",["Service","Goods"],listing.service ? 0:1)
            let shops=WalletService.shops(market)
            if shops.count>1 {
                let selected=shops.firstIndex{$0.id==listing.walletShop} ?? 0
                b.append(Block("period","Seller Wallet",shops[selected].name,"listingWallet",shops.map{$0.name},selected))
            }
            field("Name","name")
            if let photo=listing.photo{b.append(Block("photos","","","removePhoto",[photo.file]))}
            else {b.append(Block("tools","","","listing"))}
            button("Generate with AI","generate",link:true)
            if listing.generated==true {note("AI suggested · Edit both descriptions below")}
            if !listing.service{field("Units in stock","stock")}
            field("Short description","summary");field("Description","description")
            if listing.service {
                for (i,r) in (listing.rates ?? []).enumerated(){
                    row(r.title,r.display()+"\n"+r.detail,"editRate",i)
                    button(r.enabled ? "Disable "+r.package:"Enable "+r.package,"toggleRate",i,link:true)
                }
                button("Add duration","newRate",link:true)
            }
            if !listing.timed {
                field("Price before tax · BIF","price");field("Unit (e.g. hour, bag)","unit");field("Discount per unit · FBu","discount");field("Taxes · %","rate")
            }
            toggle("Available","availability",listing.available);toggle("Listing enabled","publish",listing.enabled)
            if reviewing {
                note("Check before saving · " + offer.summary)
                button("Confirm and save", "saveListing")
                button("Keep editing", "keepEditing", link: true)
            } else {
                button("Save listing", "saveListing")
            }
        case "details":
            let (seller,item)=market.visible[selected],provider=ShopService.provider(market,seller,item.walletShop ?? WalletService.primary)
            hero(item.name,provider.name+" · "+provider.area)
            saves(seller)
            row("Shop reviews",market.reputation(seller),"reviews",seller)
            note("Service · "+market.stars(seller,item:item.id).label)
            if let photo=item.photo{b.append(Block("photos","","","",[photo.file]))}
            card(item.summary,item.details)
            if item.timed {
                note("Choose a duration · Starting totals use today’s date")
                for (i,r) in item.activeRates.enumerated(){
                    row((pricingID==r.id ? "✓ ":"")+r.title,r.display()+"\n"+r.detail,"selectDuration",i)
                }
            }else {card(price(item.total),"Subtotal "+price(item.net)+" · Taxes "+item.percent+"%  "+price(item.tax))}
            calendar(provider,seller)
            if seller == market.current {
                note("Your listing · Edit in Shop owner")
            } else if MatchingService.available(market, seller: seller, item: item, quantity: 1) {
                button(item.service ? "Book a slot" : "Add to cart", "purchase")
            } else {
                note("Unavailable")
            }
        case "historyBills":
            hero("History & invoices","All purchases on this device")
            if market.purchases.isEmpty {note("No purchases yet. Browse the Buyer tab to get started.")}
            for (i,r) in market.purchases.enumerated(){row(r.item,r.outcome+"\n"+r.provider+" · "+r.area+"\n"+Days.text(r.date)+" · "+price(r.total)+"\n"+(r.sample ? "Sample · ":"")+(r.issued ? "Document available":"No document issued"),"invoice",i)}
        case "invoice":
            if let r=invoice {
                hero("Purchase",Days.text(r.date))
                card(r.item,r.provider+" · "+r.area+" · "+r.outcome)
                card(price(r.total),r.cancelled==true ? "No charge":"Subtotal "+price(r.amount)+"\nTax "+price(r.tax))
                if market.eligible(r){button(r.review==nil ? "Rate purchase":"Edit rating","rating")}
                if let status = market.ratingStatus(r) { note(status) }
                if market.members.indices.contains(r.seller){button("Shop reviews","reviews",r.seller,link:true)}
                if r.issued {button("View document","historyDocument")} else {note("No document issued.")}
            }
        case "rating":
            if let r=invoice {
                hero("Verified rating",r.provider+" · "+r.item)
                let labels=(1...5).map{"\($0) ★"}
                choice("Shop","stars",labels,rating-1);choice("Service or item","serviceStars",labels,serviceRating-1)
                field("Review (optional)","review")
                if let p=reviewPhoto {b.append(Block("photos","","","removePhoto",[p.file]))}
                else {b.append(Block("tools","","","listing"))}
                note("Public review · Editable for \(RankingConfig.editDays) days")
                button("Save rating","saveReview")
            }
        case "favorites":
            hero("Favorites","Saved and bookmarked shops")
            if market.saved.isEmpty {note("Save a shop from a listing.")}
            for id in market.saved {
                row(market.members[id].profile.name,market.reputation(id),"reviews",id)
                saves(id);button("Ask again","again",id)
            }
        case "reviews":
            let stats=market.stars(reviewedShop),provider=ShopService.provider(market,reviewedShop,publicKey)
            let d=ShopService.get(market,reviewedShop,publicKey)
            b.append(header(d.banner,d.logo,String(provider.name.prefix(1))))
            hero(provider.name,market.reputation(reviewedShop))
            if reviewedShop != market.current && ShopService.open(market,reviewedShop,publicKey){
                button("Ask this shop","again",reviewedShop);button("Chat","shopChat",reviewedShop,link:true)
            }
            for i in (1...5).reversed(){note("\(i) ★   ·   \(stats.buckets[i-1])")}
            if stats.count==0 {note("No ratings yet. Reviews appear after a completed purchase.")}
            saves(reviewedShop)
            // Only reviews that count toward the stars are listed as verified purchases.
            for (i, r) in market.records.enumerated() where r.seller == reviewedShop && market.verifiedPurchase(r) {
                guard let review=r.review else{continue}
                b.append(portrait(r.buyer))
                card("Shop \(review.shop) ★ · Service \(review.service) ★","Verified · "+Days.text(review.written)+"\n"+review.text)
                if let p=review.photo{b.append(Block("photos","","","",[p.file]))}
                if let reply=review.reply{card("Owner",reply)}
                else if reviewedShop==market.current {field("Public reply","reply"+String(i));button("Reply once","ownerReply",i)}
                if r.buyer != market.current {
                    if review.flags[market.current] != nil {note("Reported · Local demo")}
                    else {button("Report fake review","flagFake",i,link:true);button("Report abuse","flagAbuse",i,link:true)}
                }
            }
            card("About this shop",ShopService.summary(market,reviewedShop,publicKey).joined(separator:"\n"))
            calendar(provider,reviewedShop)
            for (i,pair) in market.visible.enumerated() where pair.0==reviewedShop && (pair.1.walletShop ?? WalletService.primary)==publicKey {
                guard
                    pair.0 == market.current
                        || MatchingService.available(market, seller: pair.0, item: pair.1, quantity: 1)
                else { continue }
                row(pair.1.name,pair.1.summary,"details",i)
            }
        case "reports":
            let r=market.report(period,sales:sales)
            hero("Reports",r.label)
            choice("","sales",["Spending","Sales"],sales ? 1:0)
            b.append(Block("period","Period",Days.filters[period],"period",Days.filters,period))
            if sales {
                note("Completed orders")
                for row in WalletService.sales(market,range:r.range).rows {
                    b.append(Block("metric",row.0,WalletService.money(row.1)))
                }
                note("Net billed sales")
            }
            card(price(r.total),"Before tax "+price(r.amount)+"\nTaxes "+price(r.tax)+"\n\(r.entries.count) "+(r.entries.count==1 ? "transaction":"transactions"))
            note("Withholding · "+price(r.withholding))
            if r.entries.contains(where:{$0.sample}){note("Includes demo transactions.")}
            if r.entries.isEmpty {note("Choose another period or activity to see transactions.")}
            card("AI suggested",market.insight(period,sales:sales))
            for (key,sum) in r.breakdown {card(key,price(sum))}
            b.append(Block("disabled","Download · Coming Soon"))
        default:break
        }
        if !feedback.isEmpty {b.insert(Block("note",feedback),at:0)}
        if !error.isEmpty {b.insert(Block("error",error),at: min(b.count,1))}
        return b
    }
}
private struct Display: Encodable {
    let restoreOffset:Int?,progress:Bool,orderPage:String,alerts:[OrderNotice]
    let unread:Int
    let state:Desk
    let tabs:[String]
    let initials:String,avatar:String
    let tab:Int
    let blocks:[Block]
    let message:String
    let signed:Bool
    let back:String
    let route:String
    let invoice:[String]
    let dueAmount:Int
    let session:String
    let storage:String
    let theme:Int,policy:[Int],prompt:String,discard:[String],replyAlerts:Bool
}

@_cdecl("hafi")
public func hafi(_ state: UnsafePointer<CChar>, _ action: UnsafePointer<CChar>, _ number: Int32, _ field: UnsafePointer<CChar>) -> UnsafeMutablePointer<CChar>? {
    let data=Data(String(cString:state).utf8), key=String(cString:action)
    let dec=JSONDecoder(), enc=JSONEncoder()
    var ui:Screen
    var notices=0,viewer = -1,discard=[String]()
    if key=="start" {
        if data.isEmpty {ui=Screen(market:Market())}
        else if let saved=try? dec.decode(Market.self,from:data){ui=Screen(market:saved)}
        else if let older=try? dec.decode(Desk.self,from:data){ui=Screen(market:Market(old:older))}
        else {return nil} // Leave unreadable data intact so a retry cannot overwrite it.
        ui.market.installSeeds();ui.market.installOrderSamples();OrderService.reconcile(&ui.market)
    } else {
        guard let prior=try? dec.decode(Screen.self,from:data) else{return nil}
        ui=prior
        notices=ui.market.orderNotices.count
        if ui.signed {viewer=ui.market.current}
        if key != "interpret" { OrderService.reconcile(&ui.market) }
        let input=(try? dec.decode([String:String].self,from:Data(String(cString:field).utf8))) ?? [:]
        if ["saveShop","profileImage","removeImage","removePhoto","attached"].contains(key) && ["profile","shopProfile"].contains(ui.page) {
            let previous=MediaService.files(ui.market)
            ui.navigate(key,Int(number),input)
            discard=Array(previous.subtracting(MediaService.files(ui.market)))
        }else{ui.navigate(key,Int(number),input)}
    }
    if key != "interpret" { discard += AccountService.purge(&ui.market) }
    if ui.signed || ui.page=="grace" {
        if ui.market.me.erased==true {ui=Screen(market:ui.market)}
        else if !ui.market.me.active {ui=Screen(market:ui.market);ui.page="grace"}
    }
    guard let session=try? enc.encode(ui),let store=try? enc.encode(ui.market) else{return nil}
    let alerts=ui.signed && viewer==ui.market.current && ui.market.me.notifications ? ui.market.orderNotices.prefix(max(0,ui.market.orderNotices.count-notices)).filter{$0.user==viewer}:[]
    let model=Display(restoreOffset:ui.restoreOffset,progress:ui.page=="orders" && ui.flow.page=="processing",orderPage:ui.page=="orders" ? ui.flow.page:"",alerts:alerts,unread:ui.signed ? ChatService.unread(ui.market):0,state:ui.core,tabs:ui.core.tabs,
        initials:ui.signed ? ui.market.me.initials:"",
        avatar:ui.signed ? (ui.market.shop.avatar?.file ?? ""):"",
        tab:ui.tab,blocks:ui.blocks,message:ui.core.message,signed:ui.signed,back:ui.back,route:ui.page,invoice:ui.pdf,dueAmount:ui.bill?.amount ?? 0,session:String(decoding:session,as:UTF8.self),storage:String(decoding:store,as:UTF8.self),
        theme:ui.market.me.account.theme,policy:[ProfileConfig.minimumPassword,ProfileConfig.minimumLetters,ProfileConfig.minimumNumbers,ProfileConfig.requireDifferentPassword ? 1:0],prompt:ProfileConfig.deletionPrompt,discard:discard,replyAlerts:ui.market.me.account.alerts[2])
    guard let bytes=try? enc.encode(model) else{return nil}
    return strdup(String(decoding:bytes,as:UTF8.self))
}


private extension Screen {
    var bill:Bill? {
        guard signed,let b=InvoiceService.get(market,billID) else{return nil}
        return InvoiceService.refreshed(market,b)
    }
    var billList:[Bill] {InvoiceService.list(market,sales:billingSales,filter:billFilters)}
    var sellerIDs:[Int] {Array(Set(InvoiceService.list(market,sales:false).map{$0.seller})).sorted()}
    var pdf:[String] {
        guard page=="document",let b=bill,b.issued != nil else{return []}
        return [b.fileName,DocumentPDF.render(b,french:billFrench).base64EncodedString()]
    }
    mutating func showBill(_ id:String){
        guard let b=InvoiceService.get(market,id) else{error="Document unavailable.";return}
        billID=id;page="document";let display=InvoiceService.refreshed(market,b)
        billFrench=display.french;paymentMethod=display.method
        draft=["terms":display.terms,"withholding":"0"]
        due=nil
    }
    mutating func checkLink(_ link:String){
        guard let found=InvoiceService.verify(market,link) else{error="No matching issued document for this account on this device.";page="documents";return}
        billingSales=found.seller==market.current;buyer = !billingSales
        showBill(found.id);verified=found.id
    }
    mutating func handleDocument(_ k:String,_ index:Int,_ inputs:[String:String])->Bool {
        guard signed else{return false}
        switch k {
        case "verifyLink":checkLink(inputs["result"] ?? "")
        case "listBills":
            page="documents";billingSales = !buyer;billFilters=BillFilter();draft=[:];verified=""
        case "documents":page="documents";draft=[:]
        case "billStatus":billFilters.status=index
        case "billSeller":billFilters.seller=index==0 ? nil:sellerIDs[index-1]
        case "dateFrom":billFilters.from=index==0 ? nil:index
        case "dateThrough":billFilters.through=index==0 ? nil:index
        case "clearDates":billFilters=BillFilter()
        case "showDocument":if billList.indices.contains(index){showBill(billList[index].id)}
        case "historyDocument":
            if let r=invoice,let b=market.issuedDocument(r){
                billingSales=false;billFilters=BillFilter();showBill(b.id)
            }
        case "createDocument":page="unbilled"
        case "draftOrder":
            let orders=InvoiceService.unbilled(market)
            if orders.indices.contains(index),let id=InvoiceService.manual(&market,order:orders[index].id){showBill(id)}
        case "billRef":
            if let b=bill,let order=market.linkedOrder(b) {openFlow(order)}
            else {page="orderRef"}
        case "document":page="document"
        case "billLanguage":billFrench=index==1
        case "method":paymentMethod=PayMethod(rawValue:index) ?? .cash
        case "due":due=index==0 ? nil:index
        case "issue":
            let raw=draft["withholding"] ?? ""
            guard InvoiceService.issue(&market,billID,method:paymentMethod,due:due,withholding:raw.isEmpty ? 0:Int(raw) ?? -1,terms:draft["terms"]) else{error="Check the due date and withholding amount.";return true}
            draft=[:]
        case "partialPayment","payInFull":
            let amount=k=="payInFull" ? bill?.balance ?? 0:Int(draft["received"] ?? "") ?? 0
            if InvoiceService.pay(&market,billID,amount:amount,method:paymentMethod){draft=[:]}
            else {error="Enter an amount greater than zero up to the balance due."}
        case "credit":
            if let note=InvoiceService.credit(&market,billID){showBill(note)}
        case "related":
            if let id=bill?.original ?? market.documents.first(where:{$0.original==billID})?.id {showBill(id)}
        case "problem":
            if let room=InvoiceService.problem(&market,billID){thread=room;chatOrigin="document";page="chat";draft=[:];ChatService.markRead(&market,room)}
            else {error="Messaging blocked or document unavailable."}
        default:return false
        }
        return true
    }
    func documentBlocks()->[Block] {
        var blocks=[Block]()
        func note(_ s:String){blocks.append(Block("note",s))}
        func card(_ title:String,_ detail:String){blocks.append(Block("card",title,detail))}
        func button(_ name:String,_ action:String,primary:Bool=false){blocks.append(Block(primary ? "button":"link",name,"",action))}
        func field(_ name:String,_ key:String){blocks.append(Block("field",name,draft[key] ?? "",key))}
        func menu(_ name:String,_ key:String,_ labels:[String],_ selected:Int){
            blocks.append(Block("period",name,labels[selected],key,labels,selected))
        }
        func datePicker(_ name:String,_ key:String,_ day:Int?){
            blocks.append(Block("date",name,day.map{Days.text($0)} ?? "Optional",key,[],day ?? 0))
        }
        if page=="documents" {
            blocks.append(Block("hero","Invoices",billingSales ? "Shop documents":"Your invoices & receipts"))
            menu("Status","billStatus",BillFilter.names,billFilters.status)
            if !billingSales {
                let sellers=sellerIDs
                let selected=billFilters.seller.flatMap{sellers.firstIndex(of:$0)}.map{$0+1} ?? 0
                menu("Seller","billSeller",["All sellers"]+sellers.map{market.members[$0].profile.name},selected)
            }
            datePicker("From","dateFrom",billFilters.from);datePicker("Through","dateThrough",billFilters.through)
            if billFilters.from != nil || billFilters.through != nil || billFilters.seller != nil || billFilters.status != 0 {button("Reset filters","clearDates")}
            if billingSales{button("Create from completed order","createDocument",primary:true)}
            let bills=billList
            if bills.isEmpty {note("No matching documents. Reset filters or check back after an order is paid.")}
            for (i,b) in bills.enumerated(){
                let label=billingSales ? b.customer.name:b.vendor.shop
                let detail=b.kind.label(false)+" · "+b.state.label(false)+"\n"+(b.number ?? b.ref(false))+"\n"+Days.text(b.date)+" · "+b.money(b.total)
                blocks.append(Block("row",label,detail,"showDocument",[],i))
            }
        }else if page=="unbilled"{
            blocks.append(Block("hero","Completed orders","Choose an order to prepare a draft."))
            let orders=InvoiceService.unbilled(market)
            if orders.isEmpty{note("No unbilled orders. Complete an order first.")}
            for (i,r) in orders.enumerated(){
                blocks.append(Block("row",r.item,market.members[r.buyer].fullName+" · "+Days.text(r.date),"draftOrder",[],i))
            }
        }else if let b=bill {
            let fr=billFrench
            func t(_ en:String,_ french:String)->String {fr ? french:en}
            if page=="orderRef" {
                blocks.append(Block("hero",b.ref(fr),b.reference))
                if let r=market.members[b.buyer].desk.orders.first(where:{$0.key==b.reference}){
                    card(r.label,r.area+" · "+core.times[r.due])
                }else if let order=market.records.first(where:{$0.id==b.reference}){
                    card(order.item,Days.text(order.date)+" · "+order.outcome)
                }
                card(b.vendor.shop,b.customer.name)
                return blocks
            }
            blocks.append(Block("hero",b.kind.label(fr),b.state.label(fr)+" · "+b.money(b.total)))
            blocks.append(Block("choice","","","billLanguage",["English","Français"],fr ? 1:0))
            if verified==b.id {note(t("Found in local records","Trouvé dans les documents locaux"))}
            note((b.number ?? t("Draft","Brouillon"))+" · "+b.localizedDate(b.date,fr))
            if let date=b.due {note(t("Due","Échéance")+" · "+b.localizedDate(date,fr))}
            button(b.ref(fr),"billRef")
            if let number=b.originalNumber {button(number,"related")}
            if let number=market.documents.first(where:{$0.original==b.id})?.number {button(number,"related")}
            if b.issued != nil {
                button(t("Preview PDF","Aperçu PDF"),"previewPDF")
                button(t("Download PDF","Télécharger le PDF"),"pdf")
                button(t("Share PDF","Partager le PDF"),"sharePDF")
                if b.buyer==market.current {button(t("Report a problem","Signaler un problème"),"problem")}
            }
            var seller=[b.vendor.shop,b.vendor.name,b.vendor.phone,b.vendor.address]
            if b.kind == .invoice {seller.append("TIN "+b.vendor.tin+" · "+t("VAT registered","Assujetti à la TVA"))}
            card(t("Seller","Vendeur"),seller.joined(separator:"\n"))
            card(t("Buyer","Acheteur"),b.customer.name+"\n"+b.customer.phone+(b.customer.tin.isEmpty ? "":"\nTIN "+b.customer.tin))
            for line in b.lines {
                let quantity="\(line.quantity) "+b.unitName(line.unit,fr)+" × "+b.money(line.price)
                let discount=t("Discount","Remise")+" · "+b.money(line.discount)
                let tax=t("Tax","Taxe")+" "+TaxConfig.rateLabel(line.rate)+" · "+b.money(line.chargedTax)
                card(line.name,[quantity,discount,tax,"Total · "+b.money(line.net+line.chargedTax)].joined(separator:"\n"))
            }
            card(b.money(b.total),b.summary(fr).map{$0.0+" · "+$0.1}.joined(separator:"\n"))
            if b.issued != nil {
                card(b.paymentLabel(fr),b.method.label(fr)+"\n"+t("Paid","Payé")+" · "+b.money(b.paid)+"\n"+t("Balance due","Solde dû")+" · "+b.money(b.balance))
                for p in b.payments{note(b.localizedDate(p.date,fr)+" · "+p.method.label(fr)+" · "+b.money(p.amount))}
                if !b.terms.isEmpty {note(b.terms)}
            }
            if b.seller==market.current && b.kind != .credit && b.cancelled==nil {
                if b.issued==nil || b.balance>0 {menu(t("Payment","Paiement"),"method",PayMethod.allCases.map{$0.label(fr)},paymentMethod.rawValue)}
                if b.issued==nil{
                    datePicker("Due date","due",due)
                    field("Withholding tax · FBu","withholding")
                    field("Notes and terms","terms")
                    button("Issue","issue",primary:true)
                }else{
                    if b.balance>0 {
                        field("Amount received · FBu","received")
                        button("Record partial payment","partialPayment")
                        button("Mark as paid","payInFull",primary:true)
                    }
                    if market.trades.contains(where:{$0.bill==b.id}) {note("Manage refunds from the order.")} else {button("Issue Credit Note","credit")}
                }
            }
            if b.kind == .invoice{
                card(t("Tax authority validation","Validation fiscale")+" · "+(TaxConfig.countries[b.country]?.system ?? ""),t("Registration number · Registration date · Signature\nComing soon","Numéro d’enregistrement · Date d’enregistrement · Signature\nBientôt disponible"))
            }
        }else{note("Document unavailable.")}
        if !error.isEmpty{blocks.insert(Block("error",error),at:min(blocks.count,1))}
        return blocks
    }
}

private extension Screen {
    mutating func openFlow(_ o:Trade){
        flow=OrderFlow();flow.show(market,o)
        page="orders";draft=[:]
    }
    mutating func orderAction(_ key:String,_ index:Int,_ input:[String:String])->Bool {
        if ["ask","history","shop","more","listBills","invoice","verifyLink"].contains(key){returnToOrder=false}
        let roots=["ordersBuyer":"buyer","ordersSeller":"seller","ordersRider":"rider","ordersCart":"cart","ordersFees":"fees","ordersWallet":"wallet"]
        if let role=roots[key] {flow=OrderFlow(role);page="orders";draft=[:];return true}
        if key=="askOrder",let r=core.selected,let o=market.trades.first(where:{$0.ask==r.key && $0.buyer==market.current}) {openFlow(o);return true}
        if key=="chatOrder",let o=market.trades.first(where:{$0.thread==thread && $0.party(market.current)}) {openFlow(o);return true}
        if key=="resumeOrder"{page="orders";returnToOrder=false;return true}
        guard page=="orders" else{return false}
        for k in ["destination","reason","vehicle","rideFee","deliveryFee","walletPhone"] {if let v=input[k]{flow.fields[k]=v}}
        if key=="attached",flow.page=="issue",let photo=attachment(input),flow.photos.count<5 {flow.photos.append(photo);return true}
        if key=="orderTick"{return true}
        guard key.hasPrefix("o.") else{return false}
        if let o=flow.order(market) {
            switch key {
            case "o.chat":
                thread=o.thread;chatOrigin="orders";page="chat";draft=[:];ChatService.markRead(&market,thread);return true
            case "o.bill","o.credit":
                if let id=key=="o.bill" ? o.bill:o.credit {returnToOrder=true;showBill(id)}
                return true
            case "o.rate":
                if let i=market.purchases.firstIndex(where:{$0.id==o.id}) {
                    selected=i;returnToOrder=true;page="invoice";perform("rating",0,[:])
                }
                return true
            default:break
            }
        }
        flow.update(&market,key,index)
        return true
    }
}

private extension Screen {
    mutating func rateAction(_ key:String,_ index:Int,_ input:[String:String])->Bool {
        guard var d=rateEdit else{return false}
        d.price=input["ratePrice"] ?? d.price;d.percent=input["rateVAT"] ?? d.percent
        d.days=input["rateDays"] ?? d.days;d.note=input["rateNote"] ?? d.note
        d.minimum=input["rateMin"] ?? d.minimum
        switch key {
        case "rateType":d.unit=RateUnit.allCases[index]
        case "rateMode":d.automatic=index==1
        case "rateOn":d.enabled.toggle()
        case "rateRemove":listing.rates?.removeAll{$0.id==d.id};page="editor"
        case "cancelRate":page="editor"
        case "ratePreview":break
        case "saveRate":
            if let issue=d.problem(listing){error=issue}
            else if let value=d.value {listing.put(value);page="editor"}
        default:return false
        }
        rateEdit=page=="rateEditor" ? d:nil
        return true
    }
    func rateBlocks()->[Block] {
        guard let d=rateEdit else{return []}
        let units=RateUnit.allCases.map{$0.rawValue.capitalized}
        var b=[Block("hero","Duration price","One rate per duration")]
        if !error.isEmpty {b.append(Block("error",error))}
        b.append(Block("period","Duration",d.unit.rawValue.capitalized,"rateType",units,RateUnit.allCases.firstIndex(of:d.unit) ?? 0))
        if d.unit == .day {b.append(Block("field","Days per package",d.days,"rateDays"))}
        if d.unit != .hour {
            b.append(Block("choice","Pricing","","rateMode",["Manual price","Auto calculate"],d.automatic ? 1:0))
        }
        if d.automatic && d.unit != .hour {b.append(Block("note","Daily rate × actual calendar days. Preview uses today’s date."))}
        b.append(Block("field",d.automatic && d.unit != .hour ? "Daily price · FBu":"Price · FBu",d.price,"ratePrice"))
        b.append(Block("field","VAT · %",d.percent,"rateVAT"))
        b.append(Block("field","Minimum units (default 1)",d.minimum,"rateMin"))
        b.append(Block("field","Short note (optional)",d.note,"rateNote"))
        b.append(Block("switch","Available to book","","rateOn",[],d.enabled ? 1:0))
        b.append(Block("link","Calculate preview","","ratePreview"))
        if let rate=d.value {b.append(Block("card",rate.display(),rate.detail))}
        b.append(Block("button","Save duration","","saveRate"))
        if listing.rates?.contains(where:{$0.id==d.id})==true {b.append(Block("link","Remove duration","","rateRemove"))}
        return b
    }
}

private extension Screen {
    mutating func securityAction(_ key:String,_ f:[String:String]){
        error=""
        let proof=f["authProof"] ?? "",otp=f["otp"] ?? ""
        switch key {
        case "secureSave":
            let next=f["nextProof"] ?? "",confirm=f["matchProof"] ?? "",valid=f["valid"]=="1"
            if page=="resetCode" {
                error=AccountService.reset(&market,phone:pendingNumber,otp:otp,new:next,confirm:confirm,valid:valid) ?? ""
            }else if page=="changePassword"{
                error=AccountService.change(&market,current:proof,new:next,confirm:confirm,valid:valid) ?? ""
            }else{return}
            if error.isEmpty {
                if resetOutside {self=Screen(market:market)}else{page="settings";trail.removeAll{$0.page != "more"}}
                feedback="Password changed · Other devices signed out (simulation)"
            }
        case "phoneVerify" where page=="phoneCode":
            error=AccountService.setPhone(&market,pendingNumber,otp:otp) ?? ""
            if error.isEmpty {_=restorePrevious();_=restorePrevious();feedback="Phone verified and updated."}
        case "deleteNow" where page=="deleteFinal":
            let reason=reasonIndex==4 ? f["other"] ?? "":ProfileConfig.reasons[reasonIndex]
            error=AccountService.deactivate(&market,word:f["word"] ?? "",proof:proof,otp:"",reason:reason) ?? ""
        case "saveShop" where page=="shopProfile":
            if let name=f["holder"]{draft["holder"]=name}
            var d=shopEdit
            if let name=f["holder"] {d.holder=name.trimmingCharacters(in:.whitespacesAndNewlines)}
            error=ShopService.save(&market,key:branch,details:d,number:f["destinationNumber"] ?? "",proof:proof) ?? ""
            if error.isEmpty {
                draft=[:];shopEdit=ShopService.get(market,market.current,branch)
                feedback="Shop profile saved."
            }
        default:break
        }
    }
    mutating func profileAction(_ k:String,_ index:Int,_ input:[String:String])->Bool {
        if k.hasPrefix("toggle.") {
            let parts=k.split(separator:".")
            if parts.count==3,let i=Int(parts[2]) {
                if parts[1]=="notification"{market.me.account.alerts[i].toggle()}
                else {shopEdit.toggle(String(parts[1]),i)}
            }
            return true
        }
        switch k {
        case "allOut":market.me.account.sessionGeneration+=1;self=Screen(market:market)
        case "prefLanguage":AccountService.language(&market,index)
        case "theme":market.me.account.theme=index
        case "reasonIndex":reasonIndex=index
        case "cancelDelete":
            while page != "settings" && restorePrevious() {}
            page="settings"
        case "emailSave":
            if let issue=AccountService.setEmail(&market,draft["newEmail"] ?? ""){error=issue}
            else{_=restorePrevious();feedback="Email updated."}
        case "resetPhone":
            resetOutside=page=="signin";page=k;draft=["newNumber":resetOutside ? "":market.me.account.phone]
        case "phoneCode","resetCode":
            pendingNumber=Market.identity(draft["newNumber"] ?? "")
            guard Market.phoneOK(pendingNumber) else{error="Enter a valid phone number.";return true}
            if k=="resetCode" {
                guard let id=AccountService.lookup(market,pendingNumber),market.members[id].account.verified,
                      resetOutside || id==market.current else{error="Use your verified phone number.";return true}
            }
            page=k;draft=[:]
        case "helpSave":
            guard let value=draft["support"],!value.isEmpty else{error="Enter a message.";return true}
            market.me.account.reports.append(page+" · "+value)
            _=restorePrevious();feedback="Saved locally. Support delivery is coming soon."
        case "shops","phoneNumber","emailEdit","changePassword","help","reportIssue","termsPage","privacyPage","deleteWarning","blockers","deleteFinal":
            if k=="deleteFinal" && !AccountService.blockers(market).isEmpty {return true}
            page=k;draft=k=="emailEdit" ? ["newEmail":market.me.account.email]:[:];reasonIndex=0
        case "shopProfile":
            branch=WalletService.shops(market)[index].id
            shopEdit=ShopService.get(market,market.current,branch)
            page=k;draft=[:];month=Days.start(Days.today)
        case "shopStatus":shopEdit.status=index
        case "shopNetwork":shopEdit.network=index
        case "invoiceLanguage":shopEdit.billing.french=index==1
        case "shopChat":
            guard let id=ShopService.chat(&market,index,publicKey) else{error="Chat unavailable.";return true}
            thread=id;chatOrigin=page;page="chat";draft=[:];ChatService.markRead(&market,id)
        case "weekday" where page=="shopProfile":shopEdit.toggle("days",index)
        case "profileImage","removeImage":
            let value=k=="removeImage" ? nil:attachment(input)
            if page=="shopProfile" {if index==1{shopEdit.banner=value}else{shopEdit.logo=value}}
            if page=="profile" {MediaService.set(&market,index==1 ? "banner":"picture",value)}
        default:return false
        }
        return true
    }
    func header(_ banner:Attachment?,_ photo:Attachment?,_ initials:String)->Block {
        Block("profileHeader",initials,"","",[banner?.file ?? "",photo?.file ?? ""])
    }
    func portrait(_ id:Int)->Block {
        guard market.members.indices.contains(id) else{return Block("note","Verified purchase")}
        let u=market.members[id]
        return Block("portrait",u.first,u.initials,"",[u.profile.avatar?.file ?? ""])
    }
    func profileBlocks()->[Block] {
        let a=market.me.account,d=shopEdit
        var b=[Block]()
        func hero(_ name:String,_ sub:String=""){b.append(Block("hero",name,sub))}
        func section(_ title:String){b.append(Block("section",title))}
        func note(_ value:String){b.append(Block("note",value))}
        func field(_ label:String,_ key:String,_ kind:String="field"){b.append(Block(kind,label,draft[key] ?? "",key))}
        func row(_ name:String,_ key:String,_ sub:String="",_ i:Int=0){b.append(Block("row",name,sub,key,[],i))}
        func action(_ name:String,_ key:String,_ kind:String="button"){b.append(Block(kind,name,"",key))}
        func menu(_ name:String,_ key:String,_ list:[String],_ i:Int){b.append(Block("period",name,list[i],key,list,i))}
        func toggle(_ name:String,_ key:String,_ on:Bool){b.append(Block("switch",name,"",key,[],on ? 1:0))}
        func shops(){
            for (i,branch) in WalletService.shops(market).enumerated(){
                row(branch.name,"shopProfile",ShopService.get(market,market.current,branch.id).completeness,i)
            }
        }
        func schedule(_ days:[Int]){
            let busy=market.blockedHours(market.current)
            let states=(month..<Days.start(month,1)).map{String(BookingCalendar.dayState($0,busy))}
            b.append(Block("calendar",Days.text(month,monthOnly:true),String(states.count),"month",days.map{String($0)}+["busy:"+states.joined()],Days.weekday(month)))
            note("Tap weekdays to change your regular schedule.")
            b.append(Block("week","","","weekday",days.map{String($0)}))
        }
        func media(_ title:String,_ picture:Attachment?,_ banner:Attachment?){
            b.append(Block("media",title,"","",[],picture==nil ? 0:1))
            b.append(Block("media","Banner","","",[],banner==nil ? 2:3))
        }
        switch page {
        case "settings":
            hero("Settings","Saved on this device")
            section("Account");row("Edit profile","profile",market.me.fullName);row("Phone number","phoneNumber",a.phone);row("Email","emailEdit",a.email.isEmpty ? "Optional":a.email)
            section("Security");row("Change password","changePassword");row("Sign out of all devices","allOut","Other sessions are simulated")
            section("Preferences");menu("Language","prefLanguage",ProfileConfig.languages,a.language);menu("Theme","theme",ProfileConfig.themes,a.theme)
            menu("Pickup area","area",core.zones,core.area)
            section("Notifications");toggle("In-app notifications","notifications",market.me.notifications)
            for (i,name) in ProfileConfig.notifications.enumerated(){toggle(name,"toggle.notification."+String(i),a.alerts[i])}
            section("Privacy")
            for title in ProfileConfig.permissions {b.append(Block("permission",title))}
            section("Support");row("Help / Contact support","help");row("Report a problem","reportIssue")
            section("Legal");row("Terms of Service","termsPage");row("Privacy Policy","privacyPage")
            section("About");b.append(Block("version","App version"))
            section("Danger zone");action("Delete account","deleteWarning","danger")
        case "profile":
            b.append(header(a.banner,market.shop.avatar,market.me.initials))
            b.append(Block("card",market.me.fullName,a.area+" · Member since "+Days.text(a.joined)+(a.verified ? "\n✓ Phone verified":"")))
            media("Profile picture",market.shop.avatar,a.banner)
            field("First name","first");field("Middle name","middle");field("Last name","last");field("Neighbourhood","neighbourhood")
            action("Save profile","saveProfile")
            section("My shops");shops();section("Main shop availability");schedule(market.shop.days)
        case "shops":hero("Shop Profile","Choose a shop to manage");shops()
        case "shopProfile":
            section("Shop Profile")
            b.append(header(d.banner,d.logo,String(d["name"].prefix(1))))
            b.append(Block("card",d["name"],d.completeness))
            media("Shop logo",d.logo,d.banner)
            row("Public shop page","reviews","Last saved version",market.current)
            for (i,items) in ShopDetails.fields.enumerated(){
                section(ShopDetails.sections[i])
                if i==0 {note("Shop code · "+ShopService.code(market,market.current,branch))}
                if i==2 {schedule(d.days)}
                if i==3 {toggle("Registered business","toggle.business.0",d.business)}
                for (key,label) in items {b.append(Block("field",label,d.field(key),"s."+key))}
                if i==0 {
                    section("Languages spoken")
                    for (n,title) in ProfileConfig.languages.enumerated(){toggle(title,"toggle.lang."+String(n),d.languages.contains(n))}
                }
                if i==2 {
                    for (n,method) in Delivery.allCases.prefix(3).enumerated(){toggle(method.rawValue,"toggle.delivery."+String(n),d.delivery.contains(method))}
                }
            }
            toggle("VAT registered","toggle.vat.0",d.billing.vat)
            toggle("Withholding tax applicable","toggle.withholding.0",d.withholding)
            menu("Document language","invoiceLanguage",["English","Français"],d.billing.french ? 1:0)
            section(ShopDetails.sections[4]);note(d.payout+" · "+d.holder)
            note("Bank payouts coming soon. Use "+market.me.fullName+" or the business name.")
            menu("Mobile money","shopNetwork",ShopService.networks,d.network)
            b.append(Block("field","Account holder",draft["holder"] ?? d.holder,"holder"))
            field("New payout number (optional)","destinationNumber","privateField")
            if !d.lastFour.isEmpty {field("Password for payout changes","currentSecret","privateField")}
            section(ShopDetails.sections[5]);note(d.badges(a));menu("Shop status","shopStatus",ShopService.statuses,d.status)
            note("Save incomplete shops as temporarily closed.")
            action("Save shop profile","saveShop")
            section(ShopDetails.sections[6]);if d.audit.isEmpty{note("No changes yet.")};for entry in d.audit{note(entry)}
        case "phoneNumber","resetPhone":
            hero(page=="phoneNumber" ? "Phone number":"Forgot password?")
            field(page=="phoneNumber" ? "New phone number":"Verified phone number","newNumber")
            action("Send code",page=="phoneNumber" ? "phoneCode":"resetCode")
        case "phoneCode":hero("Confirm "+pendingNumber,"Demo code · "+Market.otp);field("Verification code","otp");action("Confirm","phoneVerify")
        case "emailEdit":hero("Email");field("Email (optional)","newEmail");action("Save email","emailSave")
        case "changePassword","resetCode":
            if page=="resetCode" {hero("Reset password",pendingNumber+" · Demo code "+Market.otp);field("Verification code","otp")}
            else{hero("Change password");field("Current password","currentSecret","privateField");action("Forgot password?","resetPhone","link")}
            field("New password","nextSecret","privateField");field("Confirm new password","againSecret","privateField")
            b.append(Block("rules",""));action("Save password","secureSave")
        case "help","reportIssue":
            hero(page=="help" ? "Help / Contact support":"Report a problem","For order problems use My Orders. Never share passwords or payment information.")
            field("Message","support");note("Local demo · No message will be sent.");action("Save support request","helpSave")
        case "termsPage","privacyPage":hero(page=="termsPage" ? "Terms of Service":"Privacy Policy","Coming soon")
        case "deleteWarning":
            b.append(Block("warning","⚠  Delete your Hafi account?"))
            note("Your profile and shops will be hidden immediately. Your profile, shops, listings, favorites, chats and Asks will be permanently deleted after \(ProfileConfig.graceDays) days. This cannot be undone.")
            note("Invoices and payment records will be anonymized and retained for the period required by tax law.")
            action("Cancel","cancelDelete");action("Proceed","blockers","danger")
        case "blockers":
            let list=AccountService.blockers(market)
            hero(list.isEmpty ? "No outstanding activity":"Resolve before continuing")
            for (name,route) in list{row(name,"orders"+route.capitalized,"Open to resolve")}
            if list.isEmpty {action("Continue","deleteFinal")}
            action("Cancel","cancelDelete","link")
        case "deleteFinal":
            hero("Confirm deletion")
            menu("Reason (optional)","reasonIndex",ProfileConfig.reasons,reasonIndex)
            if reasonIndex==4 {field("Other reason","other")}
            field("Type DELETE","word");field("Current password","currentSecret","privateField")
            action("Cancel","cancelDelete");action("Delete account","deleteNow","danger")
        case "grace":
            hero("Account deactivated","Your shops are hidden. Permanent deletion is scheduled for "+Days.text(a.deleteOn ?? Days.today)+".")
            action("Restore my account","restore");action("Sign Out","logout","link")
        default:break
        }
        return b
    }
}
