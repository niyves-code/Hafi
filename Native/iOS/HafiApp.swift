import SwiftUI
import UIKit

@main struct HafiApp: App {
    init(){ DeviceAlerts.install() }
    var body: some Scene {
        WindowGroup { AccountRoot() }
    }
}

extension Color {
    static let hafi = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
          ? UIColor(red:0.32,green:0.88,blue:0.72,alpha:1)
          : UIColor(red:0.01,green:0.41,blue:0.32,alpha:1)
    })
}

struct PrimaryAction: View {
    let title: String
    let icon: String
    let perform: () -> Void
    private var button: some View {
        Button(action: perform) {
            Label(title, systemImage:icon).font(.headline).frame(maxWidth:.infinity,minHeight:32)
        }.controlSize(.large).tint(Color(red:0.01,green:0.4,blue:0.31))
    }
    var body: some View {
        if #available(iOS 26.0, *) {
            button.buttonStyle(.glassProminent)
        } else {
            button.buttonStyle(.borderedProminent).buttonBorderShape(.capsule)
        }
    }
}

struct HafiView: View {
    @Binding var market:Market
    @Binding var desk:Desk
    let logout: () -> Void
    @State private var buyer = false
    @State private var orderRoute:OrderRoute?
    @State private var chatting=false
    @State private var chatID:String?
    @State private var nearby=false
    @State private var responding:Nearby?
    @State private var filters=NearbyFilters()
    @State private var help = false
    @State private var search = ""
    @State private var closeRequest = false
    @State private var copied = false
    @FocusState private var editing: Bool
    @Environment(\.colorScheme) var scheme
    @Environment(\.dynamicTypeSize) var typeSize
    @Environment(\.scenePhase) var phase
    @State private var profileIcon:UIImage?

    // Template initials use the native tab tint. A photo retains its original colors.
    private func makeProfileIcon() -> UIImage? {
        let photo=market.shop.avatar?.image
        let initials=market.me.initials
        guard photo != nil || !initials.isEmpty else{return nil}
        let bounds=CGRect(x:0,y:0,width:25,height:25)
        let image=UIGraphicsImageRenderer(size:bounds.size).image { _ in
            if let photo {
                UIBezierPath(ovalIn:bounds).addClip()
                let scale=max(bounds.width/photo.size.width,bounds.height/photo.size.height)
                let w=photo.size.width*scale,h=photo.size.height*scale
                photo.draw(in:CGRect(x:bounds.midX-w/2,y:bounds.midY-h/2,width:w,height:h))
            }else{
                UIColor.black.setStroke()
                let circle=UIBezierPath(ovalIn:bounds.insetBy(dx:1,dy:1))
                circle.lineWidth=1.8
                circle.stroke()
                let font=UIFont.systemFont(ofSize:initials.count==1 ? 13:10,weight:.bold)
                let text=NSAttributedString(string:initials,attributes:[.font:font,.foregroundColor:UIColor.black])
                text.draw(at:CGPoint(x:bounds.midX-text.size().width/2,y:bounds.midY-text.size().height/2))
            }
        }
        return image.withRenderingMode(photo==nil ? .alwaysTemplate:.alwaysOriginal)
    }

