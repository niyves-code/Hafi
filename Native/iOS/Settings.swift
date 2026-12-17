import SwiftUI
import CommonCrypto
import AVFoundation
import Photos
import CoreLocation
import UserNotifications
@testable import HafiLegacy

extension AccountService {
    static func derive(_ password:String,_ identity:String)->String {
        guard !password.isEmpty else{return ""}
        let salt=Array(("hafi:"+identity).utf8)
        var result=[UInt8](repeating:0,count:32)
        let status=CCKeyDerivationPBKDF(CCPBKDFAlgorithm(kCCPBKDF2),password,password.utf8.count,salt,salt.count,CCPseudoRandomAlgorithm(kCCPRFHmacAlgSHA256),120000,&result,32)
        return status==kCCSuccess ? Data(result).base64EncodedString():""
    }
}
struct SecretField:View {
    let title:String
    @Binding var value:String
    @State private var visible=false
    var body:some View {
        HStack{
            Group {
                if visible{TextField(title,text:$value)}
                else {SecureField(title,text:$value)}
            }.textInputAutocapitalization(.never).autocorrectionDisabled().textContentType(.oneTimeCode)
            Button {visible.toggle()} label:{Image(systemName:visible ? "eye.slash":"eye")}.buttonStyle(.borderless).accessibilityLabel((visible ? "Hide ":"Show ")+title)
        }
    }
}

