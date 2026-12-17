import SwiftUI
@testable import HafiLegacy

struct AskComposer:View {
    @Binding var market:Market
    @Binding var draft:AskDraft
    @StateObject private var capture=AskCapture()
    @FocusState private var focus:String?
    @State private var enquiry: String?
    @State private var showChat = false
    @State private var prefill: (room: String, text: String)?
    @Environment(\.dynamicTypeSize) private var size
    private var desk:Desk {market.desk}
    private func manual<T>(_ path:WritableKeyPath<AskDraft,T>,_ label:String)->Binding<T>{
        Binding(get:{draft[keyPath:path]},set:{v in
            var next=draft;next.edit(label);next[keyPath:path]=v;draft=next
        })
    }
    private var revision: AskRevision { AskRevision(owner: market.current, draft: draft) }

    private func analyze(_ request: AskRevision) async {
        guard
            !draft.query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !draft.photos.isEmpty
                || !draft.reviewed.isEmpty
        else { return }
        do {
            try await Task.sleep(for: .milliseconds(280))
        } catch { return }
        guard request == revision else { return }
        let original = draft
        let result = await Task.detached(priority: .userInitiated) {
            var next = original
            AIService.suggest(&next)
            return next
        }.value
        guard !Task.isCancelled, desk.page == "ask", request.matches(owner: market.current, draft: draft),
            original == draft
        else { return }
        if result != draft { draft = result }
        if !desk.warning.isEmpty { market.desk.warning = "" }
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
            Pictures(photos: $draft.photos)
            if !capture.message.isEmpty {Text(capture.message).font(.footnote).foregroundStyle(.secondary)}
            if (!draft.question.isEmpty && draft.needsArea != true) || !draft.answer.isEmpty {
                Divider()
                if !draft.question.isEmpty && draft.needsArea != true {
                    Label(draft.question, systemImage: "sparkles").font(.subheadline.bold()).foregroundStyle(Color.hafi)
                }
                TextField("Add a detail", text: $draft.answer).focused($focus, equals: "detail")
            }
        }.askCard()
    }
    private var adaptiveRow:AnyLayout {
        size.isAccessibilitySize ? AnyLayout(VStackLayout(alignment:.leading)):AnyLayout(HStackLayout())
    }
    private var details:some View {
        VStack(alignment:.leading,spacing:14){
            adaptiveRow {
                title("Category","square.grid.2x2")
                Spacer()
                Picker("Category",selection:manual(\.category,"Category")){ForEach(AIService.categories,id:\.self){Text($0)}}.labelsHidden()
            }
            Divider()
            adaptiveRow {
                title("Location","mappin.and.ellipse")
                Spacer()
                Button {focus=nil;capture.locate{manual(\.address,"Location").wrappedValue=$0}} label:{Label("Use current",systemImage:"location.fill").font(.footnote.bold())}
            }
            if draft.needsArea == true { Text(draft.question).font(.footnote.bold()) }
            TextField("Neighbourhood", text: manual(\.address, "Location")).focused($focus, equals: "address")
            Divider()
            title("Urgency","clock")
            Picker("Urgency",selection:manual(\.urgency,"Urgency")){
                ForEach(desk.times.indices,id:\.self){i in Text(desk.times[i]).tag(i)}
            }.modifier(QueuePickerStyle())
            HStack{
                title("Quantity","number")
                Spacer()
                TextField("1",text:manual(\.quantity,"Quantity")).keyboardType(.numberPad).focused($focus,equals:"qty").multilineTextAlignment(.trailing).frame(width:90)
            }
            Divider()
            title("Budget in BIF","banknote")
            if !draft.suggested.isDisjoint(with: ["Minimum budget", "Maximum budget"]) {
                Text("AI suggested").font(.caption2.bold()).foregroundStyle(Color.hafi)
            }
            HStack{
                TextField(draft.label("Minimum budget"), text: manual(\.low, "Minimum budget")).focused(
                    $focus, equals: "low")
                Text("–").foregroundStyle(.secondary)
                TextField(draft.label("Maximum budget"), text: manual(\.high, "Maximum budget"))
                    .accessibilityIdentifier("askMaximum").focused($focus, equals: "high")
            }.textFieldStyle(.roundedBorder).keyboardType(.numberPad)
        }.askCard()
    }
    @ViewBuilder private var suggestions:some View {
        // Only a finished analysis of the current draft can report a stock miss.
        let outcome = draft.reviewed == draft.fingerprint ? market.askOutcome(draft) : .unresolved
        switch outcome {
        case .found(let matches): found(matches)
        case .nothingFound(let sellers): fallback(sellers)
        case .noOpenings:
            Label("No open times nearby for this service. Try a later time or another area.", systemImage: "calendar")
                .font(.subheadline).askCard()
        case .unresolved: EmptyView()
        }
    }
    private func fallback(_ sellers: [PastSeller]) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Nothing found right now").font(.headline).accessibilityIdentifier("nothingFound")
            if sellers.isEmpty {
                Text("No nearby seller has sold this before. Edit your Ask or try another area.").font(.footnote)
                    .foregroundStyle(.secondary)
                HStack {
                    Button("Edit Ask") { focus = "request" }
                    Spacer()
                    Button("Change area") { focus = "address" }
                }.font(.subheadline.bold())
            }
            ForEach(sellers) { past in
                Divider()
                VStack(alignment: .leading, spacing: 6) {
                    Text(past.shop).font(.headline)
                    Text(market.reputation(past.seller) + " · " + past.distanceLabel).font(.subheadline)
                    Text("This seller sold it before. Would you like to ask if they have more?").font(.footnote)
                        .foregroundStyle(.secondary)
                    Button {
                        focus = nil
                        capture.cancel()
                        enquiry = ChatService.askPastSeller(&market, id: past.id, draft: draft)
                        prefill = enquiry.map { ($0, ChatService.pastSellerPrompt(draft)) }
                        showChat = enquiry != nil
                        if !showChat { market.desk.warning = "This seller is no longer available. Review your Ask." }
                    } label: {
                        Label("Ask if they have more", systemImage: "message")
                    }.font(.subheadline.bold()).accessibilityIdentifier("pastSellerChat")
                        .accessibilityLabel("Ask " + past.shop + " if they have more")
                }
            }
        }.askCard()
    }
    @ViewBuilder private func found(_ matches: [Match]) -> some View {
        if !matches.isEmpty {
            VStack(alignment:.leading,spacing:14) {
                Label("AI suggested",systemImage:"sparkles").font(.headline).foregroundStyle(Color.hafi)
                Text("Tap a listing to chat, or send your Ask to nearby sellers.").font(.footnote).foregroundStyle(
                    .secondary)
                ForEach(matches) { match in
                    Divider()
                    Button {
                        focus = nil
                        capture.cancel()
                        enquiry = ChatService.enquire(&market, id: match.id)
                        prefill = nil
                        showChat = enquiry != nil
                        if !showChat { market.desk.warning = "Listing unavailable. Try another seller." }
                    } label: {
                        HStack(alignment: .top) {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(match.item.name).font(.headline)
                                Text(match.quote.shop + " · " + market.reputation(match.seller)).font(.subheadline)
                                Text(desk.money(match.quote.total) + " · " + match.distanceLabel)
                                    .font(.subheadline.weight(.medium))
                                Text(match.quote.reason ?? "").font(.footnote)
                                    .foregroundStyle(match.warning == nil ? Color.secondary : Color.orange)
                            }
                            Spacer()
                            Image(systemName: "message").foregroundStyle(Color.hafi)
                        }.contentShape(Rectangle())
                    }.buttonStyle(.plain).accessibilityIdentifier("matchChat").accessibilityHint(
                        "Chat with this seller")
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
                if desk.page == "ask", !draft.question.isEmpty {
                    focus = draft.needsArea == true ? "address" : "detail"
                }
            }.disabled(capture.listening)
            Text("Local demo · Responses are simulated").font(.caption).foregroundStyle(.secondary)
        }.padding(.horizontal,18).padding(.bottom,22)
            .sheet(isPresented: $showChat) { ChatsView(market: $market, selected: enquiry, prefill: prefill) }
            .task(id: revision) { [revision] in await analyze(revision) }
            .onChange(of: draft.language) { _, _ in capture.stop() }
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