    private func t(_ a:String, _ b:String) -> String { desk.t(a,b) }
    private func send(_ action:String, _ i:Int = 0) {
        editing = false
        copied = false
        if action=="pick" {
            guard let r=desk.selected,r.quotes.indices.contains(i) else{return}
            let ok=r.quotes[i].thread.map{ChatService.accept(&market,$0)} ?? InvoiceService.accepted(&market,order:desk.current,quote:i)
            if ok,let order=market.trades.first(where:{$0.ask==r.key}){orderRoute=OrderRoute(market,order)}
            return
        }
        if (action=="undo" || action=="close") && !InvoiceService.withdraw(&market){return}
        if action=="collect", let request=desk.selected,request.collected==nil {market.recordPickup(request)}
        if action=="reply" {buyer=false}
        desk.perform(action,value:i,provider:market.shop)
    }
    private var selection: Binding<Int> {
        Binding(get:{ desk.tab },set:{ index in
            if index != desk.tab,Desk.tabRoutes.indices.contains(index) { send(Desk.tabRoutes[index]) }
        })
    }
    private func pushed(_ page:String, root:String) -> Binding<Bool> {
        Binding(get:{desk.page == page && desk.selected != nil}, set:{ show in
            if !show && desk.page == page { send(root) }
        })
    }
    private var language: Binding<Bool> {
        Binding(get:{desk.english},set:{if $0 != desk.english {send("language")}})
    }
    private var area: Binding<Int> {
        Binding(get:{desk.area},set:{send("area",$0)})
    }
    var body: some View {
        TabView(selection:selection) {
            NavigationStack { ask }
                .tabItem { Label(desk.tabs[0],systemImage:"plus.bubble.fill") }.tag(0)
            NavigationStack {
                inbox(shop:false)
                    .navigationDestination(isPresented:pushed("offers",root:"history")) { offers }
            }.tabItem { Label(desk.tabs[1],systemImage:"list.bullet.rectangle.fill") }.tag(1)
            NavigationStack {
                ShopHome(market:$market,buyer:$buyer,reply:{_ in nearby=true;send("history")})
                    .navigationDestination(isPresented:pushed("quote",root:"shop")) { quote }
            }.tabItem { Label(desk.tabs[2],systemImage:"storefront.fill") }.tag(2)
            NavigationStack { ProfileEditor(market:$market) }
                .tabItem {
                    Label {
                        Text(desk.tabs[3])
                    } icon: {
                        if let profileIcon {Image(uiImage:profileIcon)}
                        else {Image(systemName:"person.circle")}
                    }
                }.tag(3)
            NavigationStack { more }
                .tabItem { Label(desk.tabs[4],systemImage:"ellipsis") }.tag(4)
        }
        .tint(.hafi)
        .task(id:[market.me.initials,market.shop.avatar?.file ?? ""]){ profileIcon=makeProfileIcon() }
        .sheet(item:$orderRoute){route in OrderSheet(market:$market,flow:route.flow)}
        .sheet(item:$responding){card in RespondView(market:$market,card:card)}
        .sheet(isPresented:$chatting){ChatsView(market:$market,selected:chatID)}
        .sheet(isPresented:$help) { helpSheet }

    }

