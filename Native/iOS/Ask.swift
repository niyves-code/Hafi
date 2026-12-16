import SwiftUI

struct AskComposer:View {
    @Binding var market:Market
    @Binding var draft:AskDraft
    @StateObject private var capture=AskCapture()
    @FocusState private var focus:String?
    private var desk:Desk {market.desk}
    private func manual<T>(_ path:WritableKeyPath<AskDraft,T>,_ label:String)->Binding<T>{
        Binding(get:{draft[keyPath:path]},set:{v in
            var next=draft;next.edit(label);next[keyPath:path]=v;draft=next
        })
    }
    private func analyze(){
        guard desk.page=="ask" else{return}
        var d=draft;AIService.suggest(&d);draft=d
        if !desk.warning.isEmpty {market.desk.warning=""}
    }
    private func title(_ name:String,_ icon:String)->some View {
        HStack(spacing:6){
            Label(name,systemImage:icon).font(.subheadline.weight(.semibold))
            if draft.suggested.contains(name){Text("AI suggested").font(.caption2.bold()).foregroundStyle(Color.hafi)}
        }
    }
    private var entry:some View {
        VStack(alignment:.leading,spacing:14){
            HStack {
                Text("Your Ask").font(.headline)
                Spacer()
                Picker("Voice language",selection:$draft.language){
                    ForEach(AIService.languages.indices,id:\.self){i in Text(AIService.languages[i]).tag(i)}
                }.labelsHidden().font(.subheadline)
            }
            HStack(alignment:.top,spacing:10){
                TextField("A ride, rice, an electrician…",text:$draft.text,axis:.vertical)
                    .lineLimit(2...6).focused($focus,equals:"request").accessibilityIdentifier("askText")
                    .onChange(of:draft.text){_,_ in analyze()}
                Button {
                    focus=nil
                    let prefix=draft.text.isEmpty ? "":draft.text+" "
                    capture.dictate(draft.language){draft.text=prefix+$0}
                } label:{
                    Image(systemName:capture.listening ? "stop.fill":"mic.fill")
                        .frame(width:46,height:46).foregroundStyle(.white)
                        .background(capture.listening ? Color.red:Color.hafi,in:Circle())
                }.accessibilityLabel(capture.listening ? "Stop recording":"Voice input")
            }
            if capture.listening {Text("Listening… Tap stop to edit.").font(.footnote)}
            Divider()
            Pictures(photos:$draft.photos).onChange(of:draft.photos){_,_ in analyze()}
            if !capture.message.isEmpty {Text(capture.message).font(.footnote).foregroundStyle(.secondary)}
            if !draft.question.isEmpty || !draft.answer.isEmpty {
                Divider()
                if !draft.question.isEmpty {Label(draft.question,systemImage:"sparkles").font(.subheadline.bold()).foregroundStyle(Color.hafi)}
                TextField("Add a detail",text:$draft.answer).focused($focus,equals:"detail").onChange(of:draft.answer){_,_ in analyze()}
            }
        }.askCard()
    }
    private var details:some View {
        VStack(alignment:.leading,spacing:14){
            HStack {
                title("Category","square.grid.2x2")
                Spacer()
                Picker("Category",selection:manual(\.category,"Category")){ForEach(AIService.categories,id:\.self){Text($0)}}.labelsHidden()
            }
            Divider()
            HStack {
                title("Location","mappin.and.ellipse")
                Spacer()
                Button {focus=nil;capture.locate{manual(\.address,"Location").wrappedValue=$0}} label:{Label("Use current",systemImage:"location.fill").font(.footnote.bold())}
            }
            TextField("Address or "+desk.zones[desk.area],text:manual(\.address,"Location")).focused($focus,equals:"address")
            Divider()
            title("Urgency","clock")
            Picker("Urgency",selection:manual(\.urgency,"Urgency")){
                ForEach(desk.times.indices,id:\.self){i in Text(desk.times[i]).tag(i)}
            }.pickerStyle(.segmented)
            HStack{
                title("Quantity","number")
                Spacer()
                TextField("1",text:manual(\.quantity,"Quantity")).keyboardType(.numberPad).focused($focus,equals:"qty").multilineTextAlignment(.trailing).frame(width:90)
            }
            Divider()
            title("Budget in BIF","banknote")
            HStack{
                TextField("Minimum",text:$draft.low).focused($focus,equals:"low")
                Text("–").foregroundStyle(.secondary)
                TextField("Maximum",text:$draft.high).focused($focus,equals:"high")
            }.textFieldStyle(.roundedBorder).keyboardType(.numberPad)
        }.askCard()
    }
    @ViewBuilder private var suggestions:some View {
        let matches=market.matches(draft)
        if !matches.isEmpty {
            VStack(alignment:.leading,spacing:14) {
                Label("AI suggested",systemImage:"sparkles").font(.headline).foregroundStyle(Color.hafi)
                Text("Ask everyone matched, or select one provider.").font(.footnote).foregroundStyle(.secondary)
                ForEach(matches.indices,id:\.self){i in
                    let match=matches[i],q=match.quote
                    if let id=q.seller {
                        Divider()
                        Button {draft.target=draft.target==id ? nil:id} label:{
                            HStack(alignment:.top) {
                                VStack(alignment:.leading,spacing:6) {
                                    Text(q.shop).font(.headline)
                                    Text(desk.money(q.total)+" · "+market.members[id].profile.reputation).font(.subheadline)
                                    Text(q.reason ?? "").font(.footnote).foregroundStyle(match.warning==nil ? Color.secondary:Color.orange)
                                }
                                Spacer()
                                Image(systemName:draft.target==id ? "checkmark.circle.fill":"circle").font(.title2).foregroundStyle(Color.hafi)
                            }.contentShape(Rectangle())
                        }.buttonStyle(.plain).disabled(match.days==7)
                    }
                }
            }.askCard()
        }
    }
    var body:some View {
        VStack(spacing:14){
            entry
            details
            suggestions
            if !desk.warning.isEmpty {Text(desk.warning).font(.footnote).foregroundStyle(.red)}
            PrimaryAction(title:draft.target==nil ? "Send Ask":"Ask selected provider",icon:"paperplane.fill"){
                focus=nil;capture.cancel()
                market.submit(draft)
            }.disabled(capture.listening)
            Text("Local demo · Responses are simulated").font(.caption).foregroundStyle(.secondary)
        }.padding(.horizontal,18).padding(.bottom,22)
        .onChange(of:draft.language){_,_ in capture.stop();analyze()}
        .onDisappear {capture.cancel()}
        .toolbar {ToolbarItemGroup(placement:.keyboard){Spacer();Button("Done"){focus=nil}}}
    }
}
private extension View {
    func askCard()->some View {
        self.padding(18).frame(maxWidth:.infinity,alignment:.leading)
            .background(Color(uiColor:.secondarySystemGroupedBackground),in:RoundedRectangle(cornerRadius:24))
    }
}
struct Conversation:View {
    @Binding var desk:Desk
    let index:Int
    @State private var message=""
    @Environment(\.dismiss) var dismiss
    var body:some View {
        NavigationStack {
            if let r=desk.selected,r.quotes.indices.contains(index) {
                let q=r.quotes[index]
                List {
                    Section("Demo chat · On this device"){
                        Text(desk.money(q.total)+" · "+q.info)
                        ForEach(Array((q.chat ?? []).enumerated()),id:\.offset){_,text in
                            Text(text).frame(maxWidth:.infinity,alignment:.trailing).foregroundStyle(Color.hafi)
                        }
                    }
                }.navigationTitle(q.shop).navigationBarTitleDisplayMode(.inline)
                .safeAreaInset(edge:.bottom){
                    HStack {
                        TextField("Message",text:$message,axis:.vertical).textFieldStyle(.roundedBorder)
                        Button("Send"){desk.chat(index,message);message=""}
                    }.padding().background(.regularMaterial)
                }.toolbar{Button("Done"){dismiss()}}
            }
        }
    }
}
