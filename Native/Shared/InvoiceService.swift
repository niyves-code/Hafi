import Foundation
import HafiKernel

struct BillingProfile:Codable,Equatable {
    var phone="",address="",tin="",terms=""
    var vat=false, french=false
    var taxID:String {tin.trimmingCharacters(in:.whitespacesAndNewlines)}
    var qualified:Bool {vat && !taxID.isEmpty}
}
extension Provider {
    var billing:BillingProfile {get{billingInfo ?? BillingProfile()} set{billingInfo=newValue}}
}
struct BillingParty:Codable,Equatable {
    var name:String,shop:String,phone:String,address:String,tin:String
    init(_ person:Member) {
        let profile=person.profile,info=profile.billing
        name=person.fullName;shop=profile.name
        phone=info.phone.isEmpty ? (Market.phoneOK(person.account.phone) ? "+"+person.account.phone:"—"):info.phone
        address=info.address.isEmpty ? profile.area:info.address
        tin=info.taxID
    }
}
struct BillLine:Codable,Equatable {
    var name:String, quantity:Int, unit:String, price:Int, discount:Int, rate:Int
    var gross:Int {price*quantity}
    var net:Int {gross-discount}
    var tax:Int {TaxConfig.tax(net,rate)}
    var total:Int {net+chargedTax}
    init(_ item:Listing,quantity:Int=1) {
        self.init(name:item.name,quantity:quantity,unit:item.saleUnit,price:item.price,discount:(item.discount ?? 0)*quantity,rate:item.rate)
    }
    init(name:String,quantity:Int,unit:String,price:Int,discount:Int,rate:Int){
        self.name=name;self.quantity=quantity;self.unit=unit;self.price=price;self.discount=discount;self.rate=rate
    }
    // Preserve the accepted inclusive price, even for a negotiated lot.
    static func agreed(_ name:String,_ quantity:Int,_ amount:Int,_ tax:Int,_ item:Listing?)->[BillLine] {
        let n=max(1,quantity)
        if let item {
            let product=BillLine(item,quantity:n)
            if product.total==amount+tax {return [product]}
        }
        let inclusive=amount+tax
        let inferred=amount==0 ? 0:Int((Double(tax)*10000/Double(amount)).rounded())
        let rate=tax==0 ? (item?.rate ?? 0) : inferred
        // A seller's negotiated offer is the total the buyer accepted.
        // Extract included tax rather than increasing that total.
        let included=tax==0 ? TaxConfig.includedTax(inclusive,rate):tax
        let base=inclusive-included
        let unitPrice=(base+n-1)/n
        var line=BillLine(name:item?.name ?? name,quantity:n,unit:item?.saleUnit ?? "unit",price:unitPrice,discount:unitPrice*n-base,rate:rate)
        if line.tax != included {line.fixedTax=included}
        return [line]
    }
    var fixedTax:Int?
    var chargedTax:Int {fixedTax ?? tax}
}
enum BillKind:String,Codable {
    case receipt="R",invoice="T",credit="C"
    func label(_ fr:Bool)->String {
        switch self {
        case .receipt:return fr ? "Reçu":"Receipt"
        case .invoice:return fr ? "Facture fiscale":"Tax Invoice"
        case .credit:return fr ? "Avoir":"Credit Note"
        }
    }
}
enum BillState:Int,Codable,CaseIterable {
    case draft,issued,partial,paid,cancelled
    func label(_ fr:Bool)->String {
        (fr ? ["Brouillon","Émis","Partiellement payé","Payé","Annulé"]:["Draft","Issued","Partially paid","Paid","Cancelled"])[rawValue]
    }
}
enum PayMethod:Int,Codable,CaseIterable {
    case cash,mobile,bank,card
    func label(_ fr:Bool)->String {
        (fr ? ["Espèces","Mobile money","Virement bancaire","Carte"]:["Cash","Mobile money","Bank transfer","Card"])[rawValue]
    }
}
struct BillPayment:Codable,Equatable {
    let date:Int,method:PayMethod,amount:Int
}
struct Bill:Codable,Equatable,Identifiable {
    var id=UUID().uuidString
    var seller:Int,buyer:Int,reference:String,ask:String?,category:String?
    var vendor:BillingParty,customer:BillingParty
    var kind:BillKind,lines:[BillLine],created:Int
    var french:Bool,terms:String
    var method=PayMethod.cash
    var due:Int?,withholding=0
    var country=TaxConfig.active
    var serial:Int?,number:String?,issued:Int?,cancelled:Int?
    var original:String?,originalNumber:String?
    var payments=[BillPayment]()
    var branch:String?
    var sample=false
    var paid:Int {payments.reduce(0){$0+$1.amount}}
    var subtotal:Int {lines.reduce(0){$0+$1.gross}}
    var discount:Int {lines.reduce(0){$0+$1.discount}}
    var tax:Int {lines.reduce(0){$0+$1.chargedTax}}
    var amount:Int {subtotal-discount+tax-withholding}
    var sign:Int {kind == .credit ? -1:1}
    var total:Int {sign*amount}
    var balance:Int {cancelled==nil && kind != .credit ? max(0,amount-paid):0}
    var state:BillState {
        if issued==nil {return .draft}
        if cancelled != nil {return .cancelled}
        if kind == .credit {return .issued}
        return balance==0 ? .paid:paid==0 ? .issued:.partial
    }
    var link:String {"hafi://verify/"+id}
    var refLabel:String {(ask==nil ? "Order ":"Ask ")+String(reference.prefix(8))}
    var date:Int {issued ?? created}
    var taxGroups:[(Int,Int)] {
        Dictionary(grouping:lines,by:{$0.rate}).map{($0.key,$0.value.reduce(0){$0+$1.chargedTax})}.sorted{$0.0<$1.0}
    }
    func money(_ value:Int)->String {
        let symbol=TaxConfig.countries[country]?.symbol ?? country
        return (value<0 ? "-":"")+Desk().money(abs(value)).replacingOccurrences(of:" BIF",with:" "+symbol)
    }
}

