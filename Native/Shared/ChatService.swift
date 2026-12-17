import Foundation
import HafiKernel

struct ChatMessage:Codable,Equatable,Identifiable {
    var id=UUID().uuidString
    var sender:Int, body:String, time=Date().timeIntervalSince1970
    var read=false, photo:Attachment?, audio:String?, offer:Int?
    var preview:String {photo != nil ? "Photo":audio != nil ? "Voice note":body}
    var stamp:String {ChatService.age(time)}
}

struct Room:Identifiable {
    var id:String, buyer:Int, seller:Int, order:Int, index:Int
    var name:String, avatar:Attachment?, title:String, area:String, quote:Quote
    var buying:Bool, pending:Bool, accepted:Bool, blocked:Bool
    var peer:Int {buying ? seller:buyer}
    var messages:[ChatMessage] {quote.messages ?? []}
    var unread:Int {messages.filter{!$0.read && $0.sender==peer}.count}
    var subtitle:String {title+" · "+area+" · "+(accepted ? "Accepted":pending ? "Open":"Closed")}
}

struct Nearby:Identifiable {
    let id:String, buyer:Int, title:String, category:String, area:String, km:Double, due:Int, posted:Double
    let photos:[Attachment]
    let room:String?
    var description:String {category+" · "+area+" · \(km) km"}
}
struct NearbyFilters:Codable,Equatable {
    static let distances=[1,3,5,10,25]
    static let categories=["All categories"]+AIService.categories
    var category=0,distance=3,urgency=0
    var distanceLabels:[String]{Self.distances.map{"\($0) km"}}
    func includes(_ card:Nearby)->Bool {
        (category==0 || Self.categories[category]==card.category) &&
        (urgency==0 || urgency-1==card.due) && card.km<=Double(Self.distances[distance])
    }
}

// One conversation per response, stored on the buyer's quote. Both parties
// address it by stable ID, never by a position that changes after a new Ask.
enum ChatService {
    static func age(_ time:Double)->String {
        let seconds=max(0,Int(Date().timeIntervalSince1970-time))
        if seconds<60{return "Now"}
        if seconds<3600{return "\(seconds/60)m ago"}
        if seconds<86400{return "\(seconds/3600)h ago"}
        return "\(seconds/86400)d ago"
    }
    static func blocked(_ m:Market,_ peer:Int)->Bool {
        m.me.blocked?.contains(peer)==true || m.members[peer].blocked?.contains(m.current)==true
    }
    static func roomList(_ m:Market,query:String="")->[Room] {
        var result=[Room]()
        for (buyer,user) in m.members.enumerated() where user.active {
            for (order,r) in user.desk.orders.enumerated(){
                for (index,q) in r.quotes.enumerated(){
                    guard let id=q.thread,let seller=q.seller,m.members.indices.contains(seller),m.members[seller].active,
                          buyer==m.current || seller==m.current else{continue}
                    let buying=buyer==m.current,peer=buying ? seller:buyer
                    let profile=m.members[peer].profile
                    let name=buying ? r.targetShop.map{ShopService.get(m,seller,$0)["name"]} ?? profile.name:user.fullName
                    guard query.isEmpty || AIService.clean(name).contains(AIService.clean(query)) else{continue}
                    let accepted=r.chosen==index && r.collected != false
                    let title=buying ? r.label:publicTitle(r)
                    let area=buying || accepted ? r.area:district(r,user)
                    result.append(Room(id:id,buyer:buyer,seller:seller,order:order,index:index,name:name,avatar:profile.avatar,title:title,area:area,quote:q,buying:buying,pending:r.pending,accepted:accepted,blocked:blocked(m,peer)))
                }
            }
        }
        return result.sorted{($0.messages.last?.time ?? 0)>($1.messages.last?.time ?? 0)}
    }
    static func unread(_ m:Market)->Int {m.me.account.alerts[1] ? roomList(m).filter{!$0.blocked}.reduce(0){$0+$1.unread}:0}
    static func room(_ m:Market,_ id:String)->Room? {roomList(m).first{$0.id==id}}
    // A private enquiry is hidden from Nearby Asks and never opens a checkout on tap.
    static func enquire(_ m: inout Market, id: String) -> String? {
        let draft = m.desk.draft
        guard let match = m.matches(draft).first(where: { $0.id == id }) else { return nil }
        let key = draft.enquiryKey ?? UUID().uuidString
        if let prior = m.desk.orders.first(where: {
            $0.enquiryKey == key && $0.pending && $0.direct == match.seller && $0.targetShop == match.branch
                && $0.quotes.first?.listingID == match.item.id
        }), let thread = prior.quotes.first?.thread {
            markRead(&m, thread)
            return thread
        }
        let thread = UUID().uuidString
        var quote = match.quote
        quote.total = 0
        quote.tax = nil
        quote.reason = nil
        quote.thread = thread
        let shop = ShopService.get(m, match.seller, match.branch)
        let enquiry = Request(
            part: match.item.name, amount: draft.count, area: shop["area"], due: draft.urgency,
            quotes: [quote], orderOnly: true, enquiryKey: key, key: UUID().uuidString,
            direct: match.seller, category: draft.category, targetShop: match.branch,
            itemKey: draft.itemKey, unit: draft.unit)
        m.desk.draft.enquiryKey = key
        m.desk.orders.append(enquiry)
        return thread
    }

