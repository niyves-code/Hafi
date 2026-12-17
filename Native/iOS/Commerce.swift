import SwiftUI
import UniformTypeIdentifiers
import UIKit
@testable import HafiLegacy

private func bif(_ amount:Int)->String {Desk().money(amount)}

struct WorkCalendar:View {
    let provider: Provider
    var busy:[Range<Int>]=[]
    @State private var month=Days.start(Days.today)
    private var grid:[GridItem]{Array(repeating:GridItem(.flexible(),spacing:3),count:7)}
    var body:some View {
        VStack(spacing:12) {
            HStack {
                Text(Days.text(month,monthOnly:true)).font(.headline)
                Spacer()
                Button {month=Days.start(month,-1)} label:{Image(systemName:"chevron.left").frame(width:34,height:36)}.accessibilityLabel("Previous month")
                Button {month=Days.start(month,1)} label:{Image(systemName:"chevron.right").frame(width:34,height:36)}.accessibilityLabel("Next month")
            }.buttonStyle(.borderless)
            LazyVGrid(columns:grid,spacing:5) {
                ForEach(Days.names,id:\.self){Text($0).font(.caption2).lineLimit(1).minimumScaleFactor(0.5).foregroundStyle(.secondary)}
                ForEach(0..<Days.weekday(month),id:\.self){_ in Color.clear.frame(height:30)}
                ForEach(month..<Days.start(month,1),id:\.self){date in
                    let status=BookingCalendar.dayState(date,busy)
                    let open=provider.open(date) && status != 2
                    Text(String(date-month+1)).font(.subheadline.monospacedDigit())
                        .foregroundStyle(open ? Color.hafi:Color.secondary)
                        .lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth:.infinity,minHeight:31)
                        .background(status==2 ? Color.secondary.opacity(0.18):status==1 ? Color.orange.opacity(0.25):open ? Color.hafi.opacity(0.16):.clear,in:Circle())
                        .overlay {if date==Days.today {Circle().stroke(Color.hafi,lineWidth:1.6)}}
                        .accessibilityLabel(Days.text(date)+(status==2 ? ", booked":status==1 ? ", partly booked":open ? ", available":", closed"))
                }
            }
            if !busy.isEmpty {Text("Orange · Partly booked     Gray fill · Fully booked").font(.caption).foregroundStyle(.secondary)}
            HStack {
                Label("Working days",systemImage:"circle.fill").foregroundStyle(Color.hafi)
                Spacer()
                Label("Today",systemImage:"circle")
            }.font(.caption)
        }.padding(.vertical,8)
    }
}

struct ProfileEditor:View {
    @Binding var market:Market
    var body:some View {
        Form {
            Section {
                ProfileHeader(banner:market.me.account.banner,photo:market.shop.avatar,initials:market.me.initials)
                Text(market.me.fullName).font(.title2.bold())
                Text(market.me.account.area+" · Member since "+Days.text(market.me.account.joined)).foregroundStyle(.secondary)
                if market.me.account.verified {Label("Phone verified",systemImage:"checkmark.seal.fill").foregroundStyle(Color.hafi)}
                ImageEditor(title:"Profile picture",photo:$market.shop.avatar)
                ImageEditor(title:"Profile banner",photo:$market.me.account.banner,wide:true)
            }
            Section("Personal details"){
                TextField("First name",text:$market.me.first)
                TextField("Middle name",text:$market.me.middle)
                TextField("Last name",text:$market.me.last)
                TextField("Neighbourhood",text:$market.me.account.area)
            }
            Section("My shops"){ShopLinks(market:$market)}
            Section("Availability"){WorkCalendar(provider:market.shop,busy:market.blockedHours(market.current))}
            Section {WeeklySchedule(days:$market.shop.days)} header:{Text("Regular working days")} footer:{Text("Changes save automatically for your main shop.")}
        }.marketList($market).navigationTitle("Profile")
    }
}

