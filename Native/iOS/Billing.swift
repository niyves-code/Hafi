import SwiftUI
import PDFKit
import UniformTypeIdentifiers
@testable import HafiLegacy

struct InvoiceFile:FileDocument {
    static var readableContentTypes:[UTType]{[.pdf]}
    let data:Data
    init(_ data:Data){self.data=data}
    init(configuration:ReadConfiguration)throws{data=configuration.file.regularFileContents ?? Data()}
    func fileWrapper(configuration:WriteConfiguration)throws->FileWrapper{FileWrapper(regularFileWithContents:data)}
}
private struct PreviewPDF:UIViewRepresentable {
    let data:Data
    func makeUIView(context:Context)->PDFView {
        let view=PDFView()
        view.document=PDFDocument(data:data)
        view.autoScales=true
        return view
    }
    func updateUIView(_ view:PDFView,context:Context){}
}
private struct SharePDF:UIViewControllerRepresentable {
    let url:URL
    func makeUIViewController(context:Context)->UIActivityViewController {
        UIActivityViewController(activityItems:[url],applicationActivities:nil)
    }
    func updateUIViewController(_ vc:UIActivityViewController,context:Context){}
}
struct BillingSettings:View {
    @Binding var details:ShopDetails
    var body:some View {
        Section {
            Toggle("Registered business",isOn:$details.business)
            TextField("Registration number (optional)",text:Binding(get:{details["registration"]},set:{details.edit("registration",$0)}))
            TextField("Default listing tax (%)",text:Binding(get:{details["rate"]},set:{details.edit("rate",$0)})).keyboardType(.decimalPad)
            Toggle("Withholding tax applicable",isOn:$details.withholding)
            TextField("Tax identification number (TIN)",text:$details.billing.tin).autocorrectionDisabled()
            Toggle("VAT registered",isOn:$details.billing.vat)
            Picker("Document language",selection:$details.billing.french){
                Text("English").tag(false);Text("Français").tag(true)
            }
            TextField("Notes and terms",text:$details.billing.terms,axis:.vertical).lineLimit(2...5)
        } header:{Text(ShopDetails.sections[3])} footer:{
            Text(details.billing.qualified ? "Tax invoices enabled. Issued documents keep their original details.":"Receipts are the default. Enter a TIN and enable VAT registration to issue tax invoices. Your TIN is optional when buying.")
        }
    }
}

private struct BillDay:View {
    let title:String
    @Binding var day:Int?
    var body:some View {
        Toggle(title,isOn:Binding(get:{day != nil},set:{day=$0 ? Days.today:nil}))
        if let day {
            DatePicker(title,selection:Binding(get:{Days.date(day)},set:{self.day=Int(floor($0.timeIntervalSince1970/86400))}),displayedComponents:.date)
                .environment(\.timeZone,Days.calendar.timeZone)
        }
    }
}
struct InvoicesView:View {
    @Binding var market:Market
    let sales:Bool
    @State private var filter=BillFilter()
    @State private var filtersOpen=false
    @State private var showOrders=false
    @State private var active:String?
    var body:some View {
        let docs=InvoiceService.list(market,sales:sales,filter:filter)
        List {
            Section {
                Picker("Status",selection:$filter.status){
                    ForEach(BillFilter.names.indices,id:\.self){i in Text(BillFilter.names[i]).tag(i)}
                }
                DisclosureGroup("Seller & dates",isExpanded:$filtersOpen) {
                    if !sales {
                        let ids=Set(InvoiceService.list(market,sales:false).map{$0.seller}).sorted()
                        Picker("Seller",selection:$filter.seller){
                            Text("All sellers").tag(nil as Int?)
                            ForEach(ids,id:\.self){id in Text(market.members[id].profile.name).tag(Optional(id))}
                        }
                    }
                    BillDay(title:"From",day:$filter.from)
                    BillDay(title:"Through",day:$filter.through)
                    Button("Reset filters"){filter=BillFilter()}
                }
            }
            if sales {Button("Create from completed order",systemImage:"plus.circle"){showOrders=true}}
            Section(sales ? "Shop documents":"Invoices and receipts"){
                if docs.isEmpty {Text("No matching documents. Reset filters or check back after an order is paid.")}
                ForEach(docs){bill in
                    Button {active=bill.id} label:{
                        VStack(alignment:.leading,spacing:7){
                            HStack{
                                Text(sales ? bill.customer.name:bill.vendor.shop).font(.headline)
                                Spacer()
                                Text(bill.state.label(false)).font(.caption.weight(.semibold)).foregroundStyle(Color.hafi)
                            }
                            Text(bill.kind.label(false)+" · "+Days.text(bill.date)).font(.subheadline)
                            HStack{
                                Text(bill.number ?? bill.ref(false)).font(.caption).foregroundStyle(.secondary)
                                Spacer()
                                Text(bill.money(bill.total)).font(.subheadline.bold())
                            }
                        }.padding(.vertical,5).contentShape(Rectangle())
                    }.buttonStyle(.plain)
                    .accessibilityIdentifier("bill-"+String(bill.state.rawValue))
                }
            }
        }.marketList($market).navigationTitle("Invoices")
        .navigationDestination(item:$active){id in DocumentView(market:$market,id:id)}
        .sheet(isPresented:$showOrders){
            NavigationStack {
                let orders=InvoiceService.unbilled(market)
                List(orders){order in
                    Button{showOrders=false;active=InvoiceService.manual(&market,order:order.id)} label:{
                        VStack(alignment:.leading){
                            Text(order.item).font(.headline)
                            Text(market.members[order.buyer].fullName+" · "+Days.text(order.date)).font(.subheadline)
                        }
                    }
                }.marketList($market).navigationTitle("Completed orders")
                .overlay{if orders.isEmpty{ScrollView{Text("No unbilled orders. Complete an order first.").padding()}}}
                .toolbar{Button("Done"){showOrders=false}}
            }
        }
    }
}

