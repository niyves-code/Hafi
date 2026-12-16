import Foundation

struct Attachment:Codable,Equatable {
    var file:String, hint:String
    var itemKey: String?
}

struct AskDraft:Codable,Equatable {
    var text="",category="Other",address="",quantity="",low="",high=""
    var urgency=3, language=0
    var photos=[Attachment]()
    var manual=Set<String>(), suggested=Set<String>()
    var question="",answer="", reviewed=""
    var needsArea: Bool?
    var itemKey: String?
    var unit: String?
    var target:Int? {didSet{if target != oldValue {targetShop=nil}}}
    var targetShop:String?
    var query:String {text+" "+answer}
    var productQuery: String {
        let typed = AIService.redacted(query)
        return typed.isEmpty ? itemKey ?? "" : typed
    }
    var fingerprint: String { AIService.redacted(query) + photos.map { $0.file }.joined() }
    var count:Int {min(9999,max(1,Int(quantity) ?? 1))}
    var budget:String {
        let money=Desk().money
        let min=Int(low).map(money),max=Int(high).map(money)
        if let min,let max{return min+" – "+max}
        if let min{return "From "+min}
        if let max{return "Up to "+max}
        return ""
    }
    mutating func edit(_ key:String){
        manual.insert(key);suggested.remove(key);target=nil
    }
    func label(_ key:String)->String {suggested.contains(key) ? key+" · AI suggested":key}
    var problem:String? {
        if !question.isEmpty { return question }
        if (itemKey ?? "").isEmpty && query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return "Describe a good or service first."
        }
        if !quantity.isEmpty && !(1...9999).contains(Int(quantity) ?? 0) {return "Enter a quantity from 1 to 9,999."}
        for v in [low,high] where !v.isEmpty {
            if !(0...999999999).contains(Int(v) ?? -1){return "Use whole BIF amounts up to 999,999,999."}
        }
        if let a=Int(low),let b=Int(high),a>b{return "Minimum budget exceeds maximum."}
        return nil
    }
}