struct ShopHome:View {
    @Binding var market:Market
    @Binding var buyer:Bool
    let reply:(Int)->Void
    @State private var filter=RateFilter()
    @State private var query=""
    @State private var editor:Listing?
    @State private var removing:Listing?
    @State private var viewing: Match?
    @State private var near: String?
    @State private var enquiry: String?
    @State private var prefill: (room: String, text: String)?
    @State private var showChat = false
    private var results: [Match] { market.rankedSearch(query, area: near, filter: filter) }
    var body:some View {
        List {
            Picker("Shop view",selection:$buyer){Text("Shop owner").tag(false);Text("Buyer").tag(true)}
                .pickerStyle(.segmented).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            if buyer { buyerSections } else {ownerSections}
        }.marketList($market).navigationTitle("Shop")
        .toolbar {
            if !buyer {ToolbarItem(placement:.topBarTrailing){Button {editor=Listing()} label:{Label("Add listing",systemImage:"plus")}}}
        }
            .sheet(item: $editor) { item in OwnerListingEditor(market: $market, listing: item) }
            .sheet(item: $viewing) { selected in
                if let match = results.first(where: { $0.id == selected.id }) {
                    NavigationStack {
                        ListingDetail(
                            market: $market, item: match.item, seller: match.seller, pricing: match.quote.duration?.id)
                    }
                } else {
                    ContentUnavailableView("Listing unavailable", systemImage: "storefront")
            }
        }
            .sheet(isPresented: $showChat) { ChatsView(market: $market, selected: enquiry, prefill: prefill) }
        .confirmationDialog("Remove this listing?",isPresented:Binding(get:{removing != nil},set:{if !$0 {removing=nil}}),titleVisibility:.visible,presenting:removing){item in
            Button("Remove",role:.destructive){market.shop.listings.removeAll{$0.id==item.id}}
        }
    }
    @ViewBuilder private var ownerSections:some View {
        Section {
            NavigationLink {List{ShopLinks(market:$market)}.navigationTitle("Shop Profile")} label:{
                Label("Shop Profile",systemImage:"storefront.fill")
            }
            DisclosureGroup("Working calendar"){WorkCalendar(provider:market.shop,busy:market.blockedHours(market.current))}
            NavigationLink {ShopReviews(market:$market,seller:market.current)} label:{Label("Shop reviews",systemImage:"star")}
            OrderLink(market:$market,title:"Order management",icon:"shippingbox",route:"seller")
            OrderLink(market:$market,title:"Delivery jobs",icon:"bicycle",route:"rider")
            OrderLink(market:$market,title:"Delivery settings",icon:"truck.box",route:"fees")
            NavigationLink {InvoicesView(market:$market,sales:true)} label:{Label("Invoices",systemImage:"doc.text")}
            OrderLink(market:$market,title:"Seller Wallet",icon:"wallet.bifold",route:"wallet")
            NavigationLink { Reports(market:$market,sales:true) } label:{Label("Sales & taxes",systemImage:"chart.bar")}
        }
        Section("My listings") {
            Button {editor=Listing()} label:{Label("Add listing",systemImage:"plus.circle.fill")}
            ForEach(market.shop.listings){ item in
                HStack {
                    Button {editor=item} label:{
                        VStack(alignment:.leading,spacing:5) {
                            Text(item.name).font(.headline)
                            Text(item.summary).font(.subheadline).foregroundStyle(.secondary).lineLimit(2)
                            Text(item.priceLabel()+" · "+item.status).font(.caption).foregroundStyle(item.enabled && item.available ? Color.hafi:.secondary)
                        }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    Menu {
                        Button("Edit",systemImage:"pencil"){editor=item}
                        Button(item.enabled ? "Disable":"Enable",systemImage:item.enabled ? "eye.slash":"eye"){ var updated=item;updated.enabled.toggle();market.save(updated) }
                        Button("Remove",systemImage:"trash",role:.destructive){removing=item}.disabled(market.inUse(item.id))
                    } label:{Image(systemName:"ellipsis.circle").font(.title2).frame(width:36,height:44)}.accessibilityLabel("Manage "+item.name)
                }.padding(.vertical,4)
            }
        }
        Button("Nearby Asks",systemImage:"location"){reply(-1)}
    }
    @ViewBuilder private func pastSellers(_ sellers: [PastSeller]) -> some View {
        Text("Nothing found right now").font(.headline)
        if sellers.isEmpty { Text("No nearby seller has sold this before. Edit your search or try another area.") }
        ForEach(sellers) { past in
            VStack(alignment: .leading, spacing: 6) {
                Text(past.shop).font(.headline)
                Text(market.reputation(past.seller) + " · " + past.distanceLabel).font(.caption)
                    .foregroundStyle(.secondary)
                Text("This seller sold it before. Would you like to ask if they have more?").font(.subheadline)
                Button("Ask if they have more", systemImage: "message") {
                    let draft = market.searchDraft(query, area: near, filter: filter)
                    enquiry = ChatService.askPastSeller(
                        &market, id: past.id, draft: draft, browsing: true, filter: filter)
                    prefill = enquiry.map { ($0, ChatService.pastSellerPrompt(draft)) }
                    showChat = enquiry != nil
                }.accessibilityLabel("Ask " + past.shop + " if they have more")
            }.padding(.vertical, 4)
        }
    }
    @ViewBuilder private var buyerSections:some View {
        Section {
            VStack(alignment:.leading,spacing:5){
                Text("Total spent · All time").font(.subheadline).foregroundStyle(.secondary)
                Text(bif(market.purchases.reduce(0){$0+$1.total})).font(.title.bold()).foregroundStyle(Color.hafi)
            }
            OrderLink(market:$market,title:"My Orders",icon:"shippingbox",route:"buyer")
            OrderLink(market:$market,title:"Cart",icon:"cart",route:"cart")
            NavigationLink {InvoicesView(market:$market,sales:false)} label:{Label("Invoices",systemImage:"doc.text")}
            NavigationLink {PurchaseHistory(market:$market)} label:{Label("History & invoices",systemImage:"doc.text")}
            NavigationLink {Reports(market:$market)} label:{Label("Reports",systemImage:"chart.bar")}
        }
        Section("Services & goods") {
            TextField("Search shops or services",text:$query).submitLabel(.search)
            DurationFilter(filter:$filter)
            TextField(
                "Neighbourhood or coordinates",
                text: Binding(
                    get: { near ?? market.me.account.area }, set: { near = $0 }
                )
            ).accessibilityLabel("Near")
            let outcome = market.searchOutcome(query, area: near, filter: filter)
            let matches: [Match] = if case .found(let list) = outcome { list } else { [] }
            switch outcome {
            case .found: EmptyView()
            case .nothingFound(let sellers): pastSellers(sellers)
            case .noOpenings: Text("No open times nearby for this service. Try a later time or another area.")
            case .unresolved: Text("No matches. Try another area or clear the filters.")
            }
            if matches.isEmpty {
                Button("Reset search") {
                    query = ""
                    near = nil
                    filter = RateFilter()
                }
            }
            ForEach(matches) { match in
                let item = match.item
                Button {
                    viewing = match
                } label: {
                    HStack(spacing: 13) {
                        Image(systemName: item.service ? "wrench.and.screwdriver.fill" : "shippingbox.fill")
                            .frame(width: 40, height: 40).background(Color.hafi.opacity(0.12), in: Circle())
                            .foregroundStyle(Color.hafi)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(item.name).font(.headline)
                            Text(
                                match.quote.shop + " · " + market.reputation(match.seller) + " · " + match.distanceLabel
                            )
                            .font(.caption).foregroundStyle(.secondary)
                            Text(item.priceLabel(filter)).font(.subheadline.weight(.medium)).foregroundStyle(Color.hafi)
                        }
                        Spacer()
                        Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                    }.padding(.vertical, 5).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
        }
    }
}
struct ListingEditor:View {
    @Environment(\.dismiss) private var dismiss
    @State var listing:Listing
    let provider:Provider
    let tax:(String?)->Int
    let shops:[WalletService.Shop]
    let busy:[Range<Int>]
    var language = 0
    let onSave:(Listing)->Bool
    @StateObject private var capture = AskCapture()
    // Unsaved suggestions from the seller's offer. Saving them needs one explicit confirmation.
    @State private var offer = ListingDraft()
    @State private var confirming = false
    @State private var price=""
    @State private var rate=""
    @State private var discount=""
    @State private var inventory=""
    @State private var editingRate:RateDraft?
    @State private var invalid=false
    var body:some View {
        NavigationStack {
            Form {
                Section {
                    HStack(alignment: .top) {
                        TextField("Describe what you sell", text: $offer.text, axis: .vertical).lineLimit(1...4)
                            .accessibilityIdentifier("listingOffer")
                        Button {
                            capture.dictate(language) { offer.text = $0 }
                        } label: {
                            Image(systemName: capture.listening ? "stop.fill" : "mic.fill").foregroundStyle(.white)
                                .frame(width: 34, height: 34)
                                .background(capture.listening ? Color.red : Color.hafi, in: Circle())
                        }.buttonStyle(.borderless).accessibilityLabel(
                            capture.listening ? "Stop recording" : "Voice input")
                    }
                    if !capture.message.isEmpty {
                        Text(capture.message).font(.footnote).foregroundStyle(.secondary)
                    }
                    if !offer.question.isEmpty {
                        Text(offer.question).font(.footnote.bold()).foregroundStyle(Color.hafi)
                            .accessibilityIdentifier("listingQuestion")
                    }
                    if !offer.conflict.isEmpty {
                        Text(offer.conflict).font(.footnote).foregroundStyle(.orange)
                    }
                    if offer.needsReview {
                        let fields = ["Name", "Price", "Unit", "Stock", "Type"].filter { offer.suggested.contains($0) }
                        Text("AI suggested · " + fields.joined(separator: ", ").lowercased() + ". Check before saving.")
                            .font(.caption).foregroundStyle(Color.hafi)
                    }
                } header: {
                    Text("Describe what you sell")
                } footer: {
                    Text("Say or type the item, price and stock, such as “Mangoes, 500 each, 40 in stock”.")
                }
                Section("Details") {
                    Picker("Type",selection:$listing.service){Text("Service").tag(true);Text("Goods").tag(false)}.pickerStyle(.segmented)
                    if shops.count>1 {
                        Picker("Seller Wallet",selection:$listing.walletShop){
                            ForEach(shops){shop in Text(shop.name).tag(shop.id==WalletService.primary ? nil:Optional(shop.id))}
                        }
                    }
                    TextField("Name",text:$listing.name).accessibilityIdentifier("listingName")
                    Pictures(photos:Binding(get:{listing.photo.map{[$0]} ?? []},set:{listing.photo=$0.first}),limit:1)
                    Button("Generate with AI",systemImage:"sparkles"){
                        (listing.summary,listing.details)=AIService.describe(listing,area:provider.area)
                        listing.generated=true
                    }.disabled(listing.name.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                    if listing.generated==true {Text("AI suggested · Edit both descriptions below").font(.caption).foregroundStyle(Color.hafi)}
                    TextField("Short description",text:$listing.summary).accessibilityIdentifier("listingSummary")
                    TextField("Description",text:$listing.details,axis:.vertical).lineLimit(3...8).accessibilityIdentifier("listingDetails")
                }
                if listing.service {DurationEditor(item:$listing,defaultRate:Listing.parseRate(rate) ?? 0,editing:$editingRate)}
                if !listing.timed {Section {
                        HStack {
                            Text("Price · BIF")
                            Spacer()
                            TextField("Price", text: $price).multilineTextAlignment(.trailing).keyboardType(.numberPad)
                                .accessibilityIdentifier("listingPrice")
                        }
                        TextField(
                            "Unit (e.g. hour, bag)",
                            text: Binding(get: { listing.unit ?? "" }, set: { listing.unit = $0 })
                        ).accessibilityIdentifier("listingUnit")
                    HStack {Text("Discount per unit · FBu");Spacer();TextField("Discount",text:$discount).multilineTextAlignment(.trailing).keyboardType(.numberPad)}
                    HStack {Text("Taxes · %");Spacer();TextField("Tax rate",text:$rate).multilineTextAlignment(.trailing).keyboardType(.decimalPad)}
                    if let p=Int(price),(0...999999999).contains(p),let tax=Listing.parseRate(rate){
                        let net=max(0,p-max(0,Int(discount) ?? 0))
                        LabeledContent("Including tax",value:bif(net+TaxConfig.tax(net,tax)))
                    }
                } header:{Text("Pricing")} footer:{Text("Enter the price before tax and a rate from 0 to 100%.")}}
                Section {
                    if !listing.service {
                        TextField("Units in stock", text: $inventory).keyboardType(.numberPad).accessibilityIdentifier(
                            "listingStock")
                    }
                    Toggle("Available",isOn:$listing.available)
                    Toggle("Listing enabled",isOn:$listing.enabled)
                } footer:{Text("Disabled listings are hidden. Unavailable items remain visible.")}
                DisclosureGroup("Working calendar"){WorkCalendar(provider:provider,busy:busy)}
            }.scrollDismissesKeyboard(.interactively).alert("Check this listing", isPresented: $invalid) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(
                    offer.problem
                        ?? "Check required fields, pricing and stock. Keep the listing type and reserved units for open orders."
                )
            }
            .onChange(of: offer.text) { fill() }
            .onChange(of: listing.photo) { fill() }
            .onChange(of: [listing.name, price, listing.unit ?? "", inventory]) {
                offer.observe(listing, price: price, stock: inventory)
            }
            .onChange(of: listing.service) { offer.observe(listing, price: price, stock: inventory) }
            .onDisappear { capture.cancel() }
            .sheet(item:$editingRate){draft in RateEditor(listing:$listing,draft:draft)}
            .navigationTitle("Listing").navigationBarTitleDisplayMode(.inline)
            .onAppear {
                inventory = listing.stockField
                price = String(listing.price)
                discount = String(listing.discount ?? 0)
                rate =
                    listing.name.isEmpty && provider.billing.qualified
                    ? String(Double(tax(listing.walletShop)) / 100) : listing.percent
                offer = ListingDraft(listing, price: price, stock: inventory)
            }
            .onChange(of:listing.walletShop){_,key in if listing.name.isEmpty {rate=String(Double(tax(key))/100)}}
            .toolbar {
                ToolbarItem(placement:.cancellationAction){Button("Cancel"){dismiss()}}
                ToolbarItem(placement: .confirmationAction) { Button("Save") { commit(confirmed: false) } }
                // Number pads have no return key. Done closes any editor keyboard.
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Done") {
                        UIApplication.shared.sendAction(
                            #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
                    }
                }
            }
        }
        .alert("Check AI suggestions", isPresented: $confirming) {
            Button("Save listing") { commit(confirmed: true) }
            Button("Keep editing", role: .cancel) {}
        } message: {
            Text(offer.summary)
        }
    }

    // Reads the editor fields so corrections count, then fills only what the seller hasn't set.
    private func fill() {
        AIService.prefill(&offer, listing: &listing, price: &price, stock: &inventory)
    }

    private func commit(confirmed: Bool) {
        offer.observe(listing, price: price, stock: inventory)
        listing.discount = discount.isEmpty ? 0 : (Int(discount) ?? -1)
        if !listing.service {
            guard let count = Int(inventory), (0...999_999_999).contains(count) else {
                invalid = true
                return
            }
            listing.stock = count
        }
        listing.price = Int(price) ?? -1
        listing.rate = Listing.parseRate(rate) ?? -1
        listing.syncBasePrice()
        guard listing.valid else {
            invalid = true
            return
        }
        // AI suggestions are saved only after the seller confirms the summary.
        if !confirmed && offer.needsReview {
            confirming = true
            return
        }
        if onSave(listing) { dismiss() } else { invalid = true }
    }
}
struct ListingDetail:View {
    @Binding var market:Market
    let item:Listing
    let seller:Int
    @Environment(\.dismiss) private var dismiss
    @State private var orderRoute:OrderRoute?
    @State var pricing:String?=nil
    var body:some View {
        let shop=ShopService.provider(market,seller,item.walletShop ?? WalletService.primary)
        List {
            Section {
                VStack(alignment:.leading,spacing:6) {
                    if let photo=item.photo {Thumbnail(p:photo)}
                    Text(item.name).font(.title2.bold())
                    Text(item.summary).font(.headline)
                    if item.details != item.summary {Text(item.details).font(.subheadline).foregroundStyle(.secondary)}
                }.padding(.vertical,3)
                if !item.timed {VStack(alignment:.leading,spacing:5) {
                    LabeledContent("Total",value:bif(item.total)).bold()
                    if let discount=item.discount,discount>0 {Text("Discount · "+bif(discount)).font(.subheadline)}
                    Text(bif(item.net)+" + "+bif(item.tax)+" tax ("+item.percent+"%)").font(.subheadline).foregroundStyle(.secondary)
                }
            }}
            if item.timed {DurationChoices(item:item,selected:$pricing)}
            Section(shop.name+" · "+shop.area){
                SaveShop(market:$market,seller:seller)
                NavigationLink {ShopReviews(market:$market,seller:seller,key:item.walletShop ?? WalletService.primary)} label:{Text(market.reputation(seller))}
                Text("Service · "+market.stars(seller,item:item.id).label).font(.caption)
                WorkCalendar(provider:shop,busy:market.blockedHours(seller))
            }
        }.navigationTitle(item.kind).navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge:.bottom) {
                let available = MatchingService.available(market, seller: seller, item: item, quantity: 1)
            if seller==market.current {Text("Your listing · Edit in Shop owner").padding()} else {
                PrimaryAction(title:available ? (item.service ? "Book a slot":"Add to cart"):"Unavailable",icon:item.service ? "calendar":"cart"){
                    var flow=OrderFlow()
                    flow.product(&market,seller,item)
                    if let i=item.activeRates.firstIndex(where:{$0.id==pricing}){flow.update(&market,"o.option",i)}
                    orderRoute=OrderRoute(flow)
                }.disabled(!available).padding(.horizontal,20).padding(.vertical,8).background(.regularMaterial)
            }
        }
        .toolbar{ToolbarItem(placement:.cancellationAction){Button("Done"){dismiss()}}}
        .sheet(item:$orderRoute){route in OrderSheet(market:$market,flow:route.flow)}
    }
}