struct DocumentView:View {
    @Binding var market:Market
    let id:String
    @State private var language:Bool?
    @State private var due:Int?
    @State private var terms:String?
    @State private var withholding=""
    @State private var payment=""
    @State private var method:PayMethod?
    @State private var preview=false
    @State private var exporting=false
    private struct Export:Identifiable {let id:URL}
    @State private var linkedOrder:OrderRoute?
    private struct Problem:Identifiable {let id:String}
    @State private var shareURL:Export?
    @State private var error=""
    @State private var action=""
    @State private var confirming=false
    @State private var chat:Problem?
    @State private var linked:String?
    var body:some View {
        if let current=InvoiceService.get(market,id) {
            let bill=InvoiceService.refreshed(market,current)
            let fr=language ?? bill.french
            List {
                Section {
                    Picker("Language",selection:Binding(get:{fr},set:{language=$0})){
                        Text("English").tag(false);Text("Français").tag(true)
                    }.pickerStyle(.segmented)
                    VStack(alignment:.leading,spacing:6){
                        HStack {
                            Text(bill.kind.label(fr)).font(.title2.bold())
                            Spacer()
                            Text(bill.state.label(fr)).font(.caption.bold()).foregroundStyle(Color.hafi)
                        }
                        if let number=bill.number {Text(number).font(.subheadline).textSelection(.enabled)}
                        Text(bill.money(bill.total)).font(.largeTitle.bold()).foregroundStyle(Color.hafi)
                        Text((bill.issued==nil ? (fr ? "Créé":"Created"):(fr ? "Émis":"Issued"))+" · "+bill.localizedDate(bill.date,fr)).font(.footnote)
                        if let due=bill.due {Text((fr ? "Échéance":"Due")+" · "+bill.localizedDate(due,fr)).font(.footnote)}
                    }.padding(.vertical,5)
                    if let order=market.linkedOrder(bill){
                        Button(bill.ref(fr)){linkedOrder=OrderRoute(market,order)}
                    }else {NavigationLink(bill.ref(fr)){reference(bill,fr)}}
                    if let original=bill.original {Button(bill.originalNumber ?? "Original"){linked=original}}
                    if let credit=market.documents.first(where:{$0.original==id}) {Button(credit.number ?? "Credit Note"){linked=credit.id}}
                }
                if bill.issued != nil {exports(bill,fr)}
                if !error.isEmpty {Text(error).foregroundStyle(.red)}
                if bill.issued != nil && bill.buyer==market.current {
                    Button(fr ? "Signaler un problème":"Report a problem",systemImage:"bubble.left"){
                        if let thread=InvoiceService.problem(&market,id) {chat=Problem(id:thread)}
                        else {error="Messaging is blocked."}
                    }
                }
                party(bill,fr)
                items(bill,fr)
                totals(bill,fr)
                if bill.seller==market.current {controls(bill,fr)}
                if bill.kind == .invoice {
                    Section((fr ? "Validation fiscale · ":"Tax authority validation · ")+(TaxConfig.countries[bill.country]?.system ?? "")){
                        Text(fr ? "Numéro d’enregistrement · Date d’enregistrement · Signature":"Registration number · Registration date · Signature")
                        Text(fr ? "Bientôt disponible":"Coming soon").foregroundStyle(.secondary)
                    }
                }
            }.marketList($market).navigationTitle("Document").navigationBarTitleDisplayMode(.inline)
        .alert("Document problem",isPresented:Binding(get:{!error.isEmpty},set:{if !$0{error=""}})){
            if error.contains("save the PDF"){Button("Try again"){exporting=true}}
            Button("OK",role:.cancel){}
        }message:{Text(error)}
        .fileExporter(isPresented:$exporting,document:InvoiceFile(DocumentPDF.render(bill,french:fr)),contentType:.pdf,defaultFilename:bill.fileName){result in
            if case .failure = result{error="Could not save the PDF."}
        }
        .sheet(item:$linkedOrder){OrderSheet(market:$market,flow:$0.flow)}
        .sheet(item:$shareURL){file in SharePDF(url:file.id)}
        .sheet(isPresented:$preview){
            NavigationStack {
                PreviewPDF(data:DocumentPDF.render(bill,french:fr)).navigationTitle(bill.kind.label(fr)).navigationBarTitleDisplayMode(.inline)
                    .toolbar{Button("Done"){preview=false}}
            }
        }
            .navigationDestination(item:$linked){key in DocumentView(market:$market,id:key)}
            .sheet(item:$chat){room in
                NavigationStack{
                    RoomView(market:$market,id:room.id)
                        .toolbar{ToolbarItem(placement:.confirmationAction){Button("Done"){chat=nil}}}
                }
            }
            .confirmationDialog(action,isPresented:$confirming,titleVisibility:.visible){
                if bill.issued==nil {
                    Button("Issue"){issue(bill)}
                } else {
                    Button("Issue full credit note",role:.destructive){
                        linked=InvoiceService.credit(&market,id)
                    }
                }
            } message:{Text(bill.issued==nil ? "The number and document content become permanent.":"This cancels the original and reverses the full total. Refunds are handled separately.")}
        } else {ContentUnavailableView("Document unavailable",systemImage:"lock.doc")}
    }
    func reference(_ b:Bill,_ fr:Bool)->some View {
        List {
            Section(b.ref(fr)){
                Text(b.reference).textSelection(.enabled).font(.caption)
                if let request=market.members[b.buyer].desk.orders.first(where:{$0.key==b.reference}){
                    Text(request.label);Text(request.area)
                    Text(market.desk.times[request.due])
                    if let chosen=request.chosen,request.quotes.indices.contains(chosen){Text(request.quotes[chosen].info)}
                } else if let order=market.records.first(where:{$0.id==b.reference}){
                    Text(order.item);Text(b.localizedDate(order.date,fr));Text(order.outcome)
                }
                Text(b.vendor.shop);Text(b.customer.name)
            }
        }.navigationTitle(b.ref(fr))
    }
    func party(_ b:Bill,_ fr:Bool)->some View {
        Section(fr ? "Vendeur et acheteur":"Seller and buyer"){
            VStack(alignment:.leading,spacing:5){
                Text(b.vendor.shop).font(.headline)
                Text(b.vendor.name);Text(b.vendor.phone);Text(b.vendor.address)
                if b.kind == .invoice {Text("TIN "+b.vendor.tin+" · "+(fr ? "Assujetti à la TVA":"VAT registered"))}
            }
            VStack(alignment:.leading,spacing:5){
                Text(b.customer.name).font(.headline);Text(b.customer.phone)
                if !b.customer.tin.isEmpty {Text("TIN "+b.customer.tin)}
            }
        }.font(.subheadline)
    }
    func items(_ b:Bill,_ fr:Bool)->some View {
        Section(fr ? "Articles":"Items"){
            ForEach(b.lines.indices,id:\.self){i in
                let line=b.lines[i]
                VStack(alignment:.leading,spacing:6){
                    Text(line.name).font(.headline)
                    Text("\(line.quantity) "+b.unitName(line.unit,fr)+" × "+b.money(line.price))
                    LabeledContent(fr ? "Remise":"Discount",value:b.money(line.discount))
                    LabeledContent((fr ? "Taxe ":"Tax ")+TaxConfig.rateLabel(line.rate),value:b.money(line.chargedTax))
                    LabeledContent("Total",value:b.money(line.net+line.chargedTax)).bold()
                }.font(.subheadline)
            }
        }
    }
    func totals(_ b:Bill,_ fr:Bool)->some View {
        Section {
            ForEach(b.summary(fr),id:\.0){row in LabeledContent(row.0,value:row.1)}
            if b.issued != nil {
                LabeledContent(b.method.label(fr),value:b.paymentLabel(fr))
                ForEach(b.payments.indices,id:\.self){i in
                    let p=b.payments[i]
                    LabeledContent(p.method.label(fr)+" · "+b.localizedDate(p.date,fr),value:b.money(p.amount)).font(.caption)
                }
                LabeledContent(fr ? "Payé":"Amount paid",value:b.money(b.paid))
                LabeledContent(fr ? "Solde dû":"Balance due",value:b.money(b.balance)).bold()
                if !b.terms.isEmpty {Text(b.terms).font(.subheadline)}
            }
        }
    }
    func methodPicker(_ b:Bill,_ fr:Bool)->some View {
        Picker(fr ? "Paiement":"Payment",selection:Binding(get:{method ?? b.method},set:{method=$0})){
            ForEach(PayMethod.allCases,id:\.self){v in Text(v.label(fr)).tag(v)}
        }
    }
    @ViewBuilder func controls(_ b:Bill,_ fr:Bool)->some View {
        if b.issued==nil {
            Section("Review before issuing"){
                methodPicker(b,fr)
                BillDay(title:"Due date",day:$due)
                TextField("Withholding tax · FBu",text:$withholding).keyboardType(.numberPad)
                TextField("Notes and terms",text:Binding(get:{terms ?? b.terms},set:{terms=$0}),axis:.vertical)
                LabeledContent("Amount due",value:b.money(b.amount-max(0,Int(withholding) ?? 0))).bold()
                Button("Issue",systemImage:"checkmark.seal"){action="Issue this document?";confirming=true}
            }
        }else if b.kind != .credit && b.cancelled==nil {
            if b.balance>0 {
                Section("Record payment"){
                    methodPicker(b,fr)
                    TextField("Amount received · FBu",text:$payment).keyboardType(.numberPad)
                    Button("Record partial payment"){pay(b,Int(payment) ?? 0)}
                    Button("Mark as paid"){pay(b,b.balance)}
                }
            }
            if market.trades.contains(where:{$0.bill==b.id}) {Text("Manage refunds from the order.")}
            else {Button("Issue Credit Note",role:.destructive){action="Cancel with a credit note?";confirming=true}}
        }
    }
    func issue(_ b:Bill){
        let held=withholding.isEmpty ? 0:(Int(withholding) ?? -1)
        error=InvoiceService.issue(&market,b.id,method:method ?? b.method,due:due,withholding:held,terms:terms) ? "":"Check the due date and withholding amount."
    }
    func pay(_ b:Bill,_ amount:Int){
        if InvoiceService.pay(&market,id,amount:amount,method:method ?? b.method){payment="";error=""}
        else{error="Enter an amount greater than zero up to the balance due."}
    }
    func exports(_ b:Bill,_ fr:Bool)->some View {
        let data=DocumentPDF.render(b,french:fr)
        return Section{
            Button(fr ? "Aperçu PDF":"Preview PDF",systemImage:"doc.richtext"){preview=true}
            HStack{
                Button(fr ? "Télécharger":"Download PDF",systemImage:"arrow.down.doc"){exporting=true}
                Spacer()
                Button(fr ? "Partager":"Share PDF",systemImage:"square.and.arrow.up"){
                    let url=FileManager.default.temporaryDirectory.appending(path:b.fileName)
                    do{try data.write(to:url,options:.atomic);shareURL=Export(id:url)}catch{self.error="Could not prepare PDF."}
                }
            }.buttonStyle(.borderless)
        }
    }
}
