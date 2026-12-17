import SwiftUI
import CommonCrypto
@testable import HafiLegacy

struct AccountRoot: View {
    static let testing = ProcessInfo.processInfo.arguments.contains("-HafiUITest")
    @State private var market=Market()
    @State private var loadFailed=false
    private func load() {
        let defaults=UserDefaults.standard
        do {
            if !Self.testing,let data=defaults.data(forKey:"market.v1") {
                var saved=try JSONDecoder().decode(Market.self,from:data)
                saved.installSeeds()
                market=saved
            } else if !Self.testing,let old=defaults.data(forKey:"desk") {
                market=Market(old:try JSONDecoder().decode(Desk.self,from:old))
            }
            market.installOrderSamples()
            MediaService.remove(AccountService.purge(&market))
            if Self.testing,ProcessInfo.processInfo.arguments.contains("-HafiCleanTest") {
                let phone="25700003333"
                _=market.register(phone,AccountService.derive(ProcessInfo.processInfo.environment["HAFI_TEST_INPUT"] ?? "",phone),["Clean","","Test"])
            }
            if !Self.testing,let data=try? JSONEncoder().encode(market){defaults.set(data,forKey:"market.v1")}
            loadFailed=false
        }catch{loadFailed=true}
    }
    @ObservedObject private var alerts=DeviceAlerts.shared
    @State private var openedOrder:OrderRoute?
    @State private var openedListing: Listing?
    @State private var missingOrder=false
    private func openAlert(){
        guard signedIn,market.me.active,!splash,let id=alerts.pending else{return}
        alerts.pending=nil
        if let order = market.notifiedOrder(id) {
            openedOrder = OrderRoute(market, order)
        } else if let item = market.notifiedListing(id) {
            openedListing = item
        } else {
            missingOrder = true
        }
    }
    @State private var pendingLink:String?
    @State private var verifying=false
    @State private var verifiedID:String?
    private func checkLink(){
        guard signedIn,market.me.active,!splash,let pendingLink else{return}
        verifiedID=InvoiceService.verify(market,pendingLink)?.id
        self.pendingLink=nil;verifying=true
    }
    @State private var splash = true
    @State private var signedIn = AccountRoot.testing && ProcessInfo.processInfo.arguments.contains("-HafiSeedTest")
    var body: some View {
        Group {
            if loadFailed {
                ScrollView {
                    ContentUnavailableView {
                        Label("Could not load Hafi",systemImage:"externaldrive.badge.exclamationmark")
                    } description:{Text("Your saved data has been left in place.")}
                    actions:{Button("Try again"){load()}}
                }
            } else if splash {
                Splash().task {
                    load()
                    guard !loadFailed else{return}
                    try? await Task.sleep(for:.milliseconds(Self.testing ? 120 : 1750))
                    withAnimation(.easeOut(duration:0.33)){splash=false}
                }
            } else if signedIn && market.me.erased==true {
                Text("Account deleted").onAppear{signedIn=false}
            } else if signedIn && !market.me.active {
                GraceView(market:$market,logout:{signedIn=false})
            } else if signedIn {
                HafiView(market:$market,desk:$market.desk,logout:{signedIn=false})
            } else {
                AccountPage(market:$market,signedIn:$signedIn)
            }
        }.tint(.hafi)
        .preferredColorScheme(market.me.account.theme==0 ? nil:market.me.account.theme==1 ? .light:.dark)
        .onOpenURL{url in pendingLink=url.absoluteString;checkLink()}
        .onChange(of:signedIn){_,signed in
            if signed,!Self.testing,let data=try? JSONEncoder().encode(market){UserDefaults.standard.set(data,forKey:"market.v1")}
            checkLink();openAlert()
        }
        .onChange(of:splash){_,_ in checkLink();openAlert()}
        .onChange(of:alerts.pending){_,_ in openAlert()}
        .sheet(item:$openedOrder){route in OrderSheet(market:$market,flow:route.flow)}
            .sheet(item: $openedListing) { OwnerListingEditor(market: $market, listing: $0) }
        .alert("Order unavailable for this account",isPresented:$missingOrder){Button("OK",role:.cancel){}}
        .sheet(isPresented:$verifying){
            NavigationStack{
                Group{
                    if let id=verifiedID {
                        DocumentView(market:$market,id:id).safeAreaInset(edge:.top){
                            Label("Found in your local records",systemImage:"checkmark.seal.fill").foregroundStyle(Color.hafi).padding(8)
                        }
                    }else{ContentUnavailableView("Document unavailable",systemImage:"lock.doc",description:Text("No matching issued document for this account on this device."))}
                }.toolbar{Button("Done"){verifying=false}}
            }
        }
        .task(id:splash) {
            guard !splash,!loadFailed else{return}
            while !Task.isCancelled {
                MediaService.remove(AccountService.purge(&market))
                OrderService.reconcile(&market)
                do{try await Task.sleep(for:.seconds(20))}catch{return}
            }
        }
        .onChange(of:market) { previous,value in
            guard !loadFailed,!splash else{return}
            if previous.me.erased != true && value.me.erased != true && previous.current==value.current &&
                (previous.me.shops != value.me.shops || previous.shop.avatar != value.shop.avatar || previous.me.account.banner != value.me.account.banner) {
                MediaService.remove(Array(MediaService.files(previous).subtracting(MediaService.files(value))))
            }
            if signedIn && previous.current==value.current && value.orderNotices.count>previous.orderNotices.count {
                let fresh=value.orderNotices.prefix(value.orderNotices.count-previous.orderNotices.count)
                if value.me.notifications {DeviceAlerts.send(fresh.filter{$0.user==value.current})}
            }
            if !Self.testing,let data=try? JSONEncoder().encode(value){UserDefaults.standard.set(data,forKey:"market.v1")}
        }
    }
}