struct CredentialsView:View {
    @Binding var market:Market
    var reset=false,external=false
    @State private var current=""
    @State private var newValue=""
    @State private var confirm=""
    @State private var code=""
    @State private var phone=""
    @State private var error=""
    @State private var sent=false
    @State private var success=false
    @Environment(\.dismiss) private var dismiss
    private func submit(){
        let id=reset ? AccountService.lookup(market,phone):market.current
        guard let id else{error="Check your phone number.";return}
        let salt=market.members[id].identity
        let next=AccountService.derive(newValue,salt),matching=confirm==newValue ? next:""
        let valid=AccountService.rules(newValue,old:current).allSatisfy{$0}
        if reset {
            error=AccountService.reset(&market,phone:phone,otp:code,new:next,confirm:matching,valid:valid) ?? ""
        }else{
            error=AccountService.change(&market,current:AccountService.derive(current,salt),new:next,confirm:matching,valid:valid) ?? ""
        }
        if error.isEmpty {current="";newValue="";confirm="";code="";success=true}
    }
    var body:some View {
        Form {
            if reset {
                Section("Verify your phone"){
                    TextField("Phone number",text:$phone).keyboardType(.phonePad).disabled(sent || !external)
                    if !sent {
                        Button("Send code"){
                            if let i=AccountService.lookup(market,phone),market.members[i].account.verified,market.members[i].account.phone==Market.identity(phone){sent=true;error=""}
                            else{error="Use your verified phone number."}
                        }
                    }else{
                        Text("Demo code · "+Market.otp)
                        TextField("Verification code",text:$code).keyboardType(.numberPad)
                    }
                }
            }else{
                Section{
                    SecretField(title:"Current password",value:$current)
                    NavigationLink("Forgot password?"){CredentialsView(market:$market,reset:true)}
                }
            }
            if !reset || sent {
                Section{
                    SecretField(title:"New password",value:$newValue)
                    SecretField(title:"Confirm new password",value:$confirm)
                }
                Section("Password rules"){
                    let rules=AccountService.rules(newValue,old:current)
                    let titles=["At least \(ProfileConfig.minimumPassword) characters","One letter","One number","Different from current password"]
                    ForEach(0..<(reset ? 3:4),id:\.self){i in
                        Label(titles[i],systemImage:rules[i] ? "checkmark.circle.fill":"circle").foregroundStyle(rules[i] ? Color.hafi:Color.secondary)
                    }
                }
                Button("Save password",action:submit)
            }
            if !error.isEmpty {Text(error).foregroundStyle(.red)}
        }.scrollDismissesKeyboard(.immediately).navigationTitle(reset ? "Reset password":"Change password").navigationBarTitleDisplayMode(.inline)
        .onAppear{if reset && !external{phone=market.me.account.phone}}
        .alert("Password changed",isPresented:$success){Button("Done"){dismiss()}} message:{Text("Other devices signed out · Simulation")}
    }
}
struct ContactEdit:View {
    @Binding var market:Market
    var phone:Bool
    @State var value:String
    @State private var sent=false
    @State private var otp=""
    @State private var error=""
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        Form {
            TextField(phone ? "New phone number":"Email (optional)",text:$value).keyboardType(phone ? .phonePad:.emailAddress).textInputAutocapitalization(.never).disabled(sent)
            if sent {
                Text("Demo code for "+value+" · "+Market.otp)
                TextField("Verification code",text:$otp).keyboardType(.numberPad)
            }
            if !error.isEmpty {Text(error).foregroundStyle(.red)}
            Button(phone && !sent ? "Send code":"Confirm"){
                if phone && !sent {
                    guard Market.phoneOK(Market.identity(value)) else{error="Enter a valid phone number.";return}
                    error="";sent=true;return
                }
                error=(phone ? AccountService.setPhone(&market,value,otp:otp):AccountService.setEmail(&market,value)) ?? ""
                if error.isEmpty{dismiss()}
            }
        }.navigationTitle(phone ? "Phone number":"Email")
    }
}
struct DeletionView:View {
    @Binding var market:Market
    @Environment(\.dismiss) private var dismiss
    @State private var step=0
    @State private var reason=0
    @State private var other=""
    @State private var word=""
    @State private var password=""
    @State private var error=""
    @State private var confirm=false
    var body:some View {
        Form {
            if step==0 {
                Image(systemName:"exclamationmark.triangle.fill").font(.largeTitle).foregroundStyle(.red)
                Text("Delete your Hafi account?").font(.title.bold())
                Text("Your profile and shops will be hidden immediately. After \(ProfileConfig.graceDays) days your profile, shops, listings, favorites, chats and Asks will be permanently deleted. This cannot be undone.")
                Text("Invoices and payment records will be anonymized and retained for the period required by tax law.")
                Button("Cancel"){dismiss()}.buttonStyle(.borderedProminent).controlSize(.large)
                Button("Proceed",role:.destructive){step=1}
            }else if step==1 {
                let blockers=AccountService.blockers(market)
                if blockers.isEmpty {
                    Label("No outstanding activity",systemImage:"checkmark.circle")
                    Button("Continue"){step=2}
                }else{
                    Section("Resolve these before continuing"){
                        ForEach(blockers.indices,id:\.self){i in
                            OrderLink(market:$market,title:blockers[i].0,icon:"arrow.up.right.circle",route:blockers[i].1)
                        }
                    }
                }
                Button("Cancel"){dismiss()}
            }else{
                Picker("Reason (optional)",selection:$reason){
                    ForEach(ProfileConfig.reasons.indices,id:\.self){i in Text(ProfileConfig.reasons[i]).tag(i)}
                }
                if reason==ProfileConfig.reasons.count-1 {TextField("Other reason",text:$other)}
                TextField("Type DELETE",text:$word).textInputAutocapitalization(.characters).autocorrectionDisabled()
                SecretField(title:"Current password",value:$password)
                if !error.isEmpty{Text(error).foregroundStyle(.red)}
                Button("Delete account",role:.destructive){
                    guard word=="DELETE",!password.isEmpty else{error="Type DELETE and enter your password.";return}
                    guard AccountService.derive(password,market.me.identity)==market.me.verifier else{error="Current password is incorrect.";return}
                    confirm=true
                }
                Button("Cancel"){dismiss()}
            }
        }.scrollDismissesKeyboard(.immediately).navigationTitle("Delete account").navigationBarTitleDisplayMode(.inline)
        .alert(ProfileConfig.deletionPrompt,isPresented:$confirm){
            Button("Cancel",role:.cancel){}
            Button("Yes, delete my account",role:.destructive){
                let proof=AccountService.derive(password,market.me.identity)
                password=""
                error=AccountService.deactivate(&market,word:word,proof:proof,otp:"",reason:reason==4 ? other:ProfileConfig.reasons[reason]) ?? ""
                if let date=market.me.account.deleteOn,!AccountRoot.testing {
                    let body=UNMutableNotificationContent()
                    body.title="Account deactivated";body.body="Deletion scheduled for "+Days.text(date)
                    UNUserNotificationCenter.current().add(UNNotificationRequest(identifier:"deactivation",content:body,trigger:nil))
                }
            }
        }
    }
}
struct GraceView:View {
    @Binding var market:Market
    let logout:()->Void
    var body:some View {
        ScrollView {
            VStack(spacing:22){
                Image(systemName:"person.crop.circle.badge.clock").font(.largeTitle)
                Text("Account deactivated").font(.title.bold())
                Text("Your shops are hidden. Permanent deletion is scheduled for "+Days.text(market.me.account.deleteOn ?? Days.today)+".")
                Button("Restore my account"){_=AccountService.restore(&market)}.buttonStyle(.borderedProminent)
                Button("Sign Out",action:logout)
            }.padding(32)
        }
    }
}
struct SupportPage:View {
    @Binding var market:Market
    let title:String
    @State private var value=""
    @State private var saved=false
    var body:some View {
        Form {
            Text("For order issues, open My Orders and select Report a problem. For account help, describe the issue here. Never include passwords or payment details.")
            TextField("Message",text:$value,axis:.vertical).lineLimit(4...10)
            Button("Save support request"){market.me.account.reports.append(title+" · "+value);saved=true;value=""}.disabled(value.isEmpty)
            Text(saved ? "Saved locally. Support delivery is coming soon.":"Local demo · No message will be sent.").font(.footnote)
        }.navigationTitle(title)
    }
}
struct SettingsView:View {
    @Binding var market:Market
    let logout:()->Void
    @Environment(\.scenePhase) private var scene
    @State private var statuses=[String]()
    @State private var confirm=false
    func refresh(){
        let loc=CLLocationManager().authorizationStatus
        func av(_ type:AVMediaType)->String{
            switch AVCaptureDevice.authorizationStatus(for:type){
            case .authorized:return "Allowed"
            case .notDetermined:return "Not requested"
            default:return "Denied or restricted"
            }
        }
        let p=PHPhotoLibrary.authorizationStatus(for:.readWrite)
        statuses=[loc == .notDetermined ? "Not requested":loc == .authorizedAlways || loc == .authorizedWhenInUse ? "Allowed":"Denied or restricted",
            av(.audio),av(.video),p == .authorized ? "Allowed":p == .limited ? "Limited":p == .notDetermined ? "System picker":"Denied or restricted"]
    }
    var body:some View {
        Form {
            Section("Account"){
                NavigationLink("Edit profile"){ProfileEditor(market:$market)}
                NavigationLink{ContactEdit(market:$market,phone:true,value:"")} label:{LabeledContent("Phone number",value:market.me.account.phone)}
                NavigationLink{ContactEdit(market:$market,phone:false,value:market.me.account.email)} label:{LabeledContent("Email",value:market.me.account.email.isEmpty ? "Optional":market.me.account.email)}
            }
            Section("Security"){
                NavigationLink("Change password"){CredentialsView(market:$market)}
                Button("Sign out of all devices"){confirm=true}
            }
            Section("Preferences"){
                Picker("Language",selection:Binding(get:{market.me.account.language},set:{AccountService.language(&market,$0)})){
                    ForEach(ProfileConfig.languages.indices,id:\.self){Text(ProfileConfig.languages[$0]).tag($0)}
                }
                Picker("Theme",selection:$market.me.account.theme){
                    ForEach(ProfileConfig.themes.indices,id:\.self){Text(ProfileConfig.themes[$0]).tag($0)}
                }
                Picker("Pickup area",selection:$market.desk.area){
                    ForEach(market.desk.zones.indices,id:\.self){Text(market.desk.zones[$0]).tag($0)}
                }
            }
            Section("Notifications"){
                Toggle("In-app notifications",isOn:$market.me.notifications)
                ForEach(ProfileConfig.notifications.indices,id:\.self){i in Toggle(ProfileConfig.notifications[i],isOn:$market.me.account.alerts[i])}
            }
            Section("Privacy"){
                ForEach(statuses.indices,id:\.self){i in
                    Button{UIApplication.shared.open(URL(string:UIApplication.openSettingsURLString)!)} label:{
                        LabeledContent(ProfileConfig.permissions[i],value:statuses[i]+" ↗")
                    }.accessibilityHint("Open system settings")
                }
            }
            Section("Support"){
                ForEach(["Help / Contact support","Report a problem"],id:\.self){title in NavigationLink(title){SupportPage(market:$market,title:title)}}
            }
            Section("Legal"){
                ForEach(["Terms of Service","Privacy Policy"],id:\.self){title in NavigationLink(title){Text("Coming soon").navigationTitle(title)}}
            }
            Section("About"){LabeledContent("App version",value:Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? "1.0")}
            Section {NavigationLink{DeletionView(market:$market)}label:{Label("Delete account",systemImage:"trash").foregroundStyle(.red)}}header:{Text("Danger zone").foregroundStyle(.red)}
        }.navigationTitle("Settings").onAppear(perform:refresh).onChange(of:scene){_,s in if s == .active{refresh()}}
        .alert("Sign out of all devices?",isPresented:$confirm){
            Button("Cancel",role:.cancel){}
            Button("Sign Out",role:.destructive){market.me.account.sessionGeneration+=1;logout()}
        } message:{Text("Other sessions are simulated in this demo.")}
    }
}