// The signed-in owner's listing editor, opened from Shop and from stock notices.
struct OwnerListingEditor: View {
    @Binding var market: Market
    let listing: Listing
    var body: some View {
        ListingEditor(
            listing: listing, provider: market.shop,
            tax: { ShopService.get(market, market.current, $0 ?? WalletService.primary).tax },
            shops: WalletService.shops(market), busy: market.blockedHours(market.current),
            language: market.desk.draft.language,
            onSave: {
                guard market.canSave($0) else { return false }
                market.save($0)
                return true
            })
    }
}

struct Alerts:View {
    @State private var order:OrderRoute?
    @State private var editing: Listing?
    @Binding var market:Market
    var body:some View {
        List {
            Toggle("In-app notifications",isOn:$market.me.notifications)
            if market.me.notifications {
                Button("Enable device notifications"){DeviceAlerts.enable()}
                let stock = NotificationService.inbox(market).filter { $0.kind != nil }
                if !stock.isEmpty {
                    Section("Stock") {
                        ForEach(stock) { n in
                            if let item = market.notifiedListing(n.id) {
                                Button {
                                    editing = item
                                } label: {
                                    VStack(alignment: .leading) {
                                        Text(n.message)
                                        Text(n.detail).font(.caption).foregroundStyle(.secondary)
                                    }
                                }.accessibilityIdentifier("noticeStock")
                                // One confirm action per open reminder, under its newest notice.
                                if n.kind == .stockCheck, market.stockCheckDue(item.id),
                                    stock.first(where: { $0.kind == .stockCheck && $0.listing == item.id })?.id == n.id
                                {
                                    Button("Still in stock") { OrderService.confirmStock(&market, listing: item.id) }
                                        .accessibilityIdentifier("confirmStock")
                                }
                            }
                        }
                    }
                }
                Section("Order updates"){
                    ForEach(NotificationService.inbox(market)){n in
                        if let linked=market.notifiedOrder(n.id) {
                            Button{order=OrderRoute(market,linked)} label:{
                                VStack(alignment:.leading){Text(n.message);Text(n.detail).font(.caption).foregroundStyle(.secondary)}
                            }.accessibilityIdentifier("noticeOrder")
                        }
                    }
                }
                Section("Activity") {
                    if market.purchases.isEmpty && market.desk.orders.isEmpty {Text("No activity yet.")}
                    ForEach(market.desk.orders.indices.filter{market.me.account.alerts[2] && market.desk.orders[$0].orderOnly != true},id:\.self){i in
                        let r=market.desk.orders[i]
                        NavigationLink {
                            AskReference(market:$market,request:r,title:r.label,area:r.area)
                        }label:{Label(r.label+" · \(r.quotes.count) quotes",systemImage:"bubble.left")}
                    }
                    ForEach(market.me.account.alerts[3] ? market.purchases:[]){r in
                        NavigationLink {
                            if let b=market.issuedDocument(r){DocumentView(market:$market,id:b.id)}
                            else {ReceiptView(market:$market,id:r.id)}
                        }label:{Label((r.issued ? "Invoice ready · ":"Purchase · ")+r.item,systemImage:"doc.text")}
                    }
                }
            }
        }.marketList($market).navigationTitle("Notifications").sheet(item:$order){OrderSheet(market:$market,flow:$0.flow)}
        .sheet(item: $editing) { OwnerListingEditor(market: $market, listing: $0) }
    }
}