struct BillFilter:Codable {
    var status=0,seller:Int?,from:Int?,through:Int?
    static let names=["All statuses","Draft","Issued","Partially paid","Paid","Cancelled","Unpaid","Credit Notes"]
    func includes(_ bill:Bill)->Bool {
        if let seller,seller != bill.seller {return false}
        if let from,bill.date<from{return false}
        if let through,bill.date>through{return false}
        if status==6{return bill.issued != nil && bill.balance>0}
        if status==7{return bill.kind == .credit}
        return status==0 || status==bill.state.rawValue+1
    }
}
extension Market {
    var documents:[Bill] {get{documentStore ?? []} set{documentStore=newValue}}
}

// The only write boundary for fiscal documents in this local preview.
// Replace with authenticated server transactions before multi-device use.
enum InvoiceService {
    static func list(_ m:Market,sales:Bool,filter:BillFilter=BillFilter())->[Bill] {
        m.documents.filter{(sales ? $0.seller==m.current:($0.buyer==m.current && $0.issued != nil)) && filter.includes($0)}.map{refreshed(m,$0)}.sorted{$0.date>$1.date}
    }
    static func get(_ m:Market,_ id:String)->Bill? {
        m.documents.first{$0.id==id && ($0.seller==m.current || ($0.buyer==m.current && $0.issued != nil))}
    }
    static func verify(_ m:Market,_ link:String)->Bill? {
        guard let url=URL(string:link),url.scheme=="hafi",url.host=="verify",
              let bill=get(m,url.lastPathComponent),bill.issued != nil,bill.link==link else{return nil}
        return bill
    }
    static func unbilled(_ m:Market)->[Record] {
        m.records.filter{r in r.seller==m.current && r.buyer != m.current && r.cancelled != true && !m.documents.contains{$0.reference==(r.askID ?? r.id)}}
    }
    private static func draft(_ m:inout Market,seller:Int,buyer:Int,reference:String,ask:String?,category:String?,lines:[BillLine],today:Int,sample:Bool=false,branch:String?=nil)->String? {
        guard seller != buyer,m.members.indices.contains(seller),m.members.indices.contains(buyer),!lines.isEmpty else{return nil}
        if let existing=m.documents.first(where:{$0.reference==reference && $0.seller==seller}) {return existing.id}
        var provider=m.members[seller]
        provider.profile=ShopService.provider(m,seller,branch ?? WalletService.primary)
        let profile=provider.profile.billing
        var bill=Bill(seller:seller,buyer:buyer,reference:reference,ask:ask,category:category,vendor:BillingParty(provider),customer:BillingParty(m.members[buyer]),kind:profile.qualified ? .invoice:.receipt,lines:lines,created:today,french:profile.french,terms:profile.terms)
        if !profile.qualified {bill.vendor.tin=""}
        bill.branch=branch
        bill.sample=sample
        m.documents.insert(bill,at:0)
        return bill.id
    }
    @discardableResult static func manual(_ m:inout Market,order:String,today:Int=Days.today)->String? {
        guard let r=unbilled(m).first(where:{$0.id==order}) else{return nil}
        let lines=r.billingLines ?? BillLine.agreed(r.item,1,r.amount,r.tax,nil)
        return draft(&m,seller:r.seller,buyer:r.buyer,reference:r.askID ?? r.id,ask:r.askID,category:r.category,lines:lines,today:today,sample:r.sample)
    }
    @discardableResult static func accepted(_ m:inout Market,order:Int,quote:Int,today:Int=Days.today)->Bool {
        guard m.desk.orders.indices.contains(order) else{return false}
        let r=m.desk.orders[order]
        guard r.pending,r.quotes.indices.contains(quote),r.key != nil else{return false}
        let q=r.quotes[quote]
        guard let seller=q.seller,m.members.indices.contains(seller),!ChatService.blocked(m,seller) else{return false}
        let product=m.members[seller].profile.listings.first{$0.id==q.listingID}
        let tax=q.tax ?? 0
        let lines=BillLine.agreed(r.label,r.amount,q.total-tax,tax,product)
        return OrderService.acceptOffer(&m,request:order,quote:quote,lines:lines,listing:product)
    }
    static func paidOrder(_ m:inout Market,_ o:Trade,day:Int)->String? {
        let viewer=m.current
        defer{m.current=viewer}
        m.current=o.seller
        guard let id=draft(&m,seller:o.seller,buyer:o.buyer,reference:o.reference,ask:o.ask,category:o.category,lines:o.lines,today:day,sample:o.sample,branch:o.walletShop),
              issue(&m,id,method:o.payment.method.billing,today:day) else{return nil}
        if o.total>0 && !pay(&m,id,amount:o.total,method:o.payment.method.billing,today:day){return nil}
        return id
    }
    static func canReopen(_ m:Market,_ r:Request)->Bool {
        guard let key=r.key else{return true}
        return !m.trades.contains{$0.ask==key} && !m.documents.contains{$0.ask==key && $0.issued != nil}
    }
    static func withdraw(_ m:inout Market)->Bool {
        guard let r=m.desk.selected,canReopen(m,r) else{return false}
        if let key=r.key {let buyer=m.current;m.documents.removeAll{$0.buyer==buyer && $0.ask==key && $0.issued==nil}}
        return true
    }
    private static func stamp(_ m:Market,_ bill:inout Bill,_ day:Int) {
        let serial=(m.documents.filter{$0.seller==bill.seller && $0.kind==bill.kind}.compactMap{$0.serial}.max() ?? 0)+1
        let shop=ShopService.code(m,bill.seller,bill.branch ?? WalletService.primary)
        bill.serial=serial;bill.issued=day
        bill.number="HAFI-\(shop)-\(bill.kind.rawValue)-\(Days.parts(day).year)-"+String(format:"%06d",serial)
    }
    static func refreshed(_ m:Market,_ bill:Bill)->Bill {
        guard bill.issued==nil else{return bill}
        var copy=bill
        var vendor=m.members[bill.seller]
        vendor.profile=ShopService.provider(m,bill.seller,bill.branch ?? WalletService.primary)
        let profile=vendor.profile.billing
        copy.vendor=BillingParty(vendor);copy.customer=BillingParty(m.members[bill.buyer])
        copy.kind=profile.qualified ? .invoice:.receipt
        if !profile.qualified {copy.vendor.tin=""}
        copy.french=profile.french;copy.terms=profile.terms
        return copy
    }
    @discardableResult static func issue(_ m:inout Market,_ id:String,method:PayMethod,due:Int?=nil,withholding:Int=0,terms:String?=nil,today:Int=Days.today)->Bool {
        guard let i=m.documents.firstIndex(where:{$0.id==id}),m.documents[i].seller==m.current,
              m.documents[i].issued==nil,(due ?? today)>=today,withholding>=0,withholding<=m.documents[i].amount else{return false}
        var bill=refreshed(m,m.documents[i])
        bill.due=due;bill.withholding=withholding;bill.method=method
        if let terms {bill.terms=terms}
        stamp(m,&bill,today)
        m.documents[i]=bill
        if let j=m.records.firstIndex(where:{($0.askID ?? $0.id)==bill.reference}) {m.records[j].issued=true}
        return true
    }
    @discardableResult static func pay(_ m:inout Market,_ id:String,amount:Int,method:PayMethod,today:Int=Days.today)->Bool {
        guard let i=m.documents.firstIndex(where:{$0.id==id}) else{return false}
        let bill=m.documents[i]
        guard bill.seller==m.current,let issued=bill.issued,today>=issued,amount>0,amount<=bill.balance else{return false}
        m.documents[i].payments.append(BillPayment(date:today,method:method,amount:amount))
        return true
    }
    @discardableResult static func credit(_ m:inout Market,_ id:String,today:Int=Days.today)->String? {
        guard let i=m.documents.firstIndex(where:{$0.id==id}) else{return nil}
        let original=m.documents[i]
        if m.trades.contains(where:{$0.bill==id && $0.stage != .refunded}) {return nil}
        guard original.seller==m.current,original.kind != .credit,original.cancelled==nil,let day=original.issued,today>=day else{return nil}
        var note=original
        note.id=UUID().uuidString;note.original=id;note.originalNumber=original.number
        note.kind = .credit;note.due=nil;note.created=today;note.payments=[];note.vendor.tin=""
        stamp(m,&note,today)
        m.documents[i].cancelled=today
        m.documents.insert(note,at:0)
        return note.id
    }
    static func entries(_ m:Market,_ range:ClosedRange<Int>,sales:Bool)->[Record] {
        list(m,sales:sales).compactMap{b in
            guard var date=b.issued else{return nil}
            if let order=m.trades.first(where:{$0.bill==(b.original ?? b.id)}) {
                guard let completed=order.completed else{return nil}
                if b.kind != .credit {date=OrderService.day(completed)}
            }
            guard range.contains(date) else{return nil}
            return Record(id:b.id,buyer:b.buyer,seller:b.seller,provider:b.vendor.shop,area:b.vendor.address,item:b.lines[0].name+(m.trades.first{$0.bill==(b.original ?? b.id)}?.periodLabel.map{" · "+$0} ?? ""),date:date,amount:(b.subtotal-b.discount)*b.sign,tax:b.tax*b.sign,issued:true,sample:b.sample,category:b.category,billingLines:b.lines,withheld:b.withholding*b.sign)
        }
    }
    static func problem(_ m:inout Market,_ id:String)->String? {
        guard let b=get(m,id),b.buyer==m.current,b.issued != nil,!ChatService.blocked(m,b.seller) else{return nil}
        let previous=m.desk.current
        defer {m.desk.current=previous}
        if let index=m.desk.orders.firstIndex(where:{$0.key==b.reference}),let q=m.desk.orders[index].quotes.firstIndex(where:{$0.seller==b.seller}){
            m.desk.current=index
            return ChatService.open(&m,q)
        }
        var quote=Quote(shop:b.vendor.shop,total:b.amount,minutes:0,seller:b.seller,availability:Days.text(b.date))
        quote.thread=UUID().uuidString
        let request=Request(part:"\(b.number ?? b.reference) · "+b.lines[0].name,amount:1,area:b.vendor.address,due:3,quotes:[quote],chosen:0,collected:true,key:b.reference,category:b.category,date:b.date)
        m.desk.orders.append(request)
        return quote.thread
    }
}