struct Splash:View {
    @State private var reveal=false
    @Environment(\.accessibilityReduceMotion) var reduced
    var body: some View {
        ZStack {
            LinearGradient(colors:[Color(red:0.03,green:0.37,blue:0.31),Color(red:0,green:0.16,blue:0.16)],startPoint:.topLeading,endPoint:.bottomTrailing).ignoresSafeArea()
            VStack(spacing:22) {
                ZStack {
                    ForEach(0..<3,id:\.self){i in
                        Circle().stroke(Color.mint.opacity(0.55),lineWidth:1.6).frame(width:90,height:90)
                            .scaleEffect(reveal ? 3.2:0.4).opacity(reveal ? 0:1)
                            .animation(reduced ? nil:.easeOut(duration:1.25).delay(Double(i)*0.17),value:reveal)
                    }
                    Image(systemName:"location.north.fill").font(.system(size:48)).rotationEffect(.degrees(reveal ? 43 : -135))
                        .foregroundStyle(Color(red:0,green:0.3,blue:0.25)).frame(width:96,height:96)
                        .background(Color(red:0.86,green:0.98,blue:0.53),in:Circle())
                        .scaleEffect(reveal ? 1 : 0.2).animation(reduced ? nil:.spring(duration:0.85,bounce:0.32),value:reveal)
                }
                Text("hafi").font(.system(size:52,weight:.heavy,design:.rounded)).foregroundStyle(.white)
                    .opacity(reveal ? 1:0).offset(y:reveal ? 0:16).animation(reduced ? nil:.easeOut(duration:0.48).delay(0.34),value:reveal)
            }
        }.onAppear{reveal=true}
    }
}

