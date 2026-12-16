import Foundation

struct Quote: Codable, Equatable {
    var shop: String
    var total: Int
    var minutes: Int
    var thread:String?, messages:[ChatMessage]?
    var listingID:String?
    var duration:ServiceRate?,periods:Int?
    var manual:Bool?
    var seller:Int?, km:Double?, availability:String?, tax:Int?, reason:String?, chat:[String]?
    var info:String {
        (availability ?? "\(minutes) min")+" · "+(km.map{"\($0) km"} ?? "Distance unknown")
    }
}

struct Request: Codable, Equatable {
    let part: String, amount: Int, area: String, due: Int
    var quotes: [Quote] = []
    var orderOnly:Bool?
    var enquiryKey: String?
    var chosen: Int?
    var collected: Bool?
    var key:String?,posted:Double?,distance:Double?,direct:Int?
    var category:String?, date:Int?, photos:[Attachment]?, budget:String?
    var targetShop:String?
    var itemKey: String?
    var unit: String?
    var budgetLow: Int?
    var budgetHigh: Int?
    var status:String { !pending ? "Closed" : quotes.isEmpty ? "Open":"Has responses" }
    var info:String {[category,amount>1 ? "Qty \(amount)":nil,budget,date.map{Days.text($0)}].compactMap{$0}.filter{!$0.isEmpty}.joined(separator:" · ")}
    var label: String { part }
    var pending: Bool { collected == nil && chosen == nil }
    var acceptsQuote: Bool { pending && !quotes.contains { $0.manual==true || $0.shop == "C" } }
}

// Swift owns the flow, including all validation and text. Both platforms draw native controls.
struct Block: Codable {
    var kind: String, title: String, detail: String, action: String
    var items: [String]
    var index: Int
    init(_ kind: String, _ title: String, _ detail: String = "", _ action: String = "",
         _ items: [String] = [], _ index: Int = -1) {
        self.kind = kind; self.title = title; self.detail = detail
        self.action = action; self.items = items; self.index = index
    }
}