    // Opens only on the buyer's consent, from a row still on the fallback list. It sends nothing,
    // names no listing or price, and reuses one pending enquiry per seller, shop and item.
    static func askPastSeller(
        _ m: inout Market, id: String, draft: AskDraft, browsing: Bool = false, filter: RateFilter = RateFilter(),
        today: Int = Days.today
    ) -> String? {
        guard
            case .nothingFound(let sellers) = MatchingService.outcome(
                m, draft: draft, browsing: browsing, filter: filter, today: today),
            let past = sellers.first(where: { $0.id == id })
        else { return nil }
        let item = AIService.clean(draft.itemKey ?? "")
        if let prior = m.desk.orders.first(where: {
            $0.orderOnly == true && $0.pending && $0.direct == past.seller && $0.targetShop == past.branch
                && $0.quotes.first?.listingID == nil && AIService.clean($0.itemKey ?? "") == item
        }), let thread = prior.quotes.first?.thread {
            markRead(&m, thread)
            return thread
        }
        let thread = UUID().uuidString
        let shop = ShopService.get(m, past.seller, past.branch)
        let quote = Quote(shop: past.shop, total: 0, minutes: 0, thread: thread, seller: past.seller, km: past.km)
        let enquiry = Request(
            part: item.capitalized, amount: draft.count, area: shop["area"], due: draft.urgency, quotes: [quote],
            orderOnly: true, enquiryKey: UUID().uuidString, key: UUID().uuidString, direct: past.seller,
            category: draft.category, targetShop: past.branch, itemKey: draft.itemKey, unit: draft.unit)
        m.desk.orders.append(enquiry)
        return thread
    }

    // Prefilled in the composer. The buyer edits and sends it.
    static func pastSellerPrompt(_ draft: AskDraft) -> String {
        let item = AIService.clean(draft.itemKey ?? "")
        return "Hello, do you have " + (item.isEmpty ? "this" : item) + " available now?"
    }

