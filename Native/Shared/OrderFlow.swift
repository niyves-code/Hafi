import Foundation
import HafiKernel

// Both native renderers use this navigation state and the same allowed actions.
struct OrderFlow:Codable {
    var page="queue",role="buyer",tab=0,key="",issue="",failure=""
    var walletView=WalletFlow()
    var checkout:Trade?
    var fields=[String:String](),photos=[Attachment]()
    var approved=true,slotOffset=0
    init(_ route:String="buyer"){
        if route=="cart" || route=="fees" || route=="wallet" {page=route}
        else {role=route}
    }
    var back:Bool { !["queue","cart","fees","processing","wallet"].contains(page) }
    func order(_ m:Market)->Trade? {m.trades.first{$0.id==key && $0.party(m.current)}}
    func queue(_ m:Market)->[Trade] {
        m.trades.filter{o in
            if role=="rider" {return o.rider==m.current && o.accepted != nil && !o.closed && (tab==1 ? o.delivered != nil:o.delivered==nil)}
            if role=="seller" {return o.seller==m.current && o.placed != nil && o.sellerTab==tab}
            return o.buyer==m.current && o.buyerTab==tab
        }
    }
    mutating func begin(_ m:Market,_ o:Trade){
        key=o.id;fields=["destination":o.address];checkout=o;page="checkout"
        slotOffset=0
        if o.service {reschedule(m)}
    }
    mutating func reschedule(_ m:Market){
        guard var o=checkout else{return}
        let slots=BookingCalendar.slots(m,o,offset:slotOffset)
        if !slots.contains(o.slot ?? -1){o.slot=slots.first}
        o.reprice()
        checkout=o
    }
    mutating func show(_ m:Market,_ o:Trade){
        key=o.id
        role=o.buyer==m.current ? "buyer":o.seller==m.current ? "seller":"rider"
        if o.placed==nil && !o.closed && m.current==o.buyer {begin(m,o)}
        else {page="detail"}
    }
    mutating func product(_ m:inout Market,_ seller:Int,_ item:Listing){
        if item.service,let service=OrderService.checkout(m,seller:seller,service:item.id){begin(m,service)}
        else{
            page="cart"
            if !OrderService.change(&m,seller,item.id,1){failure="No more stock available."}
        }
    }
    mutating func update(_ m:inout Market,_ action:String,_ i:Int=0){
        let a=String(action.dropFirst(2))
        failure=""
        if page.hasPrefix("wallet"){walletUpdate(&m,a,i);return}
        if a=="back",page=="detail",let origin=walletView.origin {
            page=origin;walletView.origin=nil;key="";return
        }
        let cart=OrderService.cart(m)
        switch a {
        case "back":
            switch page {
            case "checkout":page=checkout?.ask==nil && checkout?.service==false ? "cart":"queue"
            case "pay","failed":page="checkout"
            case "issue","success":page="detail"
            default:page="queue"
            }
        case "tab":tab=i
        case "open":
            let list=queue(m)
            if list.indices.contains(i){show(m,list[i])}
        case "less","more","remove":
            guard cart.indices.contains(i) else{return}
            let entry=cart[i]
            if !OrderService.change(&m,entry.seller,entry.listing,a=="more" ? 1:a=="remove" ? -entry.count:-1){failure="Quantity exceeds available stock."}
        case "checkout":
            if let o=OrderService.checkout(m,seller:i){begin(m,o)}
            else{failure="Review the items in this shop and try again."}
        case "branchCheckout":
            guard cart.indices.contains(i),let branch=OrderService.branch(m,cart[i]),
                  let o=OrderService.checkout(m,seller:cart[i].seller,branchID:branch)
            else{failure="Review the items in this shop and try again.";return}
            begin(m,o)
        case "option","units","later","earlier":
            guard var o=checkout,o.service else{return}
            if a=="later" || a=="earlier" {
                slotOffset=max(0,slotOffset+(a=="later" ? 1:-1)*OrderConfig.bookingDays)
            }else{
                guard o.ask==nil,let id=o.listingIDs.first,let item=OrderService.item(m,o.seller,id) else{return}
                if a=="option" {
                    guard item.activeRates.indices.contains(i) else{return}
                    let r=item.activeRates[i]
                    o.duration=r;o.periods=r.minimum
                }else if let r=o.duration {
                    let n=max(r.minimum,o.units+i)
                    guard r.line(o.title,start:Days.today*24,count:n) != nil else{failure="Check the minimum booking and quantity.";return}
                    o.periods=n
                }
                checkout=o
            }
            reschedule(m)
        case "delivery","rider","tender","slot":
            guard var o=checkout else{return}
            let couriers=OrderService.riders(m,o.seller)
            if a=="delivery" {
                let methods=ShopService.get(m,o.seller,o.shopKey).delivery.filter{$0 != .rider || !couriers.isEmpty}
                guard methods.indices.contains(i) else{return}
                o.delivery=methods[i];o.rider=nil
                o.fee=o.delivery == .seller ? ShopService.get(m,o.seller,o.shopKey).fee:0
                if o.delivery == .rider {o.rider=couriers.first}
                if !PaymentService.options(o.delivery).contains(o.payment.method){o.payment.method = .lumi}
            }
            if a=="rider",couriers.indices.contains(i){o.rider=couriers[i]}
            if let rider=o.rider{o.fee=m.members[rider].profile.rideFee ?? 0}
            if a=="slot" {
                let options=BookingCalendar.slots(m,o,offset:slotOffset)
                o.slot=options.indices.contains(i) ? options[i]:nil;o.reprice()
            }
            if a=="tender" {o.payment.method=PaymentService.options(o.delivery)[i]}
            checkout=o
        case "pay":
            guard var o=checkout else{return}
            o.address=fields["destination"]?.trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
            if o.delivery != .pickup && o.address.isEmpty {failure="Enter an address to continue.";return}
            if o.service && o.slot==nil {failure="Select an available appointment.";return}
            if o.delivery == .rider && o.rider==nil {failure="Select a rider.";return}
            checkout=o;approved=true;page="pay"
        case "token":approved=i==0
        case "retry":page="pay";approved=true
        case "change":page="checkout"
        case "approvePayment","failPayment":
            guard page=="pay" else{return}
            approved=approved && a != "failPayment"
            page="processing"
        case "result":
            guard page=="processing",let o=checkout else{return}
            if let problem=OrderService.submit(&m,o,approved:approved){page="failed";failure=problem}
            else {page="success";key=o.id;checkout=nil;fields=[:];role="buyer";tab=0}
        case "details":page="detail"
        case "return","refuse","report":
            issue=a=="report" ? "dispute":a
            fields["reason"]="";photos=[];page="issue"
        case "removePhoto":
            if photos.indices.contains(i){photos.remove(at:i)}
        case "saveFees":
            let delivery=Int(fields["deliveryFee"] ?? String(m.shop.deliveryFee ?? 0)) ?? -1
            let ride=Int(fields["rideFee"] ?? String(m.shop.rideFee ?? 0)) ?? -1
            guard (0...999999999).contains(delivery),(0...999999999).contains(ride) else{failure="Use nonnegative whole FBu amounts.";return}
            m.shop.deliveryFee=delivery;m.shop.rideFee=ride
            m.shop.vehicle=(fields["vehicle"] ?? m.shop.vehicle ?? "").trimmingCharacters(in:.whitespacesAndNewlines)
            role="seller";page="queue"
        default:
            let command=a=="send" ? issue:a
            if OrderService.act(&m,key,command,reason:fields["reason"] ?? "",photos:photos){
                page="detail";photos=[];fields=[:]
            }else {failure=page=="issue" ? "Provide a reason and check the return window.":"This action is no longer available. Check payment and order status."}
        }
    }