struct Desk: Codable, Equatable {
    var english = false
    var preferredLanguage:Int?
    var page = "ask"
    var part = "", price = "", warning = ""
    var amount = 1, area = 0, due = 0, delay = 0, current = 0
    var orders: [Request] = []
    var savedDraft:AskDraft?
    var draft:AskDraft {get{savedDraft ?? AskDraft()} set{savedDraft=newValue}}
    var zones: [String] { ["Kinama", "Kamenge", "Asiatique"] }
    var times: [String] { [t("Maintenant","Now"), t("Aujourd’hui","Today"),t("Cette semaine","This week"),t("Flexible","Flexible")] }
    static let tabRoutes = ["ask","history","shop","profile","more"]
    var tabs: [String] {
        if preferredLanguage==2{return ["Uliza","Maombi","Duka","Wasifu","Zaidi"]}
        if preferredLanguage==3{return ["Baza","Ibisabo","Iduka","Umwidondoro","Ibindi"]}
        return [t("Demander","Ask"),t("Demandes","Requests"),t("Boutique","Shop"),t("Profil","Profile"),t("Plus","More")]
    }
    var askTitle:String {
        if preferredLanguage==2{return "Unahitaji nini?"}
        if preferredLanguage==3{return "Ukeneye iki?"}
        return t("Que cherchez-vous ?","What do you need?")
    }
    var tab:Int { Self.tabRoutes.firstIndex(of:page) ?? (page=="quote" ? 2:1) }
    func t(_ fr: String, _ en: String) -> String { english ? en : fr }
    func money(_ total: Int) -> String {
        let digits = String(total)
        return digits.enumerated().map { i,c in (i > 0 && (digits.count-i)%3 == 0 ? " " : "") + String(c) }.joined() + " BIF"
    }
    var selected: Request? { orders.indices.contains(current) ? orders[current] : nil }
    var message: String {
        guard let r = selected else { return "" }
        return "\(r.label) • Quantité \(r.amount) • \(r.area) • \(times[r.due]). Merci de préciser votre prix en BIF et vos disponibilités."
    }
    mutating func perform(_ action: String, value: Int = 0, input: String? = nil, provider:Provider? = nil) {
        warning = ""
        if let input {
            if page == "quote" { price = input }
        }
        switch action {
        case "language": english.toggle()
        case "ask", "history", "shop", "profile", "more": page = action
        case "area": area = value
        case "due": due = value
        case "quantity": amount = min(99, max(1, amount + value))
        case "delay": delay = value
        case "open": current = value; page = "offers"
        case "reply": current = value; price = ""; delay = 0; page = "quote"
        default:
            guard var r = selected else { return }
            switch action {
            case "confirm" where r.acceptsQuote:
                guard price.count <= 9, let total = Int(price), total > 0 else {
                    warning = t("Entrez un prix total valide.","Enter a valid total."); return
                }
                r.quotes.append(Quote(shop:provider?.name ?? "My shop",total:total,minutes:[10,30,60][delay],manual:true,km:provider?.km ?? 0))
                page = "offers"; price = ""
            case "pick" where r.pending && r.quotes.indices.contains(value): r.chosen = value
            case "undo" where r.collected == nil: r.chosen = nil
            case "collect" where r.chosen != nil && r.collected == nil: r.collected = true
            case "close" where r.collected == nil: r.collected = false
            default: return
            }
            orders[current] = r
        }
    }
    var blocks: [Block] {
        var b = [Block]()
        func button(_ label: String,_ act: String, _ index: Int = 0, secondary: Bool = false) {
            b.append(Block(secondary ? "link" : "button",label,"",act,[],index))
        }
        func hero(_ title: String,_ sub: String) { b.append(Block("hero",title,sub)) }
        func feedback() { if !warning.isEmpty { b.append(Block("error",warning)) } }
        switch page {
        case "more":
            hero(tabs[4], t("Préférences et aide","Settings and help"))
            b.append(Block("row",t("Langue","Language"),english ? "English" : "Français","language"))
            b.append(Block("choice",t("Quartier de retrait","Pickup area"),"","area",zones,area))
            b.append(Block("card",t("Comment essayer Hafi","Try Hafi"),t("Vérifiez les offres.","Review suggestions, then choose an offer.")))
            b.append(Block("note",t("Démo locale. Les données restent sur cet appareil. Aucun paiement réel.","Local demo. Records stay on this device. No real payments.")))
        case "shop","history":
            let shop = page == "shop"
            hero(shop ? t("Ma boutique","My shop") : "My Asks",shop ? t("Demandes en attente de devis","Requests waiting for your quote") : t("Historique sur cet appareil","History on this device"))
            for (i,r) in orders.enumerated() where r.orderOnly != true && (!shop || r.acceptsQuote) {
                let status = r.status
                b.append(Block("row",r.label,r.area+"  ·  "+times[r.due]+"  ·  "+status, shop ? "reply" : "open",[],i))
            }
            if b.count == 1 { b.append(Block("card", t("Aucune demande","No requests"), t("Créez une demande pour essayer.","Create a request to try it out."))) }
            button(t("Nouvelle demande","New request"),"ask")
        default:
            guard let r = selected else { return [] }
            if page == "quote" {
                hero(t("Votre devis","Your quote"),r.area+"  ·  "+times[r.due])
                b.append(Block("card",r.label,t("Confirmez la référence exacte.","Confirm the goods or service.")))
                b.append(Block("input",t("Prix total en BIF","Total price in BIF"),"7 000","price",[price]))
                b.append(Block("choice",t("Prêt dans","Ready in"),"","delay",["10 min","30 min","60 min"],delay))
                feedback()
                button(t("Envoyer le devis","Send quote"),"confirm")
                button(t("Retour","Back"),"shop",secondary:true)
            } else {
                hero(r.status,r.area+"  ·  "+times[r.due])
                b.append(Block("card",r.label,r.info))
                if let photos=r.photos {b.append(Block("photos","","","",photos.map{$0.file}))}
                if r.pending && r.quotes.isEmpty {b.append(Block("note","Waiting for responses · Local preview"))}
                for (i,q) in r.quotes.enumerated() where r.chosen == nil || r.chosen == i {
                    b.append(Block("card",q.shop+" · "+money(q.total),q.info))
                    if let reason=q.reason {b.append(Block("note","AI suggested · "+reason))}
                    if q.seller != nil {button("Chat","chat",i,secondary:true)}
                    if r.pending {button("Accept","pick",i)}
                }
                if r.pending {
                    button(t("Copier pour WhatsApp","Copy French message"),"copy",secondary:true)
                } else if r.collected == nil {
                    b.append(Block("note",t("Vérifiez avant de payer.","Check the work or goods before paying.")))
                    button(t("Terminer","Mark completed"),"collect")
                    button(t("Revoir les offres","Review quotes"),"undo",secondary:true)
                }
                if r.collected == nil { button(t("Fermer sans achat","Close without purchase"),"close",secondary:true) }
                else { button(t("Nouvelle demande","New request"),"ask") }
            }
        }
        return b
    }
}