struct AccountPage:View {
    @Binding var market:Market
    @Binding var signedIn:Bool
    @State private var forgot=false
    @State private var signup=false
    @State private var step=0
    @State private var login=""
    @State private var password=""
    @State private var code=""
    @State private var first=""
    @State private var middle=""
    @State private var last=""
    @State private var error=""
    @State private var social=false
    @FocusState private var focused:Bool
    private var identity:String { Market.identity(login) }
    private func token()->String {
        let key=AccountService.lookup(market,identity).map{market.members[$0].identity} ?? identity
        return AccountService.derive(password,key)
    }
    private func submit(){
        focused=false;error=""
        if !signup {
            guard !password.isEmpty,market.login(identity,token()) else{error="Check your email or phone and password.";return}
            signedIn=true
        } else if step==0 {
            guard Market.phoneOK(identity),!password.isEmpty else{error="Enter a phone number with 7–15 digits and a password.";return}
            guard AccountService.lookup(market,identity)==nil else{error="This number is registered. Sign in instead.";return}
            step=1
        } else if step==1 {
            guard code==Market.otp else{error="Use the six-digit demo code.";return}
            step=2
        } else {
            guard market.register(identity,token(),[first,middle,last]) else {error="Enter your first and last names.";return}
            signedIn=true
        }
    }
    var body:some View {
        ScrollView {
            VStack(spacing:0) {
                ZStack {
                    Lakeshore()
                    HStack(spacing:10) {
                        Image(systemName:"location.north.fill").rotationEffect(.degrees(43)).foregroundStyle(Color(red:0.02,green:0.3,blue:0.26)).font(.title).frame(width:52,height:52).background(Color(red:0.86,green:0.98,blue:0.53),in:Circle())
                        Text("hafi").font(.system(size:46,weight:.heavy,design:.rounded))
                    }.offset(x:-38).accessibilityElement(children:.combine)
                }.frame(height:232)
                VStack(alignment:.leading,spacing:17) {
                    if step==0 {
                        Picker("Account",selection:$signup){Text("Sign In").tag(false);Text("Sign Up").tag(true)}
                            .pickerStyle(.segmented).onChange(of:signup){_,_ in error="";login="";password="";code=""}
                        Text(signup ? "Create your account" : "Welcome back").font(.title.bold())
                    } else {
                        Button {step-=1;error=""} label:{Label("Back",systemImage:"chevron.left")}
                        Text(step==1 ? "Verify your phone":"Your name").font(.title.bold())
                    }
                    VStack(spacing:0) {
                        if step==0 {
                            HStack {Image(systemName:signup ? "phone":"at");TextField(signup ? "Phone number":"Email or phone",text:$login)
                                .keyboardType(signup ? .phonePad:.emailAddress).textContentType(AccountRoot.testing ? .oneTimeCode:.username).textInputAutocapitalization(.never).autocorrectionDisabled()}
                            .frame(minHeight:54)
                            Divider()
                            HStack {Image(systemName:"lock");SecureField("Password",text:$password).textContentType(AccountRoot.testing ? .oneTimeCode:(signup ? .newPassword:.password))}.frame(minHeight:54)
                        } else if step==1 {
                            TextField("Six-digit code",text:$code).keyboardType(.numberPad).textContentType(.oneTimeCode).font(.title2.monospacedDigit()).frame(minHeight:60)
                        } else {
                            TextField("First name",text:$first).textContentType(.givenName).frame(minHeight:52)
                            Divider()
                            TextField("Middle name (optional)",text:$middle).textContentType(.middleName).frame(minHeight:52)
                            Divider()
                            TextField("Last name",text:$last).textContentType(.familyName).frame(minHeight:52)
                        }
                    }.onSubmit(submit).padding(.horizontal,17)
                        .background(Color(uiColor:.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:21))
                    if step==1 { Text("Demo code for \(login)  ·  \(Market.otp)\nNo SMS is sent.").font(.subheadline).foregroundStyle(.secondary) }
                    if !error.isEmpty {Text(error).foregroundStyle(.red).font(.footnote)}
                    PrimaryAction(title:step==0 ? (signup ? "Sign Up":"Sign In") : step==1 ? "Verify code":"Continue",icon:step==1 ? "checkmark.shield":"arrow.right",perform:submit)
                        .accessibilityIdentifier(step==0 ? (signup ? "createAccount":"loginAccount") : (step==1 ? "Verify code":"Continue"))
                    if step==0 {
                        if !signup {Button("Forgot password?"){forgot=true}.sheet(isPresented:$forgot){
                            NavigationStack{CredentialsView(market:$market,reset:true,external:true).toolbar{Button("Close"){forgot=false}}}
                        }}
                        HStack{Rectangle().frame(height:0.5);Text("or").fixedSize();Rectangle().frame(height:0.5)}.foregroundStyle(.tertiary)
                        Button {social=true} label:{HStack {Text("G").font(.title3.bold()).foregroundStyle(.blue).accessibilityHidden(true);Text("Sign in with Google")}.frame(maxWidth:.infinity,minHeight:50).background(Color(uiColor:.secondarySystemGroupedBackground),in:Capsule())}.buttonStyle(.plain)
                        Button {social=true} label:{Label("Sign in with Apple",systemImage:"apple.logo").frame(maxWidth:.infinity,minHeight:50).foregroundStyle(Color(uiColor:.systemBackground)).background(Color.primary,in:Capsule())}.buttonStyle(.plain)
                        Text("Local demo · Use test credentials only").font(.caption).foregroundStyle(.secondary).frame(maxWidth:.infinity)
                    }
                }.padding(22)
            }
        }.id(step).ignoresSafeArea(edges:.top).background(Color(uiColor:.systemGroupedBackground))
        .scrollDismissesKeyboard(.interactively)
        .alert("Coming soon",isPresented:$social){Button("OK",role:.cancel){}}message:{Text("Social sign-in isn’t connected in this preview.")}
    }
}