// Deterministic preview. Only scoped history and public offers reach matching.
// A future implementation should delegate to an authenticated server, never ship keys.
enum AIService {
    static let languages=["English","Français","Kiswahili","Kirundi"]
    static let locales=["en-US","fr-FR","sw-KE","rn-BI"]
    static let groups:[(String,String)]=[
        ("Electrical","socket sockets electrician electric electrical electricity outlet switch wiring prise prises electricien courant umuyagankuba umuriro amatara isoketi stima umeme soketi"),
        ("Plumbing","plumber plumbing tap leak pipe faucet robinet fuite plombier tuyau maji bomba mabomba amazi umuringoti"),
        ("Mobile & data","airtime data bundle bundles internet credit forfait recharge unites lumitel econet safaricom airtel salio vocha kifurushi vifurushi amayunite amaunite amajwi megas interineti"),
        ("Phone repair","screen phone display telephone ecran simu kioo telefone terefone igendanwa"),
        ("Mechanic","mechanic mechanics garage brake engine moteur panne mecanicien frein injini gari imodoka umukanishi"),
        ("Transport","transport moto taxi ride rides boda bodaboda bus delivery trip livraison course trajet usafiri safari pikipiki usafirishaji itike urugendo imoto gutwara"),
        ("Building materials","cement ciment sima saruji pvc bricks sand sable matofali amatafari isima"),
        (
            "Groceries",
            "food rice beans flour milk eggs riz haricots lait farine chakula mchele maharage unga umuceri ibiharage amata ifu maziwa oeufs amagi mayai mango mangoes mangue mangues maembe imyembe"
        ),
        ("Beauty","hair salon braiding braids haircut coiffure tresses cheveux nywele imishatsi"),
        ("Equipment","equipment mixer équipement materiel vifaa"),
        ("Cleaning","cleaner cleaning nettoyage ménage menage usafi isuku"),
        ("Other", ""),
    ]
    static let categories=groups.map{$0.0}
    static func clean(_ s:String)->String {
        String(s.lowercased().folding(options:.diacriticInsensitive,locale:Locale(identifier:"en_US_POSIX")).map{$0.isLetter || $0.isNumber ? $0:" "}).split(separator:" ").joined(separator:" ")
    }
    static func category(_ s: String) -> String {
        let tokens = Set(clean(s).split(separator: " "))
        if !tokens.isDisjoint(with: [
            "mechanic", "mechanics", "garage", "mecanicien", "umukanishi", "engine", "injini", "brake", "panne",
        ]) {
            return "Mechanic"
        }
        if !tokens.isDisjoint(with: ["motorbike", "moto", "car", "pikipiki", "bagari", "voiture", "motorcycle"]),
            !tokens.isDisjoint(with: ["fix", "repair", "fundi", "reparer", "kutengeneza", "gukora"])
        {
            return "Mechanic"
        }
        if tokens.contains("car") && tokens.contains("rental") { return "Transport" }
        if tokens.contains("pvc") { return "Building materials" }
        if !tokens.isDisjoint(with: ["umeme", "socket", "prise", "electricien", "umuriro"]) { return "Electrical" }
        if !tokens.isDisjoint(with: ["taxi", "ride", "transport", "usafiri", "gutwara"]) { return "Transport" }
        return groups.first { !tokens.isDisjoint(with: $0.1.split(separator: " ")) }?.0 ?? "Other"
    }
    // Don't price a different product just because the shop sells both.
    static func compatible(_ query:String,with listing:String,category:String)->Bool {
        let families:[String]
        switch category {
        case "Groceries":
            families = [
                "rice riz umuceri mchele", "beans ibiharage haricots maharage", "milk lait amata maziwa",
                "flour farine ifu unga", "eggs oeufs amagi mayai", "mango mangoes mangue mangues maembe imyembe",
            ]
        case "Building materials":families=["cement ciment sima saruji isima","pvc","bricks matofali amatafari","sand sable"]
        case "Mobile & data":
            families = [
                "airtime credit recharge unites salio vocha amayunite amaunite",
                "data internet bundle bundles forfait kifurushi vifurushi megas interineti",
            ]
        case "Transport":families=["taxi car voiture","moto motorbike boda pikipiki","bus"]
        default:return true
        }
        let words=Set(clean(query).split(separator:" ")),product=Set(clean(listing).split(separator:" "))
        let requested=families.map{$0.split(separator:" ")}.filter{!words.isDisjoint(with:$0)}
        return requested.isEmpty || requested.contains{!product.isDisjoint(with:$0)}
    }
    // Both clients downsample the attached picture. This deliberately simple mock
    // uses a filename clue or the dominant palette, never sends the photo anywhere.
    static func imageHint(_ name:String,red:Int,green:Int,blue:Int)->String {
        let clue=category(name)
        if clue != "Other" {return clue}
        if green > red + 60 && green > blue + 60 { return "Groceries" }
        if blue > red + 60 && blue > green + 60 { return "Plumbing" }
        return "Other"
    }

    static func photo(file: String, name: String, red: Int, green: Int, blue: Int) -> Attachment {
        let category = imageHint(name, red: red, green: green, blue: blue)
        // Palette is only a category hint. A file clue identifies a specific item.
        return Attachment(file: file, hint: category, itemKey: LocalAIProvider.item(in: name))
    }