struct PurchaseHistory:View {
    @Binding var market:Market
    var body:some View {
        List {
            if market.purchases.isEmpty {Text("No purchases yet. Browse the Buyer tab to get started.")}
            ForEach(market.purchases){r in
                NavigationLink {ReceiptView(market:$market,id:r.id)} label:{
                    VStack(alignment:.leading,spacing:6) {
                        Text(r.item).font(.headline)
                        Text(r.provider+" · "+r.area).foregroundStyle(.secondary)
                        Text(r.outcome).font(.caption)
                        Text(Days.text(r.date)+" · "+bif(r.total)).font(.subheadline.bold())
                        Text((r.sample ? "Sample · ":"")+(r.issued ? "Document available":"No document issued")).font(.caption).foregroundStyle(Color.hafi)
                    }.padding(.vertical,4)
                }
            }
        }.marketList($market).navigationTitle("History & invoices")
    }
}

struct Reports:View {
    @Environment(\.dynamicTypeSize) private var typeSize
    @Binding var market:Market
    @State var sales=false
    @State private var period=4
    var body:some View {
        let result=market.report(period,sales:sales)
        List {
            Section {
                Picker("Activity",selection:$sales){Text("Spending").tag(false);Text("Sales").tag(true)}.pickerStyle(.segmented)
                Picker("Period",selection:$period) {
                    ForEach(Days.filters.indices,id:\.self){i in Text(Days.filters[i]).tag(i)}
                }
                Text(result.label).font(.subheadline).foregroundStyle(.secondary)
            }
            if sales {
                Section("Completed orders") {
                    ForEach(WalletService.sales(market,range:result.range).rows,id:\.0){row in
                        LabeledContent(row.0,value:WalletService.money(row.1)).monospacedDigit()
                    }
                }
            }
            Section {
                Text(bif(result.total)).font(.largeTitle.bold()).foregroundStyle(Color.hafi)
                LabeledContent("Before tax",value:bif(result.amount))
                LabeledContent("Tax on issued documents",value:bif(result.tax))
                LabeledContent("Withholding",value:bif(result.withholding))
                LabeledContent("Transactions",value:String(result.entries.count))
            } header:{Text(sales ? "Net billed sales":"Net billed purchases")} footer:{
                if result.entries.contains(where:{$0.sample}){Text("Includes sample transactions for this demo.")}
            }
            Section {
                Label(market.insight(period,sales:sales),systemImage:"sparkles").font(.subheadline)
            } header:{Text("AI suggested")}
            Section("By shop & area"){
                if result.entries.isEmpty{Text("No transactions in this period. Choose another period or activity.").foregroundStyle(.secondary)}
                ForEach(result.breakdown,id:\.0){row in LabeledContent(row.0,value:bif(row.1))}
            }
            Button {} label:{
                if typeSize.isAccessibilitySize {
                    VStack(alignment:.leading){
                        Label("Download",systemImage:"arrow.down.circle")
                        Text("Coming Soon").font(.subheadline)
                    }.fixedSize(horizontal:false,vertical:true)
                }else{HStack{Label("Download",systemImage:"arrow.down.circle");Spacer();Text("Coming Soon")}}
            }.disabled(true)
        }.marketList($market).navigationTitle("Reports")
    }
}