    // The controls live on the standard navigation and tab surfaces.
    private var chatButton:some View {
        Button{chatID=nil;chatting=true} label:{ChatBadge(count:ChatService.unread(market))}.accessibilityLabel("Chats").accessibilityIdentifier("openChats")
    }
    private var ask: some View {
        ScrollView {
            VStack(spacing:18) {
                ZStack(alignment:.topLeading) {
                    Lakeshore().accessibilityHidden(true)
                    VStack(alignment:.leading,spacing:5) {
                        Text(t("Que cherchez-vous ?","What do you need?"))
                            .font(.largeTitle.bold()).tracking(-1).accessibilityAddTraits(.isHeader)
                        Label("Bujumbura · Goods & services",systemImage:"mappin.and.ellipse").font(.subheadline.weight(.medium))
                    }.foregroundStyle(scheme == .dark ? Color.white : Color(red:0.03,green:0.23,blue:0.21))
                    .padding(.top,119).padding(.horizontal,22)
                }.frame(minHeight:typeSize.isAccessibilitySize ? 360:270)
                AskComposer(market:$market,draft:$desk.draft)
            }
        }
        .background(Color(uiColor:.systemGroupedBackground))
        .ignoresSafeArea(edges:.top)
        .scrollDismissesKeyboard(.interactively)
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden,for:.navigationBar)
        .toolbar {
            ToolbarItem(placement:.topBarLeading) {
                Button { help = true } label: {
                    HStack(spacing:6) {
                        Image(systemName:"location.north.fill").rotationEffect(.degrees(43)).font(.subheadline.bold())
                        Text("hafi").font(.system(.title3,design:.rounded,weight:.heavy))
                    }.fixedSize().foregroundStyle(Color.hafi)
                }.accessibilityLabel(t("À propos de Hafi","About Hafi"))
            }
            ToolbarItem(placement:.topBarTrailing) {chatButton}
            ToolbarItem(placement:.topBarTrailing) {
                Menu {
                    Button { help = true } label: { Label(t("Mode d’emploi","How to use Hafi"),systemImage:"questionmark.circle") }
                    languagePicker
                } label:{ Label(t("Options","Options"),systemImage:"ellipsis") }
            }
        }
    }
    @ViewBuilder private func timing(labels:[String],selection:Binding<Int>) -> some View {
        let picker = Picker(t("Délai","Time"),selection:selection) {
            ForEach(labels.indices,id:\.self){i in Text(labels[i]).tag(i)}
        }.labelsHidden()
        if typeSize.isAccessibilitySize { picker.pickerStyle(.menu) }
        else { picker.pickerStyle(.segmented) }
    }
    private func status(_ r:Request) -> String {
        r.status
    }
    private func inbox(shop:Bool) -> some View {
        let ids = desk.orders.indices.filter { index in
            let r = desk.orders[index]
            if r.orderOnly==true {return false}
            return shop ? r.acceptsQuote : search.isEmpty || (r.label+" "+r.area).localizedCaseInsensitiveContains(search)
        }
        return List {
            Picker("Requests",selection:$nearby) {
                Text("My Asks").tag(false);Text("Nearby Asks").tag(true)
            }.pickerStyle(.segmented).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
            if nearby {
                NearbySection(market:$market,filters:$filters,open:{id in chatID=id;chatting=true},responding:$responding)
            }else {
                TextField("Search my Asks",text:$search)
            }
            if !nearby && !ids.isEmpty {
                Section {
                    ForEach(ids,id:\.self){i in
                        let r = desk.orders[i]
                        Button {send(shop ? "reply":"open",i)} label:{
                            HStack(spacing:14) {
                                Image(systemName:shop ? "tag.fill":r.collected==true ? "checkmark.circle.fill":"shippingbox.fill")
                                    .font(.title3).frame(width:42,height:42).background(Color.hafi.opacity(0.1),in:Circle())
                                VStack(alignment:.leading,spacing:5) {
                                    Text(r.label).font(.headline).foregroundStyle(.primary)
                                    Text(r.area+" · "+desk.times[r.due]).font(.subheadline).foregroundStyle(.secondary)
                                    if !shop {Text(status(r)).font(.caption.weight(.medium)).foregroundStyle(Color.hafi)}
                                }
                                Spacer()
                                Image(systemName:"chevron.right").font(.footnote.bold()).foregroundStyle(.tertiary)
                            }.padding(.vertical,6).contentShape(Rectangle())
                        }.buttonStyle(.plain)
                    }
                }
            }
            if !nearby && ids.isEmpty {
                if !shop && !search.isEmpty {ContentUnavailableView.search(text:search)}
                else {
                    ContentUnavailableView {
                        Label(shop ? t("Aucun devis en attente","No quotes due") : t("Aucune demande","No requests yet"),systemImage:shop ? "storefront":"shippingbox")
                    } description:{
                        Text(shop ? t("Les demandes ouvertes apparaîtront ici.","Open requests will appear here.") : t("Comparez les offres locales.","Ask for goods or services nearby."))
                    } actions:{
                        Button(t("Nouvelle demande","New request")){send("ask")}.buttonStyle(.borderedProminent)
                    }
                }
            }
        }.marketList($market).navigationTitle("Requests")
        .onChange(of:desk.page){_,page in if page=="offers"{nearby=false;search=""}}
        .toolbar {
            ToolbarItem(placement:.topBarTrailing) {chatButton}
            ToolbarItem(placement:.topBarTrailing) {
                Button {send("ask")} label:{Label(t("Nouvelle demande","New request"),systemImage:"plus")}
            }
        }
    }
    @ViewBuilder private var offers: some View {
        if let r=desk.selected {
            List {
                Section {
                    Text(r.label).font(.title3.bold())
                    Label(r.area+" · "+desk.times[r.due],systemImage:"mappin.and.ellipse")
                    Text(r.info).font(.footnote).foregroundStyle(.secondary)
                    if let photos=r.photos,!photos.isEmpty {ScrollView(.horizontal){HStack{ForEach(photos,id:\.file){Thumbnail(p:$0)}}}}
                } header:{Text(status(r))}
                if r.pending && r.quotes.isEmpty {Text("Waiting for responses · Local preview")}
                ForEach(r.quotes.indices,id:\.self){i in
                    if r.chosen == nil || r.chosen==i {
                        let q=r.quotes[i]
                        Section {
                            VStack(alignment:.leading,spacing:8){
                                Text(q.shop).font(.headline)
                                Text(desk.money(q.total)).font(.title2.bold()).foregroundStyle(Color.hafi)
                                Text(q.info).font(.subheadline)
                                if let reason=q.reason {Label("AI suggested · "+reason,systemImage:"sparkles").font(.footnote).foregroundStyle(.secondary)}
                            }
                            HStack {
                                if q.seller != nil {Button("Chat",systemImage:"bubble.left"){chatID=ChatService.open(&market,i);chatting=chatID != nil}}
                                Spacer()
                                if r.pending {Button("Accept",systemImage:"checkmark"){
                                    send("pick",i)
                                }.disabled(q.seller.map{ChatService.blocked(market,$0)} ?? false)}
                            }.buttonStyle(.borderless)
                        }
                    }
                }
                if r.pending {
                    Section {
                        Button {UIPasteboard.general.string = desk.message; copied=true} label:{
                            Label(copied ? t("Copié","Copied"):t("Copier le message","Copy French message"),systemImage:copied ? "checkmark":"doc.on.doc")
                        }
                    }
                } else if let order=market.trades.first(where:{$0.ask != nil && $0.ask==r.key}) {
                    Button(order.placed==nil && !order.closed ? "Continue checkout":"View order"){orderRoute=OrderRoute(market,order)}
                } else if r.collected==nil {
                    actionRow(t("Terminer","Mark completed"),icon:"checkmark",action:"collect")
                    Section { if InvoiceService.canReopen(market,r){Button(t("Revoir les offres","Review quotes")){send("undo")}}else{Text("Document issued · Contact the seller for corrections.")} } footer:{
                        Text(t("Vérifiez avant de payer.","Check the work or goods before paying."))
                    }
                }
                if r.collected == nil && InvoiceService.canReopen(market,r) {
                    Button(t("Fermer sans achat","Close without purchase"),role:.destructive){closeRequest=true}
                } else {actionRow(t("Nouvelle demande","New request"),icon:"plus",action:"ask")}
            }.navigationTitle(r.pending ? t("Offres locales","Local quotes") : status(r)).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                if r.pending {
                    ToolbarItem(placement:.topBarTrailing) { ShareLink(item:desk.message) }
                }
            }

            .confirmationDialog(t("Fermer cette demande ?","Close this request?"),isPresented:$closeRequest,titleVisibility:.visible){
                Button(t("Fermer sans achat","Close without purchase"),role:.destructive){send("close")}
            }
        }
    }
    private func actionRow(_ label:String,icon:String,action:String) -> some View {
        Section {
            PrimaryAction(title:label,icon:icon){send(action)}
                .listRowBackground(Color.clear).listRowInsets(EdgeInsets())
        }
    }
    @ViewBuilder private var quote: some View {
        if let r=desk.selected {
            Form {
                Section(market.shop.name) {
                    Text(r.label).font(.headline)
                    Text(r.info).font(.footnote)
                    Label(r.area+" · "+desk.times[r.due],systemImage:"mappin.and.ellipse")
                }
                Section {
                    HStack {
                        TextField(t("Prix total","Total price"),text:$desk.price).keyboardType(.numberPad).focused($editing)
                        Text("BIF").foregroundStyle(.secondary)
                    }
                    Text(t("Prêt dans","Ready in"))
                    timing(labels:["10 min","30 min","60 min"],selection:$desk.delay)
                } footer:{Text(desk.warning.isEmpty ? t("Confirmez la quantité et la référence exacte.","Confirm the quantity and scope.") : desk.warning).foregroundStyle(desk.warning.isEmpty ? Color.secondary:.red)}
                actionRow(t("Envoyer le devis","Send quote"),icon:"checkmark.circle",action:"confirm")
                DisclosureGroup("Working calendar"){WorkCalendar(provider:market.shop,busy:market.blockedHours(market.current))}
            }.navigationTitle(t("Votre devis","Your quote"))
            .toolbar {ToolbarItemGroup(placement:.keyboard){Spacer();Button(t("OK","Done")){editing=false}}}
        }
    }
    private var languagePicker: some View {
        Picker(selection:language) {
            Text("English").tag(true)
            Text("Français").tag(false)
        } label:{Label(t("Langue","Language"),systemImage:"globe")}
    }
    private var more: some View {
        Form {
            Section {
                Button{chatID=nil;chatting=true} label:{Label("Chats",systemImage:"bubble.left.and.bubble.right")}.badge(ChatService.unread(market))
                NavigationLink {FavoritesView(market:$market)} label:{Label("Favorites",systemImage:"heart")}
                NavigationLink { Alerts(market:$market) } label:{Label("Notifications",systemImage:"bell")}
                NavigationLink { Reports(market:$market) } label:{Label(t("Rapports","Reports"),systemImage:"chart.bar")}
                NavigationLink { PurchaseHistory(market:$market) } label:{Label(t("Achats et factures","Purchases & invoices"),systemImage:"doc.text")}
            }
            Section {
                NavigationLink { Form {
                languagePicker
                Picker(selection:area){
                    ForEach(desk.zones.indices,id:\.self){i in Text(desk.zones[i]).tag(i)}
                } label:{Label(t("Retrait","Pickup area"),systemImage:"mappin.and.ellipse")}
                Toggle("In-app notifications",isOn:$market.me.notifications)
                }.navigationTitle(t("Réglages","Settings")) } label:{Label(t("Réglages","Settings"),systemImage:"gearshape")}
            }
            Section {
                Button {help=true} label:{Label(t("Mode d’emploi","How to use Hafi"),systemImage:"questionmark.circle")}
                LabeledContent(t("Version","Version"),value:"Hafi 1.0")
            } footer: {Text(t("Démo locale. Les données restent ici, sauf si vous partagez un message.","Local demo. Requests stay on this device unless you share a message."))}
            Button(t("Déconnexion","Sign Out"),role:.destructive,action:logout)
        }.marketList($market).navigationTitle(desk.tabs[4])
    }
    private var helpSheet: some View {
        NavigationStack {
            List {
                Section {
                    Label(t("Décrivez votre besoin.","Type or speak about any good or service."),systemImage:"1.circle.fill")
                    Label(t("Vérifiez les suggestions.","Review suggestions and send your Ask."),systemImage:"2.circle.fill")
                    Label(t("Choisissez une offre, puis confirmez le retrait.","Accept a response and mark it completed."),systemImage:"3.circle.fill")
                } footer:{Text(t("Démo sans commande ni paiement réel.","The demo places no orders or payments."))}
            }.navigationTitle(t("Mode d’emploi","How to use Hafi")).navigationBarTitleDisplayMode(.inline)
            .toolbar {ToolbarItem(placement:.confirmationAction) {Button(t("OK","Done")) {help=false}}}
        }.presentationDetents([.medium,.large]).presentationDragIndicator(.visible)
    }
}
private struct SettingLabel: LabelStyle {
    func makeBody(configuration:Configuration) -> some View {
        HStack(spacing:10){configuration.icon.foregroundStyle(Color.hafi).frame(width:22);configuration.title}
    }
}

