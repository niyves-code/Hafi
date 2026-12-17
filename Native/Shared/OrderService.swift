import Foundation
import HafiKernel

enum Delivery:String,Codable,CaseIterable {
    case seller="Seller delivers",pickup="Buyer picks up",rider="Hafi rider",visit="Service visit"
}
enum OrderStage:String,Codable,CaseIterable {
    case placed="Placed",booked="Booked",paid="Paid",accepted="Accepted",confirmed="Confirmed"
    case preparing="Preparing",ready="Ready for pickup",transit="On the way",working="In progress"
    case delivered="Delivered",done="Done",completed="Completed",cancelled="Cancelled"
    case requested="Refund requested",refunded="Refunded",disputed="Disputed"
}
struct OrderEvent:Codable,Equatable {
    let stage:OrderStage,time:Double,title:String
}
struct CartItem:Codable,Equatable {
    let buyer:Int,seller:Int,listing:String
    var count:Int
}
struct Trade:Codable,Equatable,Identifiable {
    var id=UUID().uuidString
    var buyer:Int,seller:Int,service:Bool
    var products:[BillLine],listingIDs:[String]
    var duration:ServiceRate?,periods:Int?
    var ask:String?,category:String?,slot:Int?,rider:Int?
    var delivery=Delivery.pickup,address="",pickup="",fee=0
    var walletShop:String?
    var payment=Payment(),stage=OrderStage.placed
    var number="Checkout",thread=UUID().uuidString
    var placed:Double?,accepted:Double?,delivered:Double?,completed:Double?
    var bill:String?,credit:String?
    var events=[OrderEvent]()
    var riderAccepted=false,stockTaken=false,sample=false
    // Item key per product line, snapshotted at completion for past-seller lookups.
    var itemKeys: [String]?
    var reason="",decision="",photos=[Attachment]()
    var reference:String {ask ?? id}
    var title:String {products.map{$0.name}.joined(separator:", ")}
    var itemsTotal:Int {products.reduce(0){$0+$1.total}}
    var total:Int {itemsTotal+fee}
    var tax:Int {products.reduce(0){$0+$1.chargedTax}}
    var lines:[BillLine] {products+(fee>0 ? [BillLine(name:delivery.rawValue,quantity:1,unit:"trip",price:fee,discount:0,rate:0)]:[])}
    var closed:Bool {stage == .cancelled || stage == .refunded}
    var problem:Bool {[.requested,.disputed].contains(stage)}
    var waiting:Bool {placed != nil && accepted==nil && !closed && !problem}
    var handedOver:Bool {stage == .delivered || stage == .done}
    var buyerTab:Int {closed ? 2:stage == .completed ? 1:0}
    var sellerTab:Int {closed || problem ? 3:stage == .completed ? 2:accepted==nil ? 0:1}
    func canReturn(_ now:Double)->Bool {
        guard let time=delivered,handedOver || stage == .completed else{return false}
        return now<=time+OrderConfig.returns && reason.isEmpty
    }
    func party(_ user:Int)->Bool {user==buyer || user==seller || user==rider}
    func canAdvance(_ user:Int)->Bool {
        if delivery == .rider && stage == .transit {return user==rider}
        guard user==seller else{return false}
        if delivery == .rider && stage == .preparing {return false}
        return [.accepted,.confirmed,.preparing,.ready,.transit,.working].contains(stage)
    }
    var next:OrderStage {
        switch stage {
        case .accepted:return .preparing
        case .confirmed:return .transit
        case .preparing:return delivery == .pickup ? .ready:.transit
        case .transit:return service ? .working:.delivered
        case .ready:return .delivered
        case .working:return .done
        default:return stage
        }
    }
}

