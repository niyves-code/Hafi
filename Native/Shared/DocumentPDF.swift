import Foundation
import HafiKernel

// QR Model 2, version 3-L, byte mode. The payload is always the fixed-length
// private document link. No identity, phone or amount is encoded in the QR.
enum VerificationQR {
    static func matrix(_ payload:String)->[[Bool]] {
        guard payload.utf8.count<=53 else{return []}
        var bits=[Int]()
        func append(_ v:Int,_ n:Int){for i in (0..<n).reversed(){bits.append(v>>i & 1)}}
        append(4,4);append(payload.utf8.count,8)
        for c in payload.utf8 {append(Int(c),8)}
        append(0,4)
        var pad=true
        while bits.count<440 {append(pad ? 236:17,8);pad.toggle()}
        var data=[Int]()
        for i in stride(from:0,to:440,by:8){data.append(bits[i..<(i+8)].reduce(0){2*$0+$1})}
        func mul(_ a:Int,_ b:Int)->Int{
            var result=0,x=a,y=b
            while y>0 {
                if y&1==1 {result ^= x}
                x <<= 1;if x&256 != 0{x ^= 0x11d}
                y >>= 1
            }
            return result
        }
        var gen=[1],root=1
        for _ in 0..<15{
            var next=gen+[0]
            for i in gen.indices{next[i+1] ^= mul(gen[i],root)}
            gen=next;root=mul(root,2)
        }
        var ecc=[Int](repeating:0,count:15)
        for c in data{
            let factor=c ^ ecc.removeFirst()
            ecc.append(0)
            for i in ecc.indices{ecc[i] ^= mul(factor,gen[i+1])}
        }
        for c in ecc{append(c,8)}
        let n=29
        var modules=Array(repeating:Array(repeating:-1,count:n),count:n)
        func mark(_ x:Int,_ y:Int,_ dark:Bool){
            if (0..<n).contains(x) && (0..<n).contains(y){modules[y][x]=dark ? 1:0}
        }
        for i in 0..<n {mark(6,i,i%2==0);mark(i,6,i%2==0)}
        for (cx,cy) in [(3,3),(25,3),(3,25)] {
            for y in -4...4 {for x in -4...4 {
                let d=max(abs(x),abs(y));mark(cx+x,cy+y,d != 2 && d != 4)
            }}
        }
        for y in -2...2 {for x in -2...2 {mark(22+x,22+y,max(abs(x),abs(y)) != 1)}}
        // Format information for L / mask 0.
        func f(_ i:Int)->Bool {(0x77c4>>i)&1==1}
        for i in 0..<6 {mark(8,i,f(i))}
        mark(8,7,f(6));mark(8,8,f(7));mark(7,8,f(8))
        for i in 9..<15 {mark(14-i,8,f(i))}
        for i in 0..<8 {mark(n-1-i,8,f(i))}
        for i in 8..<15 {mark(8,n-15+i,f(i))}
        mark(8,n-8,true)
        var k=0,up=true,right=n-1
        while right>0{
            if right==6{right-=1}
            for v in 0..<n {
                let y=up ? n-1-v:v
                for x in [right,right-1] where modules[y][x]<0 {
                    modules[y][x]=(k<bits.count ? bits[k]:0) ^ ((x+y)%2==0 ? 1:0)
                    k+=1
                }
            }
            right-=2;up.toggle()
        }
        return modules.map{$0.map{$0==1}}
    }
}

extension Bill {
    func localizedDate(_ day:Int,_ fr:Bool)->String {
        let d=Days.parts(day)
        let months=fr ? ["janv.","févr.","mars","avr.","mai","juin","juil.","août","sept.","oct.","nov.","déc."]:Days.months
        return "\(d.day) \(months[d.month-1]) \(d.year)"
    }
    func ref(_ fr:Bool)->String {
        let label=ask==nil ? (fr ? "Commande":"Order"):(fr ? "Demande":"Ask")
        return label+" #"+String(reference.prefix(12))
    }
    func paymentLabel(_ fr:Bool)->String {
        if kind == .credit {return fr ? "Crédit":"Credit"}
        if state == .issued {return fr ? "Impayé":"Unpaid"}
        return state.label(fr)
    }
    func unitName(_ unit:String,_ fr:Bool)->String {
        guard fr else{return unit}
        if unit.hasSuffix(" days"){return unit.replacingOccurrences(of:" days",with:" jours")}
        return ["item":"article","hour":"heure","day":"jour","week":"semaine","month":"mois","year":"an"][unit] ?? unit
    }
    func summary(_ fr:Bool)->[(String,String)] {
        var rows=[(fr ? "Sous-total":"Subtotal",money(sign*subtotal)),(fr ? "Remise totale":"Total discount",money(-sign*discount))]
        for (rate,value) in taxGroups {
            let title=kind == .invoice ? (fr ? "TVA":"VAT"):(fr ? "Taxe":"Tax")
            rows.append((title+" · "+TaxConfig.rateLabel(rate),money(sign*value)))
        }
        if withholding>0 {rows.append((fr ? "Retenue à la source":"Withholding tax",money(-sign*withholding)))}
        rows.append((fr ? "Total général":"Grand total",money(total)))
        return rows
    }
    var fileName:String {(number ?? "Hafi-Draft")+".pdf"}
}

