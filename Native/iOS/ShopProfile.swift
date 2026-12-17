import SwiftUI
@testable import HafiLegacy

struct WeeklySchedule:View {
    @Binding var days:[Int]
    var body:some View {
        ForEach(0..<7,id:\.self){i in
            Toggle(["Monday","Tuesday","Wednesday","Thursday","Friday","Saturday","Sunday"][i],isOn:Binding(get:{days.contains(i)},set:{on in
                days.removeAll{$0==i};if on{days.append(i);days.sort()}
            }))
        }
    }
}

struct ShopLinks:View {
    @Binding var market:Market
    var body:some View {
        ForEach(WalletService.shops(market),id:\.id){branch in
            let d=ShopService.get(market,market.current,branch.id)
            NavigationLink {ShopEditor(market:$market,key:branch.id,details:d)} label:{
                HStack {
                    Portrait(photo:d.logo,initials:String(branch.name.prefix(1)))
                    VStack(alignment:.leading){
                        Text(branch.name).bold()
                        Text(d.completeness).font(.footnote).foregroundStyle(.secondary)
                        ProgressView(value:Double(ProfileConfig.required.count-d.missing.count),total:Double(ProfileConfig.required.count))
                    }
                }.padding(.vertical,5)
            }
        }
    }
}
struct ShopEditor:View {
    @Binding var market:Market
    let key:String
    @State var details:ShopDetails
    @State private var holder=""
    @State private var number=""
    @State private var proof=""
    @State private var network=0
    @State private var notice=""
    @State private var payout=false
    private func fields(_ section:Int)->some View {
        ForEach(ShopDetails.fields[section],id:\.0){key,title in
            VStack(alignment:.leading){
                Text(title).font(.caption).foregroundStyle(.secondary)
                TextField(title,text:Binding(get:{details.field(key)},set:{details.edit(key,$0)}),axis:.vertical).accessibilityIdentifier("shop."+key)
            }
        }
    }
    private func save(_ paying:Bool){
        var d=details
        if paying{d.network=network;d.holder=holder.trimmingCharacters(in:.whitespacesAndNewlines)}
        let hash=paying ? AccountService.derive(proof,market.me.identity):""
        proof=""
        if let error=ShopService.save(&market,key:key,details:d,number:paying ? number:"",proof:hash){notice=error;return}
        details=ShopService.get(market,market.current,key)
        number="";payout=false;notice="Shop profile saved."
    }
    var body:some View {
        Form {
            Section {
                ProfileHeader(banner:details.banner,photo:details.logo,initials:String(details["name"].prefix(1)))
                Text(details.completeness).font(.subheadline.bold()).foregroundStyle(Color.hafi)
                ImageEditor(title:"Shop logo",photo:$details.logo)
                ImageEditor(title:"Shop banner",photo:$details.banner,wide:true)
                NavigationLink("Public shop page"){ShopReviews(market:$market,seller:market.current,key:key)}
            } footer:{Text("The public page shows the last saved version. Save incomplete shops as temporarily closed.")}
            Section(ShopDetails.sections[0]){
                LabeledContent("Shop code",value:ShopService.code(market,market.current,key))
                fields(0)
                DisclosureGroup("Languages spoken"){
                    ForEach(0..<4,id:\.self){i in Toggle(ProfileConfig.languages[i],isOn:Binding(get:{details.languages.contains(i)},set:{_ in details.toggle("lang",i)}))}
                }
            }
            Section(ShopDetails.sections[1]){fields(1)}
            Section(ShopDetails.sections[2]){
                DisclosureGroup("Working calendar"){
                    WorkCalendar(provider:calendar,busy:market.blockedHours(market.current))
                    WeeklySchedule(days:$details.days)
                }
                ForEach(0..<3,id:\.self){i in
                    let method=Delivery.allCases[i]
                    Toggle(method.rawValue,isOn:Binding(get:{details.delivery.contains(method)},set:{_ in details.toggle("delivery",i)}))
                }
                fields(2)
            }
            BillingSettings(details:$details)
            Section {
                LabeledContent("Mobile money",value:details.payout)
                if !details.lastFour.isEmpty {Text(details.holder)}
                DisclosureGroup("Set or change payout",isExpanded:$payout){
                    Picker("Network",selection:$network){ForEach(0..<ShopService.networks.count,id:\.self){Text(ShopService.networks[$0]).tag($0)}}
                    TextField("Account holder",text:$holder)
                    Text("Use "+market.me.fullName+" or "+details["name"]).font(.footnote)
                    SecureField("Mobile money number",text:$number).keyboardType(.phonePad)
                    if !details.lastFour.isEmpty {SecretField(title:"Current password",value:$proof)}
                    Button("Save profile and payout"){save(true)}
                }
            } header:{Text(ShopDetails.sections[4])} footer:{Text("Bank payouts coming soon. Only the last four digits are retained in this demo.")}
            Section(ShopDetails.sections[5]){
                Text(details.badges(market.me.account))
                Picker("Shop status",selection:$details.status){ForEach(0..<3,id:\.self){Text(ShopService.statuses[$0]).tag($0)}}
            }
            Section(ShopDetails.sections[6]){
                if details.audit.isEmpty {Text("No changes yet").foregroundStyle(.secondary)}
                ForEach(details.audit.indices,id:\.self){Text(details.audit[$0])}
            }
        }.navigationTitle("Shop Profile").navigationBarTitleDisplayMode(.inline)
        .onAppear{network=details.network;holder=details.holder.isEmpty ? market.me.fullName:details.holder}
        .toolbar{Button("Save"){save(payout && (!number.isEmpty || (!details.lastFour.isEmpty && (holder != details.holder || network != details.network))))}}
        .alert(notice,isPresented:Binding(get:{!notice.isEmpty},set:{if !$0{notice=""}})){Button("OK"){}}
    }
    private var calendar:Provider {var p=market.shop;p.days=details.days;return p}
}