    static func open(_ m:inout Market,_ index:Int)->String? {
        guard let r=m.desk.selected,r.quotes.indices.contains(index),let seller=r.quotes[index].seller,seller != m.current else{return nil}
        let id=r.quotes[index].thread ?? UUID().uuidString
        let order=m.desk.current
        m.desk.orders[order].quotes[index].thread=id
        markRead(&m,id)
        return id
    }
    static func markRead(_ m:inout Market,_ id:String){
        guard let room=room(m,id) else{return}
        var messages=room.messages
        for i in messages.indices where messages[i].sender != m.current {messages[i].read=true}
        m.members[room.buyer].desk.orders[room.order].quotes[room.index].messages=messages
    }
    static func toggleBlock(_ m:inout Market,_ id:String){
        guard let room=room(m,id) else{return}
        var blocked=m.me.blocked ?? []
        blocked.formSymmetricDifference([room.peer]);m.me.blocked=blocked
    }
    static func report(_ m:inout Market,_ id:String){
        guard let room=room(m,id) else{return}
        var users=m.me.reported ?? [];users.insert(room.peer);m.me.reported=users
    }
    static func send(_ m:inout Market,_ id:String,text:String="",photo:Attachment?=nil,audio:String?=nil,location:String?=nil,offer:Int?=nil)->Bool {
        guard let r=room(m,id),!r.blocked else{return false}
        var q=r.quote
        var message=text.trimmingCharacters(in:.whitespacesAndNewlines)
        if let location {
            guard !r.buying || r.accepted else{return false}
            message="Location · "+location
        }
        if let offer {
            guard !r.buying,r.pending,(1...999999999).contains(offer),!m.shop.days.isEmpty else{return false}
            q.total=offer;q.tax=0;q.reason=nil
            q.availability=slots(m.shop).first
            message="Price offer · "+m.desk.money(offer)
        }
        guard !message.isEmpty || photo != nil || audio != nil else{return false}
        if r.buying && !r.accepted {
            let address=m.members[r.buyer].desk.orders[r.order].area
            if address != r.area {message=message.replacingOccurrences(of:address,with:r.area,options:.caseInsensitive)}
        }
        q.messages=r.messages+[ChatMessage(sender:m.current,body:message,photo:photo,audio:audio,offer:offer)]
        m.members[r.buyer].desk.orders[r.order].quotes[r.index]=q
        return true
    }
    @discardableResult static func accept(_ m:inout Market,_ id:String)->Bool {
        guard let r=room(m,id),r.buying,r.pending,r.quote.total>0,!r.blocked else{return false}
        guard InvoiceService.accepted(&m,order:r.order,quote:r.index) else{return false}
        return send(&m,id,text:"Accepted · "+m.desk.money(r.quote.total))
    }
    static func slots(_ provider:Provider,today:Int=Days.today)->[String] {
        (today..<(today+7)).filter{provider.open($0)}.map{Days.text($0)}
    }
    private static func district(_ request:Request,_ buyer:Member)->String {
        let areas=buyer.desk.zones+["Ngagara","Mutanga","Bwiza","Rohero","Musaga","Kanyosha","Kigobe"]
        return areas.first{request.area.localizedCaseInsensitiveContains($0)} ?? buyer.profile.area
    }
    private static func publicTitle(_ r:Request)->String {
        let filtered=r.part.replacingOccurrences(of:r.area,with:"",options:.caseInsensitive)
        let clean=filtered.replacingOccurrences(of:#"-?\d{1,3}\.\d+\s*[, ]\s*-?\d{1,3}\.\d+"#,with:"",options:.regularExpression).trimmingCharacters(in:.whitespacesAndNewlines)
        return clean.isEmpty ? r.category ?? "Local request":clean
    }
    static func nearby(_ m:Market,filter:NearbyFilters=NearbyFilters())->[Nearby] {
        var result=[Nearby]()
        for (buyer,user) in m.members.enumerated() where user.active && buyer != m.current && !blocked(m,buyer) {
            for r in user.desk.orders where r.pending && r.orderOnly != true && (r.direct==nil || r.direct==m.current) {
                guard let key=r.key else{continue}
                let area=district(r,user)
                let km=r.distance ?? (area==m.shop.area ? 0.8:4.0)
                let thread=r.quotes.first{$0.seller==m.current}?.thread
                let card=Nearby(id:key,buyer:buyer,title:publicTitle(r),category:r.category ?? "Other",area:area,km:km,due:r.due,posted:r.posted ?? 0,photos:r.photos ?? [],room:thread)
                if filter.includes(card){result.append(card)}
            }
        }
        return result.sorted{$0.posted>$1.posted}
    }
    static func respond(_ m:inout Market,_ card:Nearby,price:Int,slot:String,text:String)->String? {
        let message=text.trimmingCharacters(in:.whitespacesAndNewlines)
        guard m.members[card.buyer].active,m.me.active,card.buyer != m.current, (1...999999999).contains(price),!message.isEmpty,
              slots(m.shop).contains(slot),!blocked(m,card.buyer),
              let i=m.members[card.buyer].desk.orders.firstIndex(where:{$0.key==card.id}) else{return nil}
        let r=m.members[card.buyer].desk.orders[i]
        guard r.pending,r.direct==nil || r.direct==m.current else{return nil}
        let existing=r.quotes.firstIndex{$0.seller==m.current}
        if let existing,let id=r.quotes[existing].thread{return id}
        let id=UUID().uuidString
        let shop=r.targetShop ?? WalletService.primary
        let provider=ShopService.provider(m,m.current,shop)
        var q=Quote(shop:provider.name,total:price,minutes:0,seller:m.current,km:card.km,availability:slot)
        // A goods listing moves stock when paid, so it must name the requested item. Otherwise the offer stays unlisted.
        let key = AIService.clean(r.itemKey ?? "")
        q.listingID =
            m.shop.listings.first {
                $0.enabled && ($0.walletShop ?? WalletService.primary) == shop
                    && AIService.category($0.name) == r.category
                    && ($0.service || (!key.isEmpty && AIService.clean($0.name).contains(key)))
            }?.id
        q.thread=id
        q.messages=[ChatMessage(sender:m.current,body:message,offer:price)]
        if let existing {m.members[card.buyer].desk.orders[i].quotes[existing]=q}
        else {m.members[card.buyer].desk.orders[i].quotes.append(q)}
        return id
    }
}
