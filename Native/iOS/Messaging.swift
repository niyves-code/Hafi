import SwiftUI
import AVFoundation
@testable import HafiLegacy

private final class VoiceNote:ObservableObject {
    @Published var recording=false
    @Published var file:String?
    @Published var issue=""
    private var recorder:AVAudioRecorder?
    private var player:AVAudioPlayer?
    private var session=UUID()
    func start(){
        issue=""
        let marker=UUID();session=marker
        AVAudioApplication.requestRecordPermission{granted in
            DispatchQueue.main.async {
                guard marker==self.session else{return}
                guard granted else{self.issue="Microphone denied. Enable microphone access in Settings.";return}
                do {
                    let av=AVAudioSession.sharedInstance()
                    try av.setCategory(.playAndRecord,options:.defaultToSpeaker)
                    try av.setActive(true)
                    let url=URL.applicationSupportDirectory
                    try FileManager.default.createDirectory(at:url,withIntermediateDirectories:true)
                    let config:[String:Any]=[AVFormatIDKey:kAudioFormatMPEG4AAC,AVSampleRateKey:22050,AVNumberOfChannelsKey:1]
                    self.recorder=try AVAudioRecorder(url:url.appending(path:marker.uuidString+".m4a"),settings:config)
                    guard self.recorder?.record(forDuration:60)==true else{throw CocoaError(.fileWriteUnknown)}
                    self.recording=true
                    DispatchQueue.main.asyncAfter(deadline:.now()+60){if self.session==marker && self.recording{self.finish()}}
                } catch {self.issue="Couldn’t start recording. Please try again.";self.cancel()}
            }
        }
    }
    func finish(){recorder?.stop();file=recorder?.url.lastPathComponent;recording=false;recorder=nil}
    func play(_ name:String){
        do {
            if player?.isPlaying==true {player?.stop();return}
            try AVAudioSession.sharedInstance().setCategory(.playback)
            player=try AVAudioPlayer(contentsOf:URL.applicationSupportDirectory.appending(path:name))
            player?.play()
        }catch{issue="This voice note isn’t available."}
    }
    func cancel(){
        session=UUID();recorder?.stop();player?.stop();recorder=nil;recording=false
        try? AVAudioSession.sharedInstance().setActive(false,options:.notifyOthersOnDeactivation)
    }
}

struct ChatBadge:View {
    let count:Int
    var body:some View {
        Image(systemName:"bubble.left.and.bubble.right")
            .frame(width:34,height:32)
            .overlay(alignment:.topTrailing){
                if count>0 {Text("\(count)").font(.caption2.bold()).foregroundStyle(.white).padding(4).background(.red,in:Circle()).offset(x:6,y:-5)}
            }.accessibilityLabel("Chats").accessibilityValue("\(count) unread")
    }
}

struct ChatsView:View {
    @Binding var market:Market
    @State private var query=""
    @State var selected:String?
    // Text placed in one room's empty composer. The buyer decides whether to send it.
    var prefill: (room: String, text: String)?
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        NavigationStack {
            let rooms=ChatService.roomList(market,query:query)
            List(rooms){room in
                Button{selected=room.id} label:{
                    HStack(spacing:12){
                        if let photo=room.avatar,let image=photo.image{
                            Image(uiImage:image).resizable().scaledToFill().frame(width:48,height:48).clipShape(Circle())
                        }else{
                            Text(room.name.split(separator:" ").prefix(2).map{String($0.prefix(1))}.joined()).font(.headline).foregroundStyle(Color.hafi).frame(width:48,height:48).background(Color.hafi.opacity(0.13),in:Circle())
                        }
                        VStack(alignment:.leading,spacing:5){
                            HStack {
                                Text(room.name).font(.headline).lineLimit(1)
                                Spacer()
                                Text(room.messages.last?.stamp ?? "").font(.caption).foregroundStyle(.secondary)
                            }
                            HStack {
                                Text(room.blocked ? "Blocked":room.messages.last?.preview ?? room.title).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                                Spacer()
                                if room.unread>0 && !room.blocked {Text("\(room.unread)").font(.caption.bold()).padding(5).foregroundStyle(.white).background(Color.hafi,in:Circle())}
                            }
                        }
                    }.contentShape(Rectangle()).padding(.vertical,4)
                }.buttonStyle(.plain)
            }.marketList($market).navigationTitle("Chats").searchable(text:$query,prompt:"Search by name")
            .overlay{if rooms.isEmpty{ScrollView{Text(query.isEmpty ? "Start a chat from an Ask response or order.":"No matches. Clear your search to see all conversations.").padding()}}}
            .toolbar {ToolbarItem(placement:.confirmationAction){Button("Done"){dismiss()}}}
            .navigationDestination(item:$selected){id in
                    RoomView(market: $market, id: id, prefill: prefill?.room == id ? prefill?.text ?? "" : "").toolbar {
                        ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
                    }
            }
        }
    }
}