    static func redacted(_ text: String) -> String {
        text.replacingOccurrences(
            of: #"[-+]?\d{1,2}\.\d+\s*[,; ]\s*[-+]?\d{1,3}\.\d+"#, with: "",
            options: .regularExpression
        ).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // GPS is rounded on device before it ever reaches a draft or the renderer.
    static func coarseArea(_ latitude: Double, _ longitude: Double) -> String {
        String(format: "%.2f, %.2f", locale: Locale(identifier: "en_US_POSIX"), latitude, longitude)
    }

    static func publicArea(_ value: String) -> String {
        let parts = value.split(separator: ",").compactMap { Double($0.trimmingCharacters(in: .whitespaces)) }
        if parts.count == 2, (-90...90).contains(parts[0]), (-180...180).contains(parts[1]) {
            return coarseArea(parts[0], parts[1])
        }
        return redacted(value)
    }

    static func suggest(_ d: inout AskDraft, provider: any AIProvider = LocalAIProvider()) {
        let text = redacted(d.query)
        // Migrate pre-suggestion drafts without overwriting a buyer-entered budget.
        for (key, value) in [("Location", d.address), ("Minimum budget", d.low), ("Maximum budget", d.high)] {
            if !value.isEmpty && !d.suggested.contains(key) { d.manual.insert(key) }
        }
        let photos = d.photos.map { AskInput.PhotoClue(category: $0.hint, item: $0.itemKey) }
        var result = provider.understand(AskInput(text: text, photos: photos))
        if result.category == "Other", let hint = d.photos.first(where: { $0.hint != "Other" }) {
            result.category = hint.hint
        }
        d.itemKey = result.itemKey
        d.unit = result.unit
        d.suggested = []
        func fill<T>(_ key: String, _ path: WritableKeyPath<AskDraft, T>, _ value: T, _ inferred: Bool) {
            guard !d.manual.contains(key) else { return }
            d[keyPath: path] = value
            if inferred { d.suggested.insert(key) }
        }
        fill("Category", \.category, result.category, result.category != "Other")
        fill("Quantity", \.quantity, result.quantity.map(String.init) ?? "", result.quantity != nil)
        fill("Location", \.address, result.location ?? "", result.location != nil)
        fill("Urgency", \.urgency, result.urgency, result.urgency != 3)
        fill("Minimum budget", \.low, result.minimum.map(String.init) ?? "", result.minimum != nil)
        fill("Maximum budget", \.high, result.maximum.map(String.init) ?? "", result.maximum != nil)
        if !publicArea(d.address).isEmpty {
            result.missing.removeAll { $0 == .neighbourhood }
        } else if !result.missing.contains(.neighbourhood) {
            result.missing.append(.neighbourhood)
        }
        if d.category != "Mobile & data" { result.missing.removeAll { $0 == .network } }
        let words = Set(clean(text).split(separator: " "))
        let language: Int
        if !words.isDisjoint(with: ["besoin", "cherche", "je", "une", "forfait", "credit", "prise", "riz", "ciment"]) {
            language = 1
        } else if !words.isDisjoint(with: ["nahitaji", "nataka", "simu", "salio", "leo", "umeme", "mchele"]) {
            language = 2
        } else if !words.isDisjoint(with: ["ndashaka", "nkeneye", "ubu", "amayunite", "umuyagankuba", "umuceri"]) {
            language = 3
        } else {
            language = languages.indices.contains(d.language) ? d.language : 0
        }
        d.needsArea = result.missing.first == .neighbourhood
        switch result.missing.first {
        case .item:
            d.question =
                [
                    "What item or service do you need?", "Quel produit ou service vous faut-il ?",
                    "Unahitaji bidhaa au huduma gani?", "Ukeneye ikihe kidandazwa canke serivisi?",
                ][language]
        case .network:
            d.question = ["Which network?", "Quel réseau ?", "Mtandao gani?", "Ku ruhe rubuga?"][language]
        case .neighbourhood:
            d.question = ["Which neighbourhood?", "Quel quartier ?", "Mtaa gani?", "Mu kihe gisagara?"][language]
        case nil: d.question = ""
        }
        if d.reviewed != d.fingerprint { d.target = nil }
        d.reviewed = d.fingerprint
    }
    static func describe(_ item:Listing,area:String)->(String,String) {
        let name=item.name.trimmingCharacters(in:.whitespacesAndNewlines)
        let photo=item.photo.map{" See the attached photo for an example (\($0.hint.lowercased()))."} ?? ""
        let intro=item.service ? "Book \(name) in \(area).":"\(name) for pickup in \(area)."
        let text:String
        switch (item.service,category(name)) {
        case (true,"Electrical"):text="Tell us what stopped working and where. We’ll check the fault and agree on parts and labour before repairs."
        case (true,"Transport"):text="Share your pickup point, destination and preferred time. We’ll confirm the fare before your trip."
        case (true,"Mechanic"):text="Send the vehicle model and symptoms. We’ll agree on diagnostics, parts and labour before work begins."
        case (true,"Mobile & data"):text="Confirm the network and amount you need. Check the number and bundle details before activation."
        case (true,"Plumbing"):text="Describe the leak or fitting and send a photo if possible. We’ll confirm the visit and parts needed."
        case (true,_):text="Tell us what you need and your preferred time. We’ll confirm the scope and final price before starting."
        case (false,_):text="Tell us the quantity you need. We’ll confirm stock, total price and a convenient collection time before you travel."
        }
        return (intro,intro+" "+text+photo)
    }
    static func summary(_ report:Summary,previous:Summary,sales:Bool)->String {
        let totals=Dictionary(grouping:report.entries,by:{$0.category ?? category($0.item)}).mapValues{$0.reduce(0){$0+$1.total}}
        guard let best=totals.max(by:{$0.value<$1.value}) else{return "No completed transactions this period."}
        var result=(sales ? "Top sales":"Most spent")+" · "+best.key+" ("+Desk().money(best.value)+")."
        if let booking=report.entries.first(where:{$0.item.contains(" · ") && $0.total>0}){
            result+=" "+booking.item+" · "+ServiceRate.money(booking.total)+"."
        }
        if previous.total>0 {
            let percent=Int(((Double(report.total)/Double(previous.total)-1)*100).rounded())
            result+=" Total "+(percent==0 ? "unchanged":"\(abs(percent))% "+(percent>0 ? "higher":"lower"))+" vs. "+previous.label+"."
        }
        return result
    }
}

struct Match {
    var quote:Quote, score:Double, days:Int
    var warning:String?
}
extension AIService {
    static func match(_ draft:AskDraft,offers:[(Int,Provider,Listing,Double)],history:[Record],asks:[Request],today:Int,market:Market)->[Match] {
        var result=[Match]()
        let query = Set(clean(draft.productQuery).split(separator: " ").filter { $0.count >= 3 })
        let prior=history.filter{($0.category ?? category($0.item))==draft.category}
        for (seller,p,item,base) in offers where item.enabled {
            let common=query.intersection(clean(item.name).split(separator:" "))
            guard category(item.name)==draft.category, draft.category != "Other" || !common.isEmpty else{continue}
            guard compatible(draft.productQuery, with: item.name, category: draft.category) else { continue }
            let duration=item.suggestedRate(draft.query,count:draft.count)
            if item.timed && duration==nil {continue}
            if draft.query.lowercased().contains("rental") && !item.name.lowercased().contains("rental"){continue}
            var wait=item.bookable ? (0..<7).first{p.open(today+$0)} ?? 7 : 7
            if let (rate,n)=duration,item.bookable {
                let booking=Trade(buyer:market.current,seller:seller,service:true,products:[],listingIDs:[item.id],duration:rate,periods:n)
                let clock=today==Days.today ? OrderService.now:Double(today*86400)
                wait=BookingCalendar.slots(market,booking,now:clock).first.map{min(7,$0/24-today)} ?? 7
            }
            let available=wait==0 ? "Today" : wait==7 ? "Unavailable":Days.text(today+wait)
            let invoiceLine:BillLine
            if let (r,n)=duration {
                guard let line=r.line(item.name,start:(today+wait)*24,count:n) else{continue}
                invoiceLine=line
            }else{invoiceLine=BillLine(item,quantity:draft.count)}
            let cost=invoiceLine.total
            let records=prior.filter{$0.seller==seller}
            let best=records.first{$0.cancelled != true && ($0.rating ?? 0)>=RankingConfig.good}
            var reasons=[String](), warnings=[String]()
            if let (r,n)=duration {reasons.append(r.label(n)+" · "+ServiceRate.money(cost)+" including VAT")}
            if let best,let rating=best.rating {
                if best.item.contains(" · ") {reasons.append(best.item)}
                reasons.append("You rated \(rating)/5 · \(Days.text(best.date,monthOnly:true)) · paid \(Desk().money(best.total))")
            } else if asks.contains(where:{$0.category==draft.category && $0.quotes.contains(where:{$0.seller==seller})}) {
                reasons.append("Responded to a past Ask")
            }
            if records.contains(where:{$0.cancelled==true}) {warnings.append("Past order cancelled")}
            if let rating=records.compactMap({$0.rating}).min(),rating<=RankingConfig.bad {warnings.append("You rated \(rating)/5")}
            if wait>0 && !records.isEmpty{warnings.append("Off today")}
            if let high=Int(draft.high),cost>high{warnings.append("Over budget")}
            if wait>0 && wait<7 && draft.urgency<2 && records.isEmpty {warnings.append("Later than requested")}
            let near=clean(draft.address).contains(clean(p.area))
            if near && reasons.isEmpty {reasons.append("Same neighbourhood")}
            typealias C=RankingConfig
            var score=base-min(C.maxPricePenalty,Double(cost)/C.priceScale)
            score += (near ? C.sameArea:0)+(best == nil ? 0:C.repeatBuyer)-Double(warnings.count)*C.caution
            if let min=Int(draft.low),cost<min {score-=C.underMinimum}
            let q=Quote(shop:p.name,total:cost,minutes:wait*1440,listingID:item.id,duration:duration?.0,periods:duration?.1,seller:seller,km:p.km,availability:available,tax:invoiceLine.tax,reason:reasons.joined(separator:" · "))
            result.append(Match(quote:q,score:score,days:wait,warning:warnings.isEmpty ? nil:warnings.joined(separator:" · ")))
        }
        var seen=Set<Int>()
        result=result.sorted{$0.score>$1.score}.filter{seen.insert($0.quote.seller ?? -1).inserted}
        let active=result.filter{$0.days<7}
        let nearest=active.compactMap{$0.quote.km}.min(), cheapest=active.map{$0.quote.total}.min()
        for i in result.indices {
            let a=result[i],q=a.quote
            var why=[String]()
            if a.days<7 {
                if q.km != nil && nearest==q.km && active.count>1 {why.append("Closest")}
                if cheapest==q.total && active.count>1 {why.append("Lowest price")}
                why.append(a.days==0 ? "Available today":"Next opening "+(q.availability ?? ""))
            } else {why.append("Unavailable")}
            if let reason=q.reason,!reason.isEmpty {why.append(reason)}
            if let warning=a.warning {why.append("⚠ "+warning)}
            result[i].quote.reason=why.joined(separator:" · ")
        }
        return result
    }
}
extension Market {
    func matches(_ draft:AskDraft,today:Int=Days.today)->[Match] {
        guard !draft.query.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty || !draft.photos.isEmpty else{return []}
        let offers=visible.filter{seller,item in
            seller != current && (draft.target != seller || draft.targetShop==nil || draft.targetShop==(item.walletShop ?? WalletService.primary)) && !ChatService.blocked(self,seller) && (item.service || item.remaining-reserved(item.id,seller:seller)>=draft.count)
        }.map{($0.0,ShopService.provider(self,$0.0,$0.1.walletShop ?? WalletService.primary),$0.1,score($0.0,$0.1,today))}
        return AIService.match(draft,offers:offers,history:purchases,asks:desk.orders.filter{$0.orderOnly != true},today:today,market:self)
    }
    mutating func submit(_ input: AskDraft) {
        var draft = input
        AIService.suggest(&draft)
        desk.draft = draft
        if draft.photos.count>5 {desk.warning="Choose up to five photos.";return}
        if let problem = draft.problem {
            desk.warning = draft.question.isEmpty ? problem : ""
            return
        }
        let offers=matches(draft).filter{$0.days<7 && (draft.target==nil || draft.target==$0.quote.seller)}
        if draft.target != nil && offers.isEmpty {desk.warning="Provider unavailable. Review your matches.";return}
        let description = AIService.redacted(draft.query)
        let name = description.isEmpty ? (draft.itemKey ?? "").capitalized : description
        let address = AIService.publicArea(draft.address)
        // Only fictional shops auto-respond. Account holders quote from Nearby Asks.
        let instant=offers.filter { match in
            guard let seller=match.quote.seller else{return false}
            return members[seller].identity.isEmpty
        }
        let request = Request(
            part: name, amount: draft.count, area: address, due: draft.urgency, quotes: instant.map { $0.quote },
            key: UUID().uuidString, posted: Date().timeIntervalSince1970, direct: draft.target,
            category: draft.category, date: Days.today, photos: draft.photos, budget: draft.budget,
            targetShop: draft.targetShop, itemKey: draft.itemKey, unit: draft.unit,
            budgetLow: Int(draft.low), budgetHigh: Int(draft.high))
        desk.orders.insert(request,at:0)
        desk.savedDraft=nil
        if let language=desk.preferredLanguage{desk.draft.language=language}
        desk.perform("open",value:0)
    }
    func insight(_ period:Int,sales:Bool,today:Int=Days.today)->String {
        let currentReport=report(period,sales:sales,today:today)
        let start=currentReport.range.lowerBound
        let length=[0,1,3,6,12][period]
        let priorStart=period==0 ? start-7:Days.start(start,-length)
        let end=min(start-1,priorStart+currentReport.range.count-1)
        let range=priorStart...end
        let prior=Summary(range:range,entries:InvoiceService.entries(self,range,sales:sales))
        return AIService.summary(currentReport,previous:prior,sales:sales)
    }
}