// A single portable vector PDF renderer for iOS and Android. Standard PDF
// Helvetica with WinAnsi covers the French and English document labels.
enum DocumentPDF {
    private static func literal(_ text:String)->String {
        var result=""
        for c in text.precomposedStringWithCanonicalMapping.unicodeScalars {
            let n=Int(c.value)
            if n>=32 && n<127 {
                if [40,41,92].contains(n){result+="\\"}
                result.append(Character(c))
            }else if n>=160 && n<=255 {result+="\\"+String(n,radix:8)}
            else {result += [8217:"'",8216:"'",8211:"-",8212:"-",8230:"...",339:"oe",10:" "][n] ?? "?"}
        }
        return result
    }
    private static func wrap(_ text:String,_ limit:Int)->[String] {
        var lines=[String]()
        for paragraph in text.components(separatedBy:"\n"){
            var line=""
            for word in paragraph.split(separator:" ") {
                if !line.isEmpty && line.count+word.count+1>limit {lines.append(line);line=""}
                var rest=word
                while rest.count>limit {lines.append(String(rest.prefix(limit)));rest=rest.dropFirst(limit)}
                line+=(line.isEmpty ? "":" ")+rest
            }
            lines.append(line)
        }
        return lines
    }
    static func render(_ b:Bill,french fr:Bool)->Data {
        func t(_ en:String,_ french:String)->String {fr ? french:en}
        let ink="0.055 0.128 0.211",accent="0.01 0.35 0.29",muted="0.29 0.36 0.42",light="0.93 0.95 0.96"
        var ops="",y=0
        func box(_ x:Int,_ top:Int,_ width:Int,_ height:Int,_ color:String) {
            ops+="\(color) rg \(x) \(-top-height) \(width) \(height) re f\n"
        }
        func text(_ label:String,_ x:Int,_ top:Int,_ width:Int,_ font:Int=11,_ bold:Bool=false,_ color:String?=nil,_ right:Bool=false) {
            let scale=label.reduce(0.0){sum,ch in
                sum+(" ilI.,:;'|".contains(ch) ? 0.30:"MWmw@%".contains(ch) ? 0.91:ch.isUppercase ? 0.74:0.568)
            }
            let size=min(Double(font),Double(width)/max(1,scale))
            let left=right ? x+width-Int(scale*size):x
            ops+="\(color ?? ink) rg BT /\(bold ? "B":"A") \(size) Tf \(left) \(-top) Td (\(literal(label))) Tj ET\n"
        }
        func rule(_ position:Int){box(34,position,527,1,light)}
        let header=b.kind.label(fr).uppercased()
        text(b.vendor.shop,34,55,300,23,true)
        text(header,340,55,221,21,true,ink,true)
        text("HAFI    /    "+(TaxConfig.countries[b.country]?.currency ?? b.country),35,77,260,10,true,accent)
        box(34,91,527,2,ink)
        let status=b.state.label(fr).uppercased()
        box(433,107,128,27,light);text(status,445,125,104,12,true,accent)
        y=122
        func meta(_ name:String,_ value:String) {
            text(name,34,y,98,10,true,muted);text(value,140,y,284,11,true);y+=18
        }
        meta(t("Document no.","N° de document"),b.number ?? t("Unnumbered draft","Brouillon sans numéro"))
        meta(t("Issue date","Date d'émission"),b.issued.map{b.localizedDate($0,fr)} ?? "—")
        if let due=b.due {meta(t("Due date","Échéance"),b.localizedDate(due,fr))}
        meta(t("Reference","Référence"),b.ref(fr))
        if let original=b.originalNumber {meta(t("Applies to","Document lié"),original)}
        rule(y);y+=23
        var left=[b.vendor.shop,b.vendor.name,b.vendor.phone,b.vendor.address]
        var right=[b.customer.name,b.customer.phone]
        if b.kind == .invoice {left.append("TIN "+b.vendor.tin+" · "+t("VAT registered","Assujetti à la TVA"))}
        if !b.customer.tin.isEmpty {right.append("TIN "+b.customer.tin)}
        for (title,x) in [(t("SELLER","VENDEUR"),34),(t("BUYER","ACHETEUR"),317)] {text(title,x,y,210,10,true,accent)}
        y+=19
        for i in 0..<max(left.count,right.count) {
            if i<left.count {text(left[i],34,y,265,i==0 ? 13:11,i==0)}
            if i<right.count {text(right[i],317,y,243,i==0 ? 13:11,i==0)}
            y+=16
        }
        y+=6
        let x=[40,194,229,279,345,401,443,497,560]
        let columns=[t("Item","Article"),t("Qty","Qté"),t("Unit","Unité"),t("Unit price","Prix unit."),t("Discount","Remise"),t("Rate","Taux"),t("Tax","Taxe"),t("Total","Total")]
        box(34,y,527,26,light)
        for i in columns.indices {text(columns[i],x[i],y+17,x[i+1]-5-x[i],9,true,nil,i>0)}
        y+=45
        func number(_ n:Int)->String {String(b.money(n).split(separator:" ").dropLast().joined(separator:" "))}
        for line in b.lines {
            let parts=wrap(line.name,26)
            let row=[parts[0],String(line.quantity),b.unitName(line.unit,fr),number(line.price),number(line.discount),TaxConfig.rateLabel(line.rate),number(line.chargedTax),number(line.net+line.chargedTax)]
            for i in row.indices {text(row[i],x[i],y,x[i+1]-5-x[i],10,i==0 || i==7,nil,i>0)}
            for name in parts.dropFirst(){y+=13;text(name,x[0],y,149,10,true)}
            rule(y+12);y+=32
        }
        y+=5
        let totals=b.summary(fr)
        for (i,pair) in totals.enumerated(){
            let main=i==totals.count-1
            if main{box(248,y-15,313,24,light)}
            text(pair.0,257,y,142,main ? 13:11,main)
            text(pair.1,402,y,151,main ? 13:11,true,main ? accent:ink,true)
            y+=23
        }
        rule(y);y+=20
        let methods=b.payments.isEmpty ? [b.method]:PayMethod.allCases.filter{method in b.payments.contains{$0.method==method}}
        text(methods.map{$0.label(fr)}.joined(separator:", ")+" · "+b.paymentLabel(fr),34,y,210,10,true)
        text(t("Paid","Payé")+"  "+b.money(b.paid),253,y,132,10,true)
        text(t("Balance due","Solde dû")+"  "+b.money(b.balance),390,y,166,11,true,accent,true)
        y+=13;rule(y);y+=18
        let qrStart=y
        if b.issued != nil {
            let qr=VerificationQR.matrix(b.link)
            for (r,row) in qr.enumerated(){for (c,dark) in row.enumerated() where dark {box(41+c*3,y+r*3,3,3,"0 0 0")}}
        }
        if b.kind == .invoice {
            let system=TaxConfig.countries[b.country]?.system ?? ""
            text(t("Tax authority validation","Validation par l'administration fiscale")+" · "+system,146,y+13,408,12,true)
            text(t("Registration number · Registration date · Signature","Numéro d'enregistrement · Date d'enregistrement · Signature"),146,y+33,410,10,false,muted)
            text(t("Coming soon","Bientôt disponible"),146,y+50,390,11,true,accent)
        }
        text(b.issued==nil ? t("Draft · Not issued","Brouillon · Non émis"):t("Scan to check this document in Hafi.","Scannez pour vérifier ce document dans Hafi."),146,y+77,406,10,true)
        y+=111
        if !b.terms.isEmpty {
            text(t("Notes and terms","Notes et conditions"),34,y,450,11,true);y+=16
            for line in wrap(b.terms,89){text(line,34,y,525,10);y+=14}
        }
        let height=max(842,y+52)
        text(t("Local preview · No fiscal submission","Aperçu local · Aucun envoi fiscal"),34,height-22,510,9,false,muted)
        let stream="q 1 0 0 1 0 \(height) cm\n"+ops+"Q\n"
        let annotation=b.issued==nil ? "":"/Annots [7 0 R]"
        var objects=["<< /Type /Catalog /Pages 2 0 R >>","<< /Type /Pages /Kids [3 0 R] /Count 1 >>",
                     "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 595 \(height)] /Resources << /Font << /A 4 0 R /B 5 0 R >> >> /Contents 6 0 R \(annotation) >>",
                     "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>",
                     "<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica-Bold /Encoding /WinAnsiEncoding >>",
                     "<< /Length \(stream.utf8.count) >>\nstream\n"+stream+"endstream"]
        if b.issued != nil {objects.append("<< /Type /Annot /Subtype /Link /Rect [34 \(height-qrStart-90) 133 \(height-qrStart+5)] /Border [0 0 0] /A << /S /URI /URI (\(literal(b.link))) >> >>")}
        var pdf="%PDF-1.4\n",offsets=[Int]()
        for (i,obj) in objects.enumerated(){offsets.append(pdf.utf8.count);pdf+="\(i+1) 0 obj\n\(obj)\nendobj\n"}
        let start=pdf.utf8.count
        pdf+="xref\n0 \(objects.count+1)\n0000000000 65535 f \n"
        for off in offsets{pdf+=String(format:"%010d",off)+" 00000 n \n"}
        pdf+="trailer\n<< /Size \(objects.count+1) /Root 1 0 R >>\nstartxref\n\(start)\n%%EOF\n"
        return Data(pdf.utf8)
    }
}