    func blocks(_ m:Market)->[Block] {
        if page.hasPrefix("wallet"){return walletBlocks(m)}
        var b=[Block]()
        func money(_ n:Int)->String {m.desk.money(n).replacingOccurrences(of:" BIF",with:" FBu")}
        func hero(_ title:String,_ detail:String){b.append(Block("hero",title,detail))}
        func card(_ title:String,_ detail:String){b.append(Block("card",title,detail))}
        func note(_ s:String){b.append(Block("note",s))}
        func button(_ title:String,_ action:String,_ i:Int=0,_ primary:Bool=false){
            b.append(Block(primary ? "button":"link",title,"","o."+action,[],i))
        }
        func field(_ title:String,_ key:String,_ initial:String=""){b.append(Block("field",title,fields[key] ?? initial,key))}
        func picker(_ title:String,_ action:String,_ choices:[String],_ selection:Int,_ tabs:Bool=false) {
            guard !choices.isEmpty else{return}
            let selected=choices.indices.contains(selection) ? selection:0
            b.append(Block(tabs ? "choice":"period",title,choices[selected],"o."+action,choices,selected))
        }
        func summary(_ o:Trade){
            for item in o.products {
                let unit=item.quantity>1 && RateUnit(rawValue:item.unit) != nil ? item.unit+"s":item.unit
                card(item.name,"\(item.quantity) "+unit+" × "+money(item.price)+" · "+money(item.total)+(item.discount>0 ? "\nDiscount · "+money(item.discount):""))
            }
            card("Total · "+money(o.total),"Before tax · "+money(o.itemsTotal-o.tax)+"\nVAT · "+money(o.tax)+"\nDelivery · "+money(o.fee))
        }
        func invoice(_ o:Trade){
            if o.bill != nil {button("View invoice","bill")}
            if o.credit != nil {button("View credit note","credit")}
        }
        switch page {
        case "fees":
            hero("Delivery settings","Rates per order · FBu")
            field("Seller delivery fee","deliveryFee",String(m.shop.deliveryFee ?? 0))
            note("For transport providers, add an available transport service and enter your vehicle to receive jobs.")
            field("Vehicle type","vehicle",m.shop.vehicle ?? "")
            field("Rider delivery fee","rideFee",String(m.shop.rideFee ?? 0))
            button("Save settings","saveFees",0,true)
        case "cart":
            let cart=OrderService.cart(m)
            hero("Cart","Check out separately with each seller.")
            if cart.isEmpty {note("Your cart is empty. Add goods from the Buyer tab.")}
            for seller in Set(cart.map{$0.seller}).sorted(){
                let p=m.members[seller].profile
                let groups=Dictionary(grouping:cart.indices.filter{cart[$0].seller==seller}){
                    OrderService.branch(m,cart[$0]) ?? WalletService.primary
                }
                for id in groups.keys.sorted(){
                    guard let rows=groups[id],let first=rows.first else{continue}
                    let branch=m.members[seller].branches?.first{$0.id==id}
                    card(branch?.name ?? p.name,p.area)
                    var total=0
                    for i in rows {
                        let entry=cart[i]
                        if let item=OrderService.item(m,seller,entry.listing) {
                            let line=BillLine(item,quantity:entry.count)
                            total+=line.total
                            b.append(Block("quantity",item.name,String(entry.count),"o.adjust",[],i))
                            note(money(line.total) + " · \(m.unreserved(item,seller:seller)) available")
                        }else {note("Listing unavailable")}
                        button("Remove","remove",i)
                    }
                    button("Checkout · "+money(total),branch==nil ? "checkout":"branchCheckout",branch==nil ? seller:first,true)
                }
            }
        case "checkout":
            guard let o=checkout else{return []}
            let p=m.members[o.seller].profile
            let name=m.members[o.seller].branches?.first{$0.id==o.walletShop}?.name ?? p.name
            hero(o.service ? "Book a slot":"Checkout",name+" · "+p.area)
            if o.service {
                if let r=o.duration {
                    if o.ask==nil,let id=o.listingIDs.first,let item=OrderService.item(m,o.seller,id) {
                        let rates=item.activeRates
                        picker("Pricing","option",rates.map{$0.display()},rates.firstIndex(of:r) ?? 0)
                        b.append(Block("quantity",(r.length>1 ? r.package+" ×":r.unit.rawValue.capitalized+"s"),String(o.units),"o.units"))
                    }
                    note(r.detail)
                }
                let slots=BookingCalendar.slots(m,o,offset:slotOffset)
                if slots.isEmpty {note("No start times available for the full period in these dates.")}
                else {picker("Appointment","slot",slots.map(OrderService.slotText),slots.firstIndex(of:o.slot ?? -1) ?? 0)}
                if let end=o.endSlot,let label=o.periodLabel {card("Ends · "+OrderService.slotText(end),label+" · Bujumbura time")}
                else {note("Available appointments · Bujumbura time")}
                if slotOffset>0 {button("Earlier dates","earlier")}
                button("Later dates","later")
            }else{
                let couriers=OrderService.riders(m,o.seller)
                let rates=couriers.compactMap{m.members[$0].profile.rideFee}
                let shop=ShopService.get(m,o.seller,o.shopKey)
                let methods=shop.delivery.filter{$0 != .rider || !rates.isEmpty}
                let choices=methods.map{$0 == .pickup ? "Buyer picks up · Free":$0 == .seller ? "Seller delivers · "+money(shop.fee):"Hafi rider · From "+money(rates.min() ?? 0)}
                if !choices.isEmpty {picker("Delivery","delivery",choices,methods.firstIndex(of:o.delivery) ?? 0)}
                if o.delivery == .rider {
                    picker("Transport provider","rider",couriers.map{let r=m.members[$0].profile;return r.name+" · "+(r.vehicle ?? "")+" · "+money(r.rideFee ?? 0)},couriers.firstIndex(of:o.rider ?? -1) ?? 0)
                }
            }
            if o.delivery == .pickup {card("Pickup point",o.pickup)}
            else {field(o.service ? "Service address":"Delivery address","destination",o.address)}
            let options=PaymentService.options(o.delivery)
            picker("Payment method","tender",options.map{$0.rawValue},options.firstIndex(of:o.payment.method) ?? 0)
            summary(o)
            if !o.service || o.slot != nil {button("Continue to payment","pay",0,true)}
            if o.ask != nil {button("Cancel order","cancel")}
        case "pay":
            guard let o=checkout else{return []}
            hero("Payment",money(o.total)+" · "+o.payment.method.rawValue)
            note("Simulation only. No money will move.")
            switch o.payment.method {
            case .cash:
                card("Pay in person","The seller will confirm receipt. Hafi never holds this cash.")
                button("Place cash order","approvePayment",0,true)
            case .card:
                picker("Mock gateway card","token",["Test card · Approves","Test card · Declines"],approved ? 0:1)
                note("Only test tokens are available. Never enter real card details.")
                button("Pay "+money(o.total),"approvePayment",0,true)
            default:
                card(o.payment.method.rawValue+" prompt","Approve the simulated wallet request for "+money(o.total)+".")
                button("Approve payment","approvePayment",0,true)
                button("Decline prompt","failPayment")
            }
            if o.payment.method != .cash {note("Funds are held until confirmation or automatic release.")}
            button("Change method","change")
        case "processing":
            hero("Payment in progress","Checking your order…")
        case "failed":
            hero("Payment failed","No charge was made.")
            button("Try again","retry",0,true);button("Change method","change")
        case "success":
            if let o=order(m) {
                hero(o.payment.method == .cash ? "Order placed":"Payment successful",o.number+" · "+money(o.total))
                card(o.payment.label,o.title)
                button("View order details","details",0,true)
            }
        case "queue":
            let labels=role=="buyer" ? ["Active","Completed","Cancelled"]:role=="seller" ? ["New","In progress","Completed","Returns"]:["Active","Delivered"]
            let list=queue(m)
            hero(role=="buyer" ? "My Orders":role=="seller" ? "Order management":"Delivery jobs","\(list.count) · "+labels[tab])
            picker("","tab",labels,tab,true)
            if list.isEmpty {note("No orders in this section. Check another tab or return to Shop.")}
            for (i,o) in list.enumerated(){
                let person=role=="seller" ? m.members[o.buyer].fullName:m.members[o.seller].profile.name
                let state=o.placed==nil && !o.closed ? "Continue checkout":o.stage.rawValue
                let detail=person+" · "+money(o.total)+"\n"+state+" · "+o.payment.label+" · "+o.number
                b.append(Block("row",o.title,detail,"o.open",[],i))
            }
        case "issue":
            hero(issue=="return" ? "Request return / refund":issue=="refuse" ? "Decline return":"Report a problem",order(m)?.number ?? "")
            field("Reason","reason")
            if issue != "refuse" {
                if !photos.isEmpty {b.append(Block("photos","","","o.removePhoto",photos.map{$0.file}))}
                b.append(Block("tools","","","evidence"))
            }
            button("Submit","send",0,true)
        default:
            guard let o=order(m) else{return [Block("error","Order unavailable")]}
            let buyer=o.buyer==m.current,seller=o.seller==m.current
            let vendor=BillingParty(m.members[o.seller])
            hero(o.number,o.stage.rawValue+" · "+money(o.total))
            card(o.payment.label,o.payment.method.rawValue+" · "+o.delivery.rawValue)
            if o.waiting,let t=o.placed {note("Accept by "+OrderService.stamp(t+OrderConfig.acceptance))}
            if o.handedOver,let t=o.delivered {note("Automatic completion · "+OrderService.stamp(t+OrderConfig.release))}
            if o.stage == .disputed {card("Under review by Hafi support",o.payment.label)}
            if let slot=o.slot {
                card("Appointment",OrderService.slotText(slot))
                if let label=o.periodLabel,let end=o.endSlot {card("Ends · "+OrderService.slotText(end),label+(o.duration?.note.isEmpty==false ? " · "+(o.duration?.note ?? ""):""))}
            }
            if buyer && o.accepted==nil && !o.closed {button("Cancel order","cancel")}
            if seller && o.waiting {
                if WalletService.canAccept(m,o){button(o.service ? "Confirm booking":"Accept order","accept",0,true)}
                else {note("Cash orders paused. Settle your commission in Seller Wallet before accepting. Digital orders are still available.")}
                button("Decline order","decline")
            }
            if seller && o.accepted != nil && o.payment.method == .cash && o.payment.state == .pending && !o.problem {button("Cash received","cash",0,true)}
            if o.canAdvance(m.current) && (o.next != .delivered || o.bill != nil) {button("Mark "+o.next.rawValue,"advance",0,true)}
            if o.rider==m.current && !o.closed && !o.problem {
                if !o.riderAccepted {button("Accept job","job",0,true)}
                else if o.stage == .preparing {button("Picked up","pickup",0,true)}
            }
            if buyer && o.handedOver {button(o.service ? "Confirm job done":"Confirm received","confirm",0,true)}
            if buyer && o.stage == .completed,let r=m.purchases.first(where:{$0.id==o.id}),m.eligible(r) {button(r.review==nil ? "Rate":"Edit rating","rate",0,true)}
            if buyer, let r = m.purchases.first(where: { $0.id == o.id }), let status = m.ratingStatus(r) {
                note(status)
            }
            if buyer || seller {
                button("Chat","chat");invoice(o)
                if !o.reason.isEmpty {card("Buyer’s reason",o.reason)}
                if !o.photos.isEmpty {b.append(Block("photos","","","",o.photos.map{$0.file}))}
                if !o.decision.isEmpty {card("Seller’s decision",o.decision)}
            }
            if buyer && o.canReturn(OrderService.now) {button("Request return / refund","return")}
            if buyer && o.accepted != nil && !o.closed && !o.problem && (o.completed==nil || o.canReturn(OrderService.now)){button("Report a problem","report")}
            if o.stage == .requested {
                if seller && o.decision.isEmpty {button(o.payment.method == .cash ? "Confirm cash returned":"Approve refund","approve");button("Decline with reason","refuse")}
                if buyer && !o.decision.isEmpty {button("Open dispute","dispute")}
            }
            card("Seller · "+vendor.shop,vendor.phone)
            if seller || m.current==o.rider {let contact=BillingParty(m.members[o.buyer]);card(contact.name,contact.phone)}
            if let rider=o.rider {
                let p=BillingParty(m.members[rider])
                card("Rider · "+p.name,p.phone+" · "+(m.members[rider].profile.vehicle ?? ""))
            }
            if !o.service {card("Pickup point",o.pickup)}
            if o.delivery != .pickup {card(o.service ? "Service address":"Drop-off",o.address)}
            summary(o)
            if seller {
                if let shop=WalletService.shops(m).first(where:{$0.id==o.shopKey}){note("Seller Wallet · "+shop.name)}
                for (title,value) in WalletService.split(m,o){card(title,WalletService.money(value))}
                if !o.closed && !o.problem && [.pending,.held].contains(o.payment.state) {
                    note("Estimated commission · "+TaxConfig.rateLabel(WalletService.rate(o)))
                }
            }
            for event in o.events {b.append(Block("event",event.title,OrderService.stamp(event.time)))}
        }
        if !failure.isEmpty {b.insert(Block("error",failure),at:min(b.count,1))}
        return b
    }
}