// A small vector view of the lakeshore. No downloaded images or map service.
struct Lakeshore: View {
    @Environment(\.colorScheme) var scheme
    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let sx = w / 400, sy = h / 270
            context.scaleBy(x:sx,y:sy)
            func color(_ n:Int) -> Color {
                Color(red:Double(n >> 16)/255,green:Double(n >> 8 & 255)/255,blue:Double(n & 255)/255)
            }
            func oval(_ x:CGFloat,_ y:CGFloat,_ width:CGFloat,_ height:CGFloat,_ fill:Int) {
                context.fill(Path(ellipseIn:CGRect(x:x,y:y,width:width,height:height)),with:.color(color(fill)))
            }
            func shape(_ fill:Int,_ points:[CGPoint]) {
                var p=Path();p.addLines(points);p.closeSubpath()
                context.fill(p,with:.color(color(fill)))
            }
            func p(_ x:CGFloat,_ y:CGFloat)->CGPoint {CGPoint(x:x,y:y)}
            let night = scheme == .dark
            let sky=night ? Gradient(colors:[color(0x091c2a),color(0x164560),color(0x337689)]) : Gradient(colors:[color(0x93decf),color(0xc9eee0),color(0xffefbc)])
            context.fill(Path(CGRect(x:0,y:0,width:400,height:270)),with:.linearGradient(sky,startPoint:p(0,0),endPoint:p(0,239)))
            if night {
                for i in 0..<26 {
                    let x=CGFloat((i*59)%383+5), y=CGFloat((i*77)%110+6)
                    oval(x,y,1.4,1.4,0x93c8d4)
                }
            }
            let radius:CGFloat=night ? 23:30
            let sun=CGRect(x:310-radius,y:151-radius*sx/sy,width:radius*2,height:radius*2*sx/sy)
            context.fill(Path(ellipseIn:sun),with:.color(color(0xfff3bb)))
            if night {
                context.fill(Path(ellipseIn:sun.offsetBy(dx:-9,dy:-8)),with:.color(color(0x205772)))
            }
            for bird in [p(267,119),p(278,111),p(252,112)] {
                var arc=Path();arc.move(to:bird)
                arc.addQuadCurve(to:p(bird.x+5,bird.y+3),control:p(bird.x+4,bird.y))
                arc.addQuadCurve(to:p(bird.x+10,bird.y),control:p(bird.x+6,bird.y))
                context.stroke(arc,with:.color(color(night ? 0x93c8d4:0x436d63)),lineWidth:1.2)
            }
            shape(night ? 0x437587:0x94c7af,[p(0,195),p(38,202),p(86,210),p(119,202),p(141,203),p(177,189),p(196,192),p(233,178),p(242,177),p(253,170),p(276,176),p(305,162),p(337,151),p(365,154),p(400,130),p(400,255),p(0,255)])
            shape(night ? 0x29647b:0x61ab99,[p(0,203),p(46,210),p(94,212),p(141,202),p(186,201),p(210,194),p(234,192),p(274,179),p(299,179),p(352,161),p(400,156),p(400,240),p(0,240)])
            shape(night ? 0x15576a:0x308d80,[p(170,220),p(236,199),p(279,193),p(301,183),p(320,185),p(362,162),p(400,169),p(400,235)])
            let lake=night ? Gradient(colors:[color(0x388aa2),color(0x165477)]) : Gradient(colors:[color(0xabe1cb),color(0x63c5b7)])
            context.fill(Path(CGRect(x:0,y:214,width:400,height:56)),with:.linearGradient(lake,startPoint:p(0,214),endPoint:p(0,270)))
            shape(0x348d79,[p(0,196),p(22,202),p(54,205),p(82,211),p(139,216),p(0,216)])
            for i in 0..<14 {
                let x=CGFloat(i*53%228),y=CGFloat(219+i*13%48)
                oval(x,y,CGFloat(12+i*7%32),1,night ? 0x68abba:0xb5e7cf)
            }
            shape(0x116a60,[p(123,215),p(221,207),p(242,204),p(267,195),p(319,198),p(400,167),p(400,270),p(116,270),p(192,258),p(238,244),p(267,239),p(294,223)])
            for i in 0..<26 {
                let x=CGFloat(209+i*19%196),y=CGFloat(216-i*19%196/6)
                oval(x,y-10,16,15,0x196f60)
                if i%3==0 {continue}
                shape(i%2==0 ? 0xffd4a0:0xffedc8,[p(x,y),p(x+10,y),p(x+10,y-8),p(x,y-8)])
                shape(0xe9814c,[p(x-2,y-7),p(x+5,y-12),p(x+12,y-7)])
                shape(0x225d52,[p(x+4,y),p(x+6,y),p(x+6,y-5),p(x+4,y-5)])
            }
            shape(0x084f48,[p(65,270),p(170,259),p(220,253),p(244,245),p(285,242),p(335,218),p(400,207),p(400,270)])
            shape(0x175e50,[p(0,231),p(54,242),p(112,267),p(152,270),p(0,270)])
            for j in 0..<14 {
                let x=CGFloat(j*23%92),y=CGFloat(240+j*23%92/3)
                oval(x-10,y-5,25,26,0x0b5049)
            }
            shape(0x17594d,[p(117,234),p(137,234),p(132,237),p(121,237)])
            shape(0xffefc8,[p(127,233),p(127,219),p(119,233)])
            for base in [p(357,254),p(389,223),p(311,253)] {
                let length:CGFloat=base.x==357 ? 90:55
                let x=base.x-6, y=base.y-length
                let dark=0x063f3b
                shape(dark,[p(base.x-3,base.y),p(x-1,y),p(x+1,y),p(base.x+3,base.y)])
                for k in 0..<8 {
                    let a=Double(k)*0.77
                    let dx=CGFloat(cos(a))*length*0.42,dy=CGFloat(sin(a))*length*0.24
                    var leaf=Path();leaf.move(to:p(x,y))
                    leaf.addQuadCurve(to:p(x+dx,y+dy+7),control:p(x+dx*0.62,y+dy*0.4-20))
                    leaf.addQuadCurve(to:p(x,y),control:p(x+dx*0.55,y+dy*0.4-3))
                    context.fill(leaf,with:.color(color(dark)))
                }
            }
            for i in 0..<25 {
                let x=CGFloat(i*53%205)
                oval(215+x,253-x/8,30,42,0x063f3b)
            }
        }.clipped()
    }
}

extension View {
    // Views read the local store directly. Refresh also settles elapsed deadlines.
    func marketList(_ store:Binding<Market>)->some View {
        scrollDismissesKeyboard(.interactively).refreshable {
            await MainActor.run { OrderService.reconcile(&store.wrappedValue) }
        }
    }
}