struct ReceiptView:View {
    @Binding var market:Market
    let id:String
    var record:Record {market.purchases.first{$0.id==id}!}

    var body:some View {
        List {
            Section {
                Text(record.item).font(.headline)
                Text(record.provider+" · "+record.area)
                Text(Days.text(record.date))
                Text(record.outcome)
                if record.cancelled != true {
                    LabeledContent("Subtotal",value:bif(record.amount))
                    LabeledContent("Tax",value:bif(record.tax))
                }
                LabeledContent("Total",value:bif(record.total)).bold()
            } header:{Text("Purchase · "+String(record.id.prefix(12)))}
            if market.eligible(record){
                NavigationLink {RatingForm(market:$market,order:record)} label:{Label(record.review==nil ? "Rate purchase":"Edit rating",systemImage:"star")}
            }
            if let status = market.ratingStatus(record) {
                Text(status).font(.footnote).foregroundStyle(.secondary)
            }
            if market.members.indices.contains(record.seller) {
                NavigationLink("Shop reviews"){ShopReviews(market:$market,seller:record.seller)}
            }
            ForEach(InvoiceService.list(market,sales:false).filter{$0.reference==(record.askID ?? record.id)}){bill in
                NavigationLink(bill.number ?? bill.kind.label(false)){DocumentView(market:$market,id:bill.id)}
            }
        }.marketList($market).navigationTitle("Purchase")
    }
}
