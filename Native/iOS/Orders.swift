import SwiftUI
import UserNotifications
@testable import HafiLegacy

struct OrderRoute:Identifiable {
    let id=UUID()
    var flow:OrderFlow
    init(_ flow:OrderFlow){self.flow=flow}
    init(_ m:Market,_ order:Trade){
        flow=OrderFlow();flow.show(m,order)
    }
}

struct OrderLink:View {
    @Binding var market:Market
    let title:String,icon:String,route:String
    @State private var open=false
    var body:some View {
        Button{open=true} label:{
            Label(title,systemImage:icon)
            Spacer()
            Image(systemName:"chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
        }.sheet(isPresented:$open){OrderSheet(market:$market,flow:OrderFlow(route))}
    }
}

struct OrderSheet:View {
    @Binding var market:Market
    @State var flow:OrderFlow
    @Environment(\.dismiss) private var dismiss
    @State private var destination=""
    @State private var presenting=false
    @State private var confirmation=""
    @State private var confirmAction=""
    @State private var confirm=false
    var body:some View {
        NavigationStack{
            let blocks=flow.blocks(market)
            List {
                ForEach(blocks.indices,id:\.self){i in
                    content(blocks[i])
                }
            }
            .id(flow.page)
            .simultaneousGesture(DragGesture(minimumDistance:24).onEnded { value in
                guard flow.back,!presenting,value.startLocation.x<24,value.translation.width>80,
                      value.translation.width>abs(value.translation.height)*2 else{return}
                perform("o.back")
            })
            .marketList($market)
            .alert(flow.page.hasPrefix("wallet") ? "Seller Wallet":"Check this order",isPresented:Binding(get:{!flow.failure.isEmpty && flow.page != "failed"},set:{if !$0{flow.failure=""}})){
                Button("OK",role:.cancel){}
            }message:{Text(flow.failure)}
            .navigationTitle(flow.page=="detail" ? "Order details":flow.page.hasPrefix("wallet") ? "Seller Wallet":"")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar{
                if flow.back {
                    ToolbarItem(placement:.cancellationAction){
                        Button("Back",systemImage:"chevron.left"){perform("o.back")}
                    }
                }
                ToolbarItem(placement:.confirmationAction){Button("Done"){dismiss()}.disabled(flow.page=="processing")}
            }
            .navigationDestination(isPresented:$presenting){
                if let o=flow.order(market){
                    switch destination {
                    case "o.chat":RoomView(market:$market,id:o.thread)
                    case "o.rate":
                        if let record=market.purchases.first(where:{$0.id==o.id}) {RatingForm(market:$market,order:record)}
                    default:
                        if let id=destination=="o.credit" ? o.credit:o.bill {DocumentView(market:$market,id:id)}
                    }
                }
            }
            .confirmationDialog(confirmation,isPresented:$confirm,titleVisibility:.visible){
                Button(confirmation){flow.update(&market,confirmAction)}
            }
        }
        .interactiveDismissDisabled(flow.page=="processing")
        .task(id:flow.page){
            guard flow.page=="processing" else{return}
            do {try await Task.sleep(for:.milliseconds(900))}catch{return}
            perform("o.result")
        }
    }
    func perform(_ action:String,_ index:Int=0,_ title:String=""){
        if ["o.chat","o.rate","o.bill","o.credit"].contains(action) {
            destination=action;presenting=true
        } else if ["o.cash","o.approve","o.confirm","o.cancel","o.decline","o.dispute"].contains(action) {
            confirmAction=action;confirmation=title;confirm=true
        } else {flow.update(&market,action,index)}
    }
    @ViewBuilder func content(_ b:Block)->some View {
        switch b.kind {
        case "balance":
            VStack(alignment:.leading,spacing:8){
                Label("Net balance",systemImage:"wallet.bifold.fill").font(.headline)
                Text(b.title).font(.largeTitle.bold()).monospacedDigit().minimumScaleFactor(0.75)
                Text(b.detail).font(.subheadline).foregroundStyle(.white.opacity(0.86))
            }.padding(.vertical,10).foregroundStyle(.white)
                .listRowBackground(LinearGradient(colors:[Color(red:0.07,green:0.34,blue:0.28),Color(red:0.03,green:0.21,blue:0.19)],startPoint:.topLeading,endPoint:.bottomTrailing))
                .accessibilityElement(children:.combine)
        case "metric":
            LabeledContent(b.title,value:b.detail).monospacedDigit()
        case "disabled":
            Button(b.title){}.disabled(true)
        case "hero":
            VStack(alignment:.leading,spacing:6){
                if flow.page=="processing" {ProgressView().controlSize(.large)}
                if flow.page=="success" {Image(systemName:"checkmark.circle.fill").font(.largeTitle).foregroundStyle(Color.hafi)}
                Text(b.title).font(.largeTitle.bold()).tracking(-1).accessibilityAddTraits(.isHeader)
                Text(b.detail).font(.subheadline).foregroundStyle(.secondary)
            }.padding(.vertical,6).listRowBackground(Color.clear).listRowSeparator(.hidden)
        case "choice":
            Picker(b.title,selection:Binding(get:{b.index},set:{perform(b.action,$0)})){
                ForEach(b.items.indices,id:\.self){i in Text(b.items[i]).tag(i)}
            }.modifier(QueuePickerStyle()).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
        case "period":
            Picker(b.title,selection:Binding(get:{b.index},set:{perform(b.action,$0)})){
                ForEach(b.items.indices,id:\.self){i in Text(b.items[i]).tag(i)}
            }.pickerStyle(.navigationLink)
        case "row":
            Button{perform(b.action,b.index)} label:{
                HStack(spacing:12){
                    Image(systemName:b.action=="o.walletLog" ? "list.bullet.rectangle" :
                          b.action=="o.walletStatement" ? "doc.text" :
                          flow.role=="rider" ? "bicycle":"shippingbox.fill")
                        .frame(width:38,height:38).foregroundStyle(Color.hafi).background(Color.hafi.opacity(0.1),in:Circle())
                    VStack(alignment:.leading,spacing:4){
                        Text(b.title).font(.headline)
                        Text(b.detail).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
                    }
                    Spacer()
                    Image(systemName:"chevron.right").font(.caption.bold()).foregroundStyle(.tertiary)
                }.padding(.vertical,6).contentShape(Rectangle())
            }.buttonStyle(.plain)
        case "card":
            VStack(alignment:.leading,spacing:5){
                Text(b.title).font(.headline)
                Text(b.detail).font(.subheadline).foregroundStyle(.secondary).textSelection(.enabled)
            }.padding(.vertical,4)
        case "event":
            HStack(spacing:12){
                Image(systemName:"checkmark.circle.fill").foregroundStyle(Color.hafi)
                VStack(alignment:.leading,spacing:3){
                    Text(b.title).font(.subheadline.bold())
                    Text(b.detail).font(.caption).foregroundStyle(.secondary)
                }
            }.listRowSeparator(.hidden)
        case "field":
            VStack(alignment:.leading){
                Text(b.title).font(.caption).foregroundStyle(.secondary)
                TextField(b.title,text:Binding(get:{flow.fields[b.action] ?? b.detail},set:{flow.fields[b.action]=$0}),axis:.vertical)
                    .keyboardType(b.action=="walletPhone" ? .phonePad:b.action.hasSuffix("Fee") ? .numberPad:.default)
            }
        case "quantity":
            if b.action=="o.units" {
                Stepper(b.title+" "+b.detail,onIncrement:{perform("o.units",1)},onDecrement:{perform("o.units",-1)})
            }else {Stepper("\(b.title) × \(b.detail)",onIncrement:{perform("o.more",b.index)},onDecrement:{perform("o.less",b.index)})}
        case "tools":Pictures(photos:$flow.photos)
        case "photos":
            if b.action.isEmpty,let order=flow.order(market){
                ScrollView(.horizontal){HStack{ForEach(order.photos,id:\.file){photo in Thumbnail(p:photo)}}}
            }
        case "button":
            Button{perform(b.action,b.index,b.title)} label:{Text(b.title).frame(maxWidth:.infinity).fontWeight(.semibold)}
                .buttonStyle(.borderedProminent).controlSize(.large).listRowBackground(Color.clear)
        case "link":
            Button(b.title){perform(b.action,b.index,b.title)}
                .foregroundStyle(["o.remove","o.cancel","o.decline","o.refuse"].contains(b.action) ? Color.red:Color.hafi)
        default:
            Text(b.title).font(.footnote).foregroundStyle(b.kind=="error" ? Color.red:Color.secondary)
        }
    }
}

final class DeviceAlerts:NSObject,UNUserNotificationCenterDelegate,ObservableObject {
    static let shared=DeviceAlerts()
    @Published var pending:String?
    static func install(){UNUserNotificationCenter.current().delegate=shared}
    func userNotificationCenter(_ center:UNUserNotificationCenter,didReceive response:UNNotificationResponse,withCompletionHandler completionHandler:@escaping ()->Void){
        let id=response.notification.request.identifier
        if id=="deactivation"{completionHandler();return}
        DispatchQueue.main.async {self.pending=id;completionHandler()}
    }
    static func enable(){
        UNUserNotificationCenter.current().requestAuthorization(options:[.alert,.sound]){_,_ in}
    }
    static func send(_ notices:[OrderNotice]){
        guard !AccountRoot.testing else{return}
        for n in notices {
            let body=UNMutableNotificationContent()
            body.title = n.kind == nil ? "Hafi · Order update" : "Hafi · Stock"
            body.body = n.message
            body.sound = .default
            UNUserNotificationCenter.current().add(UNNotificationRequest(identifier:n.id,content:body,trigger:nil))
        }
    }
}

struct QueuePickerStyle:ViewModifier {
    @Environment(\.dynamicTypeSize) var size
    func body(content:Content)->some View {
        if size.isAccessibilitySize {content.pickerStyle(.menu)}
        else {content.pickerStyle(.segmented)}
    }
}