enum OrderService {
    static var now: Double { Clock.now }
    static func day(_ t:Double)->Int {Int(t+7200)/86400}
    static func stamp(_ t:Double)->String {
        let minute=Int(t+7200)/60%1440
        return Days.text(day(t))+String(format:" · %02d:%02d",minute/60,minute%60)
    }
    static func slotText(_ slot:Int)->String {stamp(Double(slot*3600-7200))}
    static func slots(_ m:Market,_ seller:Int,now:Double=now)->[Int] {
        let o=Trade(buyer:m.current,seller:seller,service:true,products:[],listingIDs:[])
        return BookingCalendar.slots(m,o,now:now)
    }
    static func riders(_ m:Market,_ seller:Int)->[Int] {
        m.members.indices.filter{i in
            let p=m.members[i].profile
            return ShopService.open(m,i) && i != seller && i != m.current && p.rideFee != nil && !(p.vehicle ?? "").isEmpty &&
                p.listings.contains{$0.service && $0.enabled && $0.available && AIService.category($0.name)=="Transport"}
        }
    }
    static func item(_ m:Market,_ seller:Int,_ id:String)->Listing? {
        guard m.members.indices.contains(seller) else{return nil}
        return m.members[seller].profile.listings.first{$0.id==id && $0.enabled && $0.available}
    }
    static func cart(_ m:Market)->[CartItem] {m.basket.filter{$0.buyer==m.current}}
    @discardableResult static func change(_ m:inout Market,_ seller:Int,_ id:String,_ delta:Int)->Bool {
        guard seller != m.current else{return false}
        let user=m.current
        let i=m.basket.firstIndex{$0.buyer==user && $0.listing==id && $0.seller==seller}
        let count=(i.map{m.basket[$0].count} ?? 0)+delta
        if count<=0,let i {m.basket.remove(at:i);return true}
        guard let product = item(m, seller, id), !product.service, count <= OrderConfig.maxQuantity,
            MatchingService.available(m, seller: seller, item: product, quantity: count)
        else { return false }
        if let i {m.basket[i].count=count}
        else {m.basket.append(CartItem(buyer:user,seller:seller,listing:id,count:count))}
        return true
    }
    static func branch(_ m:Market,_ entry:CartItem)->String? {
        m.members[entry.seller].profile.listings.first{$0.id==entry.listing}?.walletShop
    }
    static func checkout(_ m:Market,seller:Int,service:String?=nil,branchID:String?=nil)->Trade? {
        guard seller != m.current,m.members.indices.contains(seller) else{return nil}
        let selection=service.map{[CartItem(buyer:m.current,seller:seller,listing:$0,count:1)]} ?? cart(m).filter{$0.seller==seller && branch(m,$0)==branchID}
        var products=[BillLine]()
        for entry in selection {
            guard let p = item(m, seller, entry.listing), p.service == (service != nil),
                MatchingService.available(m, seller: seller, item: p, quantity: entry.count)
            else { return nil }
            products.append(BillLine(p,quantity:entry.count))
        }
        guard !products.isEmpty else{return nil}
        var o=Trade(buyer:m.current,seller:seller,service:service != nil,products:products,listingIDs:selection.map{$0.listing})
        if let service,let listing=item(m,seller,service),listing.timed {
            guard let rate=listing.cheapest() else{return nil}
            o.duration=rate;o.periods=rate.minimum
            o.reprice()
        }
        if let service {o.walletShop=item(m,seller,service)?.walletShop}
        else {o.walletShop=branchID}
        o.category=AIService.category(o.title)
        configureDelivery(m,&o)
        return o
    }
    private static func configureDelivery(_ m:Market,_ o:inout Trade){
        let seller=o.seller
        let info=ShopService.get(m,seller,o.shopKey)
        o.delivery=o.service ? .visit:(info.delivery.contains(.pickup) ? .pickup:info.delivery.first ?? .pickup)
        if o.delivery == .seller {o.fee=info.fee}
        if o.delivery == .rider {o.rider=riders(m,seller).first;o.fee=o.rider.flatMap{m.members[$0].profile.rideFee} ?? 0}
        o.pickup=info.billing.address
    }
    static func acceptOffer(_ m:inout Market,request:Int,quote:Int,lines:[BillLine],listing:Listing?)->Bool {
        let r=m.desk.orders[request],q=r.quotes[quote]
        guard let key=r.key,let seller=q.seller,seller != m.current,!m.trades.contains(where:{$0.ask==key}) else{return false}
        if q.listingID != nil {
            guard let listing, MatchingService.available(m, seller: seller, item: listing, quantity: r.amount),
                r.targetShop == nil || r.targetShop == (listing.walletShop ?? WalletService.primary)
            else { return false }
        }
        let service=listing?.service ?? !["Building materials","Groceries","Food","Goods","Agriculture","Phone bundles"].contains(r.category ?? "")
        var o=Trade(buyer:m.current,seller:seller,service:service,products:lines,listingIDs:[listing?.id ?? ""],ask:key,category:r.category)
        o.walletShop=listing?.walletShop ?? (r.targetShop==WalletService.primary ? nil:r.targetShop)
        guard ShopService.open(m,seller,o.shopKey) else{return false}
        configureDelivery(m,&o);o.address=r.area
        if let listing,listing.timed {
            let choice=listing.suggestedRate(r.label,count:r.amount)
            guard let rate=q.duration ?? choice?.0,listing.activeRates.contains(rate) else{return false}
            o.duration=rate;o.periods=q.periods ?? choice?.1 ?? rate.minimum
            // A negotiated price remains the accepted inclusive total.
            let base=q.total-TaxConfig.includedTax(q.total,rate.tax)
            let each=(base+o.units-1)/o.units
            var line=BillLine(name:listing.name,quantity:o.units,unit:rate.package,price:each,discount:each*o.units-base,rate:rate.tax)
            line.fixedTax=q.total-base
            o.products=[line]
        }
        o.thread=q.thread ?? o.thread
        o.stage=service ? .booked:.placed
        m.desk.orders[request].quotes[quote].thread=o.thread
        m.desk.orders[request].quotes[quote].tax=o.tax
        m.desk.orders[request].chosen=quote
        m.trades.insert(o,at:0)
        return true
    }
    static func event(_ m:inout Market,_ o:inout Trade,_ stage:OrderStage,_ time:Double,_ text:String?=nil) {
        let e=OrderEvent(stage:stage,time:time,title:text ?? stage.rawValue)
        o.stage=stage;o.events.append(e)
        NotificationService.publish(&m,o,e)
    }
    static func link(_ m:inout Market,_ o:Trade){
        if o.ask != nil {return}
        let q=Quote(shop:m.members[o.seller].profile.name,total:o.total,minutes:0,thread:o.thread,listingID:o.listingIDs.first,seller:o.seller,availability:o.number,tax:o.tax)
        var r=Request(part:o.number+" · "+o.title,amount:1,area:o.delivery == .pickup ? o.pickup:o.address,due:3,quotes:[q],chosen:0,key:o.id,category:o.category,date:day(o.placed ?? now))
        r.orderOnly=true
        m.members[o.buyer].desk.orders.append(r)
    }
    // A listed line keeps the key of its sale-time name. A negotiated line uses the buyer's Ask.
    // An empty key marks a line that names more than one item.
    static func itemKeys(_ m: Market, _ o: Trade) -> [String] {
        let request = m.members.indices.contains(o.buyer) ? m.members[o.buyer].desk.orders : []
        let asked = o.ask.flatMap { key in request.first { $0.key == key }?.itemKey }.map(AIService.clean) ?? ""
        return o.products.indices.map { i in
            let listed = o.listingIDs.indices.contains(i) && !o.listingIDs[i].isEmpty
            if !listed && !asked.isEmpty { return asked }
            return MatchingService.itemKey(o.products[i].name) ?? ""
        }
    }
    // Lines that move physical stock: a goods line with a concrete listing and a positive quantity.
    // A negotiated good without a listing has no stock to take.
    static func stockLines(_ o: Trade) -> [(listing: String, quantity: Int)] {
        guard !o.service else { return [] }
        var lines = [(listing: String, quantity: Int)]()
        for (i, id) in o.listingIDs.enumerated() where !id.isEmpty && o.products.indices.contains(i) {
            if let k = lines.firstIndex(where: { $0.listing == id }) {
                lines[k].quantity += o.products[i].quantity
            } else {
                lines.append((id, o.products[i].quantity))
            }
        }
        return lines
    }
    // Every line is checked before any stock changes.
    static func canTake(_ m: Market, _ o: Trade) -> Bool {
        guard !o.service, !o.stockTaken else { return true }
        for line in stockLines(o) {
            guard line.quantity > 0,
                let p = m.members[o.seller].profile.listings.first(where: { $0.id == line.listing }),
                !p.service, p.remaining >= line.quantity
            else { return false }
        }
        return true
    }
    // The only place physical stock changes for an order: taken at payment, restored on reversal.
    static func adjustStock(_ m: inout Market, _ o: inout Trade, take: Bool, now: Double = now) {
        guard !o.service,o.stockTaken != take else{return}
        for line in stockLines(o) {
            guard let j = m.members[o.seller].profile.listings.firstIndex(where: { $0.id == line.listing }) else {
                continue
            }
            let before = m.members[o.seller].profile.listings[j].remaining
            m.members[o.seller].profile.listings[j].stock = before + (take ? -1 : 1) * line.quantity
            m.members[o.seller].profile.listings[j].stockChecked = now
            if take && before > 0 && before - line.quantity <= 0 {
                NotificationService.stock(
                    &m, seller: o.seller, listing: m.members[o.seller].profile.listings[j], kind: .restock, time: now,
                    reference: o.id)
            }
        }
        o.stockTaken=take
    }
    // Asks a seller to confirm stocked goods untouched for the stale interval, once per interval.
    // Listings without a date get one first, so older stores do not receive a burst of reminders.
    static func checkStock(_ m: inout Market, now: Double = now) {
        for s in m.members.indices {
            let owner = m.members[s]
            let reachable = !owner.identity.isEmpty && owner.erased != true
            for j in owner.profile.listings.indices where !owner.profile.listings[j].service {
                let item = owner.profile.listings[j]
                guard let checked = item.stockChecked else {
                    m.members[s].profile.listings[j].stockChecked = now
                    continue
                }
                guard reachable, item.enabled, item.remaining > 0, now - checked >= OrderConfig.staleStock,
                    item.stockReminded.map({ now - $0 >= OrderConfig.staleStock }) ?? true
                else { continue }
                m.members[s].profile.listings[j].stockReminded = now
                NotificationService.stock(
                    &m, seller: s, listing: m.members[s].profile.listings[j], kind: .stockCheck, time: now,
                    reference: String(Int(now)))
            }
        }
    }
    // The owner confirms the current count without editing it.
    @discardableResult static func confirmStock(_ m: inout Market, listing: String, now: Double = now) -> Bool {
        guard let j = m.shop.listings.firstIndex(where: { $0.id == listing }), !m.shop.listings[j].service else {
            return false
        }
        m.shop.listings[j].stockChecked = now
        return true
    }
    static func available(_ m:Market,_ o:Trade)->Bool {
        for (i,id) in o.listingIDs.enumerated() where !id.isEmpty {
            guard let p=m.members[o.seller].profile.listings.first(where:{$0.id==id}),p.service==o.service else{return false}
            if o.placed==nil && (!p.available || !p.enabled){return false}
            if o.duration==nil && o.placed==nil && o.ask==nil && BillLine(p,quantity:o.products[i].quantity) != o.products[i] {return false}
            if !o.service && m.unreserved(p, seller: o.seller, excluding: o.id) < o.products[i].quantity {
                return false
            }
        }
        return true
    }
    static func submit(_ m:inout Market,_ draft:Trade,approved:Bool,now:Double=now)->String? {
        var o=draft
        guard o.buyer==m.current,o.seller != m.current,o.placed==nil,!o.products.isEmpty,
              !m.trades.contains(where:{$0.id==o.id && ($0.placed != nil || $0.closed)}) else{return "This checkout is closed."}
        o.payment.commissionRate=nil
        if let ask=o.ask {
            guard let saved=m.trades.first(where:{$0.id==o.id && $0.ask==ask}),saved.products==o.products,saved.seller==o.seller,saved.listingIDs==o.listingIDs,saved.service==o.service,saved.duration==o.duration,saved.periods==o.periods else{return "Offer changed."}
            o.category=saved.category;o.walletShop=saved.walletShop
        } else {
            guard var clean=checkout(m,seller:o.seller,service:o.service ? o.listingIDs.first:nil,branchID:o.walletShop),clean.listingIDs==o.listingIDs else{return "Your cart changed. Review checkout again."}
            o.category=clean.category;o.walletShop=clean.walletShop
            if let rate=o.duration {
                guard let id=o.listingIDs.first,let listing=item(m,o.seller,id),listing.activeRates.contains(rate),
                      let start=o.slot,let line=rate.line(listing.name,start:start,count:o.units) else{return "Pricing changed. Choose an active duration."}
                clean.products=[line]
            }else if clean.duration != nil {return "Choose a duration."}
            guard clean.products==o.products else{return "Price changed. Review checkout again."}
        }
        let shopInfo=ShopService.get(m,o.seller,o.shopKey)
        guard ShopService.open(m, o.seller, o.shopKey), !ChatService.blocked(m, o.seller) else {
            return "This shop is not accepting orders."
        }
        if o.itemsTotal < (Int(shopInfo["minimum"]) ?? 0){return "This order is below the shop minimum."}
        if !o.service && !shopInfo.delivery.contains(o.delivery){return "Choose a delivery method offered by this shop."}
        guard available(m,o) else{return "Stock or price changed. Check the listing."}
        if o.service {
            if let rate=o.duration,let id=o.listingIDs.first,item(m,o.seller,id)?.activeRates.contains(rate) != true {return "This duration is no longer available."}
            guard o.delivery == .visit,let slot=o.slot,slot>=day(now)*24,slot<OrderConfig.lastDay*24,
                  BookingCalendar.slots(m,o,offset:slot/24-day(now),now:now).contains(slot) else{return "Select a time available for the whole booking."}
        } else if o.delivery == .visit {return "Choose a delivery method."}
        o.pickup=shopInfo.billing.address.isEmpty ? BillingParty(m.members[o.seller]).address:shopInfo.billing.address
        if o.delivery == .pickup {o.address=o.pickup}
        guard !o.address.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty else{return "Provide a delivery or service address."}
        if o.delivery == .rider {
            guard let rider=o.rider,riders(m,o.seller).contains(rider),o.fee==m.members[rider].profile.rideFee else{return "Choose an available rider."}
        }else{
            o.rider=nil
            guard o.fee==(o.delivery == .seller ? shopInfo.fee:0) else{return "Delivery price changed."}
        }
        o.payment.commissionRate=WalletService.rate(o)
        if let reason=PaymentService.authorize(&o,approved:approved){return reason}
        var work=m
        o.number="HF-"+String(o.id.prefix(8));o.placed=now
        event(&work,&o,o.service ? .booked:.placed,now)
        if o.payment.method != .cash {
            guard paid(&work,&o,now) else{return "Could not confirm payment. No charge was made."}
        }
        link(&work,o)
        if o.ask==nil && !o.service {work.basket.removeAll{$0.buyer==o.buyer && $0.seller==o.seller && o.listingIDs.contains($0.listing)}}
        work.trades.removeAll{$0.id==o.id}
        work.trades.insert(o,at:0)
        m=work
        return nil
    }
    private static func paid(_ m:inout Market,_ o:inout Trade,_ t:Double)->Bool {
        guard canTake(m, o), let id = InvoiceService.paidOrder(&m, o, day: day(t)) else { return false }
        o.bill=id
        adjustStock(&m, &o, take: true, now: t)
        let before=o.stage
        event(&m,&o,.paid,t,o.payment.method == .cash ? "Paid · Cash received":"Paid")
        if o.payment.method == .cash {o.stage=before}
        return true
    }
    private static func closeChat(_ m:inout Market,_ o:Trade,_ completed:Bool) {
        if let j=m.members[o.buyer].desk.orders.firstIndex(where:{$0.key==o.reference}) {
            m.members[o.buyer].desk.orders[j].collected=completed
        }
    }
    private static func complete(_ m:inout Market,_ o:inout Trade,_ t:Double,automatic:Bool) {
        o.completed=t
        o.itemKeys = itemKeys(m, o)
        PaymentService.release(&o)
        WalletService.record(&m,o,t)
        event(&m,&o,.completed,t,automatic ? "Completed · Auto-release":"Completed")
        closeChat(&m,o,true)
        let record=Record(id:o.id,buyer:o.buyer,seller:o.seller,provider:m.members[o.seller].profile.name,area:m.members[o.seller].profile.area,item:o.title+(o.periodLabel.map{" · "+$0} ?? ""),date:day(t),amount:o.total-o.tax,tax:o.tax,issued:true,sample:o.sample,category:o.category,askID:o.ask,billingLines:o.lines,listingID:o.listingIDs.first)
        m.records.insert(record,at:0)
    }
    private static func reverse(_ m:inout Market,_ o:inout Trade,_ t:Double,_ title:String)->Bool {
        if o.stage != .requested {event(&m,&o,.cancelled,t,title)}
        WalletService.reverse(&m,o,t)
        PaymentService.reverse(&o)
        if let bill=o.bill {
            event(&m,&o,.refunded,t,o.payment.method == .cash ? "Cash refunded in person":"Refunded")
            let user=m.current
            m.current=o.seller
            if let i=m.trades.firstIndex(where:{$0.id==o.id}){m.trades[i]=o}
            o.credit=InvoiceService.credit(&m,bill,today:day(t))
            m.current=user
            guard o.credit != nil else{return false}
        }
        adjustStock(&m, &o, take: false, now: t)
        closeChat(&m,o,false)
        if let j=m.records.firstIndex(where:{$0.id==o.id}) {m.records[j].cancelled=true}
        return true
    }
    static func reconcile(_ m:inout Market,now:Double=now) {
        for i in m.trades.indices {
            var o=m.trades[i]
            if o.waiting,let t=o.placed,t+OrderConfig.acceptance<=now {
                var copy=m
                if reverse(&copy,&o,t+OrderConfig.acceptance,"Cancelled · Acceptance timeout") {copy.trades[i]=o;m=copy}
            }else if o.handedOver,let t=o.delivered,t+OrderConfig.release<=now {
                complete(&m,&o,t+OrderConfig.release,automatic:true)
                m.trades[i]=o
            }
        }
        checkStock(&m, now: now)
    }
    @discardableResult static func act(_ m:inout Market,_ id:String,_ action:String,reason:String="",photos:[Attachment]=[],now:Double=now)->Bool {
        reconcile(&m,now:now)
        guard let i=m.trades.firstIndex(where:{$0.id==id}),m.trades[i].party(m.current) else{return false}
        var o=m.trades[i],work=m
        let seller=m.current==o.seller,buyer=m.current==o.buyer
        let text=reason.trimmingCharacters(in:.whitespacesAndNewlines)
        guard !o.closed,now >= (o.events.last?.time ?? 0) else{return false}
        switch action {
        case "cancel" where buyer && o.accepted==nil:
            guard reverse(&work,&o,now,"Cancelled by buyer") else{return false}
        case "decline" where seller && o.waiting:
            guard reverse(&work,&o,now,"Declined by seller") else{return false}
        case "accept" where seller && o.waiting && WalletService.canAccept(m,o):
            o.accepted=now
            event(&work,&o,o.service ? .confirmed:.accepted,now)
        case "cash" where seller && !o.problem && o.accepted != nil && o.payment.method == .cash && o.payment.state == .pending:
            guard available(work,o) else{return false}
            PaymentService.receive(&o)
            guard paid(&work,&o,now) else{return false}
            WalletService.record(&work,o,now)
        case "job" where o.rider==m.current && o.accepted != nil && !o.riderAccepted && [.accepted,.preparing].contains(o.stage):
            o.riderAccepted=true
            event(&work,&o,o.stage,now,"Rider accepted")
        case "pickup" where o.rider==m.current && o.riderAccepted && o.stage == .preparing:
            event(&work,&o,.transit,now,"Picked up · On the way")
        case "advance" where o.canAdvance(m.current):
            let next=o.next
            if next == .delivered || next == .done {
                guard o.bill != nil else{return false}
                o.delivered=now
            }
            event(&work,&o,next,now)
        case "confirm" where buyer && o.handedOver:
            complete(&work,&o,now,automatic:false)
        case "return" where buyer && o.canReturn(now) && !text.isEmpty:
            if o.payment.method != .cash {WalletService.reverse(&work,o,now)}
            PaymentService.reserveClaim(&o)
            o.reason=text;o.photos=Array(photos.prefix(5))
            event(&work,&o,.requested,now)
        case "approve" where seller && o.stage == .requested && o.decision.isEmpty:
            guard reverse(&work,&o,now,"Return approved") else{return false}
        case "refuse" where seller && o.stage == .requested && o.decision.isEmpty && !text.isEmpty:
            o.decision=text
            event(&work,&o,.requested,now,"Return declined · Dispute available")
        case "dispute" where buyer && ((o.stage == .requested && !o.decision.isEmpty) || (o.accepted != nil && !o.problem && (o.completed==nil || o.canReturn(now)))):
            guard !text.isEmpty || !o.reason.isEmpty else{return false}
            if o.reason.isEmpty {o.reason=text;o.photos=Array(photos.prefix(5))}
            WalletService.reverse(&work,o,now,disputed:true)
            PaymentService.freeze(&o)
            event(&work,&o,.disputed,now)
        default:return false
        }
        work.trades[i]=o;m=work
        return true
    }
}