struct RoomView:View {
    @Binding var market:Market
    let id:String
    var prefill = ""
    @State private var message=""
    @State private var price=""
    @State private var pictures=[Attachment]()
    @State private var attaching=false
    @State private var orderRoute:OrderRoute?
    @State private var problem=""
    @StateObject private var capture=AskCapture()
    @StateObject private var voice=VoiceNote()
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var roomHeight:CGFloat=500
    private var composerLimit:CGFloat {attaching || voice.file != nil || typeSize.isAccessibilitySize ? 210:120}
    var body:some View {
        if let room=ChatService.room(market,id) {
            VStack(spacing:0) {
                ScrollView {
                    LazyVStack(spacing:10){
                        header(room)
                        Divider()
                        if room.messages.isEmpty {Text("No messages yet. Send a message below.").foregroundStyle(.secondary)}
                        ForEach(room.messages){line in bubble(line)}
                    }.padding(.horizontal).padding(.bottom)
                }.defaultScrollAnchor(.bottom).scrollDismissesKeyboard(.interactively)
                .background(Color(uiColor:.systemGroupedBackground))
                if !room.blocked {
                    ViewThatFits(in:.vertical){
                        composer(room).fixedSize(horizontal:false,vertical:true)
                        ScrollView{composer(room)}.scrollDismissesKeyboard(.interactively)
                    }.frame(maxHeight:min(composerLimit,roomHeight*0.5))
                } else {Text("Messaging blocked").padding()}
            }
            .onGeometryChange(for:CGFloat.self){$0.size.height} action:{roomHeight=$0}
            .onAppear {
                if message.isEmpty && room.messages.isEmpty { message = prefill }
            }
            .navigationTitle(room.name).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.topBarTrailing){
                    Menu {
                        Button(market.me.blocked?.contains(room.peer)==true ? "Unblock":"Block",systemImage:"hand.raised"){ChatService.toggleBlock(&market,id)}
                        Button("Report user",systemImage:"flag"){ChatService.report(&market,id)}
                            .disabled(market.me.reported?.contains(room.peer)==true)
                    } label:{Image(systemName:"ellipsis.circle")}
                }
            }
            .sheet(item:$orderRoute){route in OrderSheet(market:$market,flow:route.flow)}
            .onAppear {ChatService.markRead(&market,id)}
            .onDisappear {capture.cancel();voice.cancel()}
        }
    }
    @ViewBuilder func header(_ room:Room)->some View {
        VStack(alignment:.leading,spacing:7){
            if let order=market.trades.first(where:{$0.thread==id && $0.party(market.current)}) {
                Button{orderRoute=OrderRoute(market,order)}label:{Label(room.subtitle,systemImage:"text.bubble")}
            }else{
                NavigationLink {
                    AskReference(market:$market,request:market.members[room.buyer].desk.orders[room.order],title:room.title,area:room.area)
                }label:{Label(room.subtitle,systemImage:"text.bubble")}
            }
            Text(room.quote.info).font(.caption).foregroundStyle(.secondary)
            HStack{
                Text(room.quote.total==0 ? "Awaiting offer":market.desk.money(room.quote.total)).font(.headline).foregroundStyle(Color.hafi)
                Spacer()
                if room.buying && room.pending && room.quote.total>0 && !room.blocked {
                    Button("Accept offer"){
                        if ChatService.accept(&market,id),let order=market.trades.first(where:{$0.thread==id}){orderRoute=OrderRoute(market,order)}
                    }.buttonStyle(.borderedProminent)
                } else if let order=market.trades.first(where:{$0.thread==id && ($0.placed != nil || $0.buyer==market.current)}) {
                    Button("View order"){orderRoute=OrderRoute(market,order)}
                }
            }
            if !room.buying && room.pending && !room.blocked {
                HStack {
                    TextField("New price · BIF",text:$price).keyboardType(.numberPad)
                    Button("Send offer"){
                        if ChatService.send(&market,id,offer:Int(price) ?? 0){price="";problem=""}else{problem="Enter a valid price and check your working days."}
                    }
                }
            }
            if market.me.reported?.contains(room.peer)==true {Text("Reported · Local demo").font(.caption)}
        }.padding(.vertical).frame(maxWidth:.infinity,alignment:.leading)
    }
    func bubble(_ line:ChatMessage)->some View {
        let mine=line.sender==market.current
        return HStack{
            if mine {Spacer(minLength:38)}
            VStack(alignment:.leading,spacing:6){
                if let p=line.photo,let image=p.image{Image(uiImage:image).resizable().scaledToFit().frame(maxHeight:200).clipShape(RoundedRectangle(cornerRadius:12))}
                if let file=line.audio {Button("Play voice note",systemImage:"play.fill"){voice.play(file)}}
                if !line.body.isEmpty {Text(line.body).textSelection(.enabled)}
                Text(line.stamp).font(.caption2).foregroundStyle(.secondary)
            }.padding(12).background(mine ? Color.hafi.opacity(0.15):Color(uiColor:.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:18))
            if !mine {Spacer(minLength:38)}
        }
    }
    func composer(_ room:Room)->some View {
        VStack(alignment:.leading,spacing:8){
            let notice=[problem,voice.issue,capture.message].filter{!$0.isEmpty}.joined(separator:" ")
            if !notice.isEmpty{Text(notice).font(.caption)}
            if attaching {Pictures(photos:$pictures,limit:1)}
            if let file=voice.file{
                HStack{
                    Button("Preview note",systemImage:"play.circle"){voice.play(file)}
                    Spacer()
                    Button("Discard"){voice.file=nil}
                }
            }
            HStack(spacing:10){
                Button{attaching.toggle()} label:{Image(systemName:"photo")}.accessibilityLabel("Attach photo")
                Button{
                    if room.buying && !room.accepted {problem="Accept an offer before sharing your location.";return}
                    capture.locate{value in _=ChatService.send(&market,id,location:value)}
                } label:{Image(systemName:"location")}.accessibilityLabel("Share location")
                Button{
                    if voice.recording{voice.finish()}else{voice.start()}
                } label:{Image(systemName:voice.recording ? "stop.circle.fill":"mic").foregroundStyle(voice.recording ? .red:Color.hafi)}.accessibilityLabel("Voice note")
                TextField(voice.recording ? "Recording…":"Message",text:$message,axis:.vertical).lineLimit(1...4)
                Button{
                    if ChatService.send(&market,id,text:message,photo:pictures.first,audio:voice.file){
                        message="";pictures=[];voice.file=nil;attaching=false;problem=""
                    }
                } label:{Image(systemName:"arrow.up.circle.fill").font(.title)}.disabled(voice.recording).accessibilityLabel("Send")
            }.font(.title3).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }.padding()
    }
}

struct NearbySection:View {
    @Binding var market:Market
    @Binding var filters:NearbyFilters
    let open:(String)->Void
    @Binding var responding:Nearby?
    var body:some View {
        let cards=ChatService.nearby(market,filter:filters)
        Section {
            Picker("Category",selection:$filters.category){ForEach(NearbyFilters.categories.indices,id:\.self){i in Text(NearbyFilters.categories[i]).tag(i)}}
            Picker("Distance",selection:$filters.distance){ForEach(filters.distanceLabels.indices,id:\.self){i in Text(filters.distanceLabels[i]).tag(i)}}
            Picker("Urgency",selection:$filters.urgency){
                Text("Any time").tag(0)
                ForEach(0..<3,id:\.self){i in Text(market.desk.times[i]).tag(i+1)}
            }
        } footer:{Text("Buyers share their area. The accepted provider sees the address.")}
        if cards.isEmpty {Text("No nearby Asks. Increase the distance or choose another category.")}
        ForEach(cards){card in
            Section {
                VStack(alignment:.leading,spacing:9) {
                    HStack {
                        Text(market.desk.times[card.due]).font(.caption.bold()).foregroundStyle(Color.hafi)
                        Spacer()
                        Text(ChatService.age(card.posted)).font(.caption).foregroundStyle(.secondary)
                    }
                    HStack{Portrait(photo:market.members[card.buyer].profile.avatar,initials:market.members[card.buyer].initials);Text(card.title).font(.headline)}
                    Text(card.description).font(.subheadline).foregroundStyle(.secondary)
                    if !card.photos.isEmpty {ScrollView(.horizontal){HStack{ForEach(card.photos,id:\.file){Thumbnail(p:$0)}}}}
                }
                Button(card.room==nil ? "Respond":"Open chat",systemImage:"bubble.left"){
                    if let id=card.room{open(id)}else{responding=card}
                }
            }
        }
    }
}
struct RespondView:View {
    @Binding var market:Market
    let card:Nearby
    @State private var price=""
    @State private var message=""
    @State private var slot=""
    @State private var error=""
    @State private var thread:String?
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        let choices=ChatService.slots(market.shop)
        NavigationStack {
            Form {
                Section(card.title){
                    Text(card.description)
                    TextField("Price · BIF",text:$price).keyboardType(.numberPad)
                    if choices.isEmpty{Text("Set working days in your profile to respond.")}
                    else {Picker("Available",selection:$slot){ForEach(choices,id:\.self){Text($0)}}}
                    TextField("Short message",text:$message,axis:.vertical)
                }
                if !error.isEmpty {Text(error).foregroundStyle(.red)}
                Button("Send response"){
                    thread=ChatService.respond(&market,card,price:Int(price) ?? 0,slot:slot,text:message)
                    if thread==nil{error="Enter a price and message and choose a working day."}
                }.disabled(choices.isEmpty)
            }.scrollDismissesKeyboard(.interactively).navigationTitle("Respond").navigationBarTitleDisplayMode(.inline)
            .onAppear{slot=choices.first ?? ""}
            .toolbar{Button("Cancel"){dismiss()}}
            .navigationDestination(item:$thread){id in
                RoomView(market:$market,id:id).navigationBarBackButtonHidden().toolbar{Button("Done"){dismiss()}}
            }
        }
    }
}

struct AskReference:View {
    @Binding var market:Market
    let request:Request,title:String,area:String
    @State private var order:OrderRoute?
    var body:some View {
        List {
            Text(title).font(.headline)
            Text(area+" · "+market.desk.times[request.due])
            Text(request.status)
            if !request.info.isEmpty {Text(request.info)}
            if let photos=request.photos,!photos.isEmpty {
                ScrollView(.horizontal){HStack{ForEach(photos,id:\.file){Thumbnail(p:$0)}}}
            }
            if let key=request.key,let linked=market.trades.first(where:{$0.ask==key && $0.party(market.current)}) {
                Button("View order"){order=OrderRoute(market,linked)}
            }
        }.navigationTitle("Ask").navigationBarTitleDisplayMode(.inline)
        .sheet(item:$order){OrderSheet(market:$market,flow:$0.flow)}
    }
}
