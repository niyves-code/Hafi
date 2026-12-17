import Foundation
import HafiKernel

// No session, profile, coordinates or photo paths cross this boundary.
struct AskInput {
    let text: String
    let photos: [PhotoClue]
    struct PhotoClue {
        let category: String
        let item: String?
    }
}

protocol AIProvider {
    func understand(_ input: AskInput) -> AskInterpretation
    func listing(_ input: ListingInput) -> ListingInterpretation
}

extension AIProvider {
    func listing(_ input: ListingInput) -> ListingInterpretation { LocalAIProvider().listing(input) }
}

// A seller's spoken or typed offer and an optional photo clue. No account data crosses this boundary.
struct ListingInput {
    let text: String
    let photo: AskInput.PhotoClue?
}

struct ListingInterpretation {
    enum Missing: String, Codable { case name, price, stock }
    var name = ""
    var itemKey = ""
    var category = "Other"
    var price: Int?
    var unit: String?
    var stock: Int?
    var service: Bool?
    // A photo item that differs from the spoken one. The spoken item wins.
    var conflict: String?
    var missing: [Missing] = []
}

struct AskInterpretation {
    enum Missing { case item, network, neighbourhood }
    var itemKey: String
    var category: String
    var quantity: Int?
    var unit: String?
    var minimum: Int?
    var maximum: Int?
    var urgency = 3
    var location: String?
    var missing: [Missing] = []
}

// Ephemeral task identity. Suggested values don't restart the task.
struct AskRevision: Equatable {
    let owner: Int
    let text: String
    let answer: String
    let language: Int
    let photos: [Attachment]
    let edits: [String: String]

    init(owner: Int, draft: AskDraft) {
        self.owner = owner
        text = draft.text
        answer = draft.answer
        language = draft.language
        photos = draft.photos
        edits = [
            "Category": draft.category, "Location": draft.address, "Quantity": draft.quantity,
            "Urgency": String(draft.urgency), "Minimum budget": draft.low, "Maximum budget": draft.high,
        ].filter { draft.manual.contains($0.key) }
    }

    func matches(owner: Int, draft: AskDraft) -> Bool {
        self == AskRevision(owner: owner, draft: draft)
    }
}

struct LocalAIProvider: AIProvider {
    static let areas = [
        "Kinama", "Kamenge", "Asiatique", "Ngagara", "Mutanga", "Bwiza", "Kanyosha", "Rohero",
        "Buyenzi", "Musaga", "Cibitoke", "Bujumbura", "Gihosha", "Kigobe", "Nyakabiga",
    ]
    private static let items = [
        "rice riz umuceri mchele", "beans ibiharage haricots maharage", "milk lait amata maziwa",
        "flour farine ifu unga", "eggs oeufs amagi mayai",
        "mango mangoes mangue mangues maembe imyembe",
        "cement ciment sima saruji isima", "bricks matofali amatafari", "sand sable", "pvc",
        "socket sockets prise prises isoketi soketi",
        "electrician electricien umeme umuyagankuba umuriro",
        "data internet bundle bundles forfait kifurushi vifurushi megas interineti",
        "airtime credit recharge unites salio vocha amayunite amaunite",
        "screen ecran kioo display", "mechanic mecanicien umukanishi", "plumber plombier",
        "taxi voiture car", "motorbike moto boda pikipiki", "cleaner cleaning nettoyage usafi isuku",
    ]
    static func item(in text: String) -> String? {
        let words = Set(AIService.clean(text).split(separator: " "))
        for group in items {
            let names = group.split(separator: " ")
            if !words.isDisjoint(with: names) { return String(names[0]) }
        }
        return nil
    }

    private static let quantities = [
        "one": 1, "two": 2, "three": 3, "four": 4, "five": 5, "un": 1, "une": 1, "deux": 2,
        "trois": 3, "quatre": 4, "cinq": 5, "moja": 1, "mbili": 2, "miwili": 2, "mawili": 2,
        "tatu": 3, "nne": 4, "zibiri": 2, "bibiri": 2, "ibiri": 2, "zitatu": 3, "bitatu": 3,
        "rimwe": 1,
    ]
    private static let units = [
        "bag bags sac sacs mfuko mifuko umufuko imifuko", "kg kilo kilos kilogram kilograms",
        "piece pieces pcs", "litre litres liter liters", "box boxes boite boites",
        "hour hours heure heures saa isaha amasaha", "day days jour jours siku umusi imisi",
        "week weeks semaine semaines wiki indwi", "month months mois mwezi miezi ukwezi amezi",
        "year years an ans annee annees mwaka miaka umwaka imyaka",
    ]
    static func unit(_ word: String) -> String? {
        for group in units {
            let names = group.split(separator: " ")
            if names.contains(Substring(word)) { return String(names[0]) }
        }
        return nil
    }

    // Remove money spans before looking for quantities. A naked number is not a price.
    private static let amount = #"([0-9]{1,3}(?:[ ,.\u00a0\u202f][0-9]{3})+|[0-9]+)"#
    private static let currency = #"(?:bif|fbu|francs?)"#
    private static let range = try! NSRegularExpression(
        pattern: #"\b(?:between\s+|entre\s+)?(?:bif\s*)?"# + amount
            + #"\s*(?:bif|fbu)?\s*(?:[-–—]|to|and|et|a|hadi|na)\s*(?:bif\s*)?"#
            + amount + #"\s*(?:bif|fbu)?\b"#
    )
    private static let price = try! NSRegularExpression(
        pattern:
            #"\b(?:(budget|bajeti|under|below|up to|less than|max(?:imum)?|at most|au plus|jusqu a|moins de|chini ya|hadi|munsi ya|at least|min(?:imum)?|from|au moins|bif|fbu)\s*[:=]?\s*(?:bif\s*)?"#
            + amount + #"(?:\s*"# + currency + #")?|"# + amount + #"\s*"# + currency + #")\b"#
    )

    private func extractBudget(_ text: String, into result: inout AskInterpretation) -> String {
        let source = text as NSString
        func number(_ span: NSRange) -> Int {
            Int(source.substring(with: span).filter { $0.isNumber }) ?? Int.max
        }
        for regex in [Self.range, Self.price] {
            guard let m = regex.firstMatch(in: text, range: NSRange(location: 0, length: source.length))
            else { continue }
            if regex === Self.range {
                let high = number(m.range(at: 2))
                // "2 and 3 bags" and "2-3 days" aren't BIF ranges.
                let span = source.substring(with: m.range)
                guard high >= 100 || span.contains("bif") || span.contains("fbu") else { continue }
                result.minimum = number(m.range(at: 1))
                result.maximum = high
            } else if m.range(at: 1).location == NSNotFound {
                result.maximum = number(m.range(at: 3))
            } else if ["from", "minimum", "min", "at least", "au moins"].contains(
                source.substring(with: m.range(at: 1)))
            {
                result.minimum = number(m.range(at: 2))
            } else {
                result.maximum = number(m.range(at: 2))
            }
            return source.replacingCharacters(in: m.range, with: " ")
        }
        return text
    }

    func understand(_ input: AskInput) -> AskInterpretation {
        let raw = input.text.lowercased().folding(
            options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX")
        )
        .replacingOccurrences(of: "['’]", with: " ", options: .regularExpression)
        var result = AskInterpretation(itemKey: "", category: AIService.category(raw))
        let remaining = extractBudget(raw, into: &result)
        let clean = AIService.clean(remaining)
        let words = clean.split(separator: " ").map(String.init)
        let tokens = Set(words)
        result.location = Self.areas.first { tokens.contains($0.lowercased()) }
        for (i, word) in words.enumerated() {
            guard let n = Int(word) ?? Self.quantities[word] else { continue }
            let next = i + 1 < words.count ? words[i + 1] : ""
            let previous = i == 0 ? "" : words[i - 1]
            if ["mm", "cm", "gb", "mb", "inch", "inches", "v", "w", "ml", "gbps"].contains(next) {
                continue
            }
            if ["one", "une", "un"].contains(word), words.contains(where: { Int($0) != nil }) {
                continue
            }
            result.quantity = n
            result.unit = Self.unit(next) ?? Self.unit(previous)
            break
        }
        let timing = [
            ["now", "urgent", "maintenant", "vite", "sasa", "haraka", "ubu", "vuba"],
            ["today", "aujourd hui", "leo", "uno musi", "uyu musi", "uno munsi", "uyu munsi"],
            ["this week", "cette semaine", "wiki hii", "iyi ndwi", "ino ndwi"],
        ]
        result.urgency =
            timing.firstIndex { list in list.contains { (" " + clean + " ").contains(" " + $0 + " ") } }
            ?? 3
        let network = !tokens.isDisjoint(with: ["lumitel", "econet", "airtel", "safaricom"])
        let phone =
            result.category == "Phone repair"
            && tokens.isDisjoint(with: ["screen", "repair", "fix", "ecran", "kioo", "broken", "reparer"])
        if let item = Self.item(in: clean) {
            result.itemKey = item
        } else if result.category != "Other" && result.category != "Mobile & data" && !phone {
            result.itemKey = AIService.clean(result.category)
        } else {
            let filler = Set(
                "i need want a an the please help repair fix fundi aide service something for some me can you get my could would like with an it je veux cherche besoin de un une du la le nahitaji nataka nkeneye ndashaka in at near today now urgent leo ubu phone telephone simu lumitel econet airtel safaricom this week"
                    .split(separator: " ").map(String.init))
            result.itemKey = words.filter {
                $0.count > 1 && $0 != result.location?.lowercased() && !filler.contains($0)
                    && $0.first?.isLetter == true && Self.unit($0) == nil
            }.joined(separator: " ")
        }
        if result.category == "Other" && result.itemKey.isEmpty {
            let names = Set(input.photos.compactMap { $0.item })
            if names.count == 1, let photo = input.photos.first(where: { $0.item != nil }) {
                result.category = photo.category
                result.itemKey = photo.item ?? ""
            }
        }
        if result.itemKey.isEmpty { result.missing.append(.item) }
        if result.category == "Mobile & data" && !network { result.missing.append(.network) }
        if result.location == nil { result.missing.append(.neighbourhood) }
        return result
    }

    private static let services: Set = ["electrician", "mechanic", "plumber", "taxi", "motorbike", "cleaner"]
    private static let goods: Set = [
        "rice", "beans", "milk", "flour", "eggs", "mango", "cement", "bricks", "sand", "pvc", "socket",
    ]
    private static let money = #"\s*(?:bif|fbu|francs?)?\s*"#
    private static let each = try! NSRegularExpression(
        pattern: amount + money
            + #"(?:each|apiece|a piece|per piece|la piece|par piece|chacun|chacune|kila moja|kimoja)\b"#)
    private static let per = try! NSRegularExpression(
        pattern: amount + money + #"(?:(?:per|par|kwa|an?|le|la)\b|/)\s*([a-z]+)"#)
    private static let charged = try! NSRegularExpression(pattern: amount + #"\s*(?:bif|fbu|francs?)\b"#)
    private static let prefixed = try! NSRegularExpression(
        pattern: #"\b(?:at|for|price|prix|bei|bif|fbu)\s*[:=]?\s*(?:bif\s*|fbu\s*)?"# + amount)
    private static let soldOut = try! NSRegularExpression(
        pattern: #"\b(?:sold out|out of stock|epuises?|rupture de stock)\b"#)
    private static let left = try! NSRegularExpression(
        pattern: #"(?:\b(none|no|zero|aucune?)|"# + amount
            + #")\s+(?:([a-z]+)\s+)?(?:in stock|en stock|available|disponibles?|left|remaining|zipo|bisigaye)\b"#)
    private static let held = try! NSRegularExpression(
        pattern: #"\b(?:stock|have|got|nina|ndafise|j ai|tuna)\s*(?:of\s*)?[:=]?\s*"# + amount + #"\b"#)
    private static let counted = try! NSRegularExpression(pattern: amount + #"\s+([a-z]+)"#)
    private static let filler: Set = [
        "i", "have", "got", "sell", "selling", "we", "je", "vends", "vend", "j", "ai", "nina", "nauza",
        "ndagurisha", "ndafise", "each", "apiece", "per", "par", "kwa", "a", "an", "at", "for", "price", "prix",
        "bei", "bif", "fbu", "franc", "francs", "la", "le", "piece", "chacun", "chacune", "kila", "moja",
        "kimoja", "in", "stock", "en", "available", "disponible", "disponibles", "left", "remaining", "none",
        "no", "zero", "sold", "out", "only",
    ]

    // The first phrase that still has words after numbers, prices and stock words are removed.
    private static func title(_ text: String) -> String {
        let phrases = text.replacingOccurrences(of: #"[,;.](?=\s|$)"#, with: "\n", options: .regularExpression)
        let sizes: Set = ["mm", "cm", "m", "inch", "inches", "l", "ml", "g", "kg", "gb", "v", "w"]
        for phrase in phrases.split(separator: "\n") {
            let tokens = phrase.split(separator: " ").map {
                $0.trimmingCharacters(in: .punctuationCharacters.union(.symbols))
            }
            let folded = tokens.map { AIService.clean($0) }
            var kept = [String]()
            for (i, word) in folded.enumerated() where !word.isEmpty {
                let next = i + 1 < folded.count ? folded[i + 1] : ""
                let previous = i > 0 ? folded[i - 1] : ""
                if word.allSatisfy({ $0.isNumber || $0 == " " }) && !sizes.contains(next) { continue }
                if filler.contains(word) { continue }
                if ["per", "par", "kwa", "a", "an"].contains(previous) && unit(word) != nil { continue }
                kept.append(tokens[i])
            }
            let name = kept.joined(separator: " ")
            if let first = name.first { return first.uppercased() + name.dropFirst() }
        }
        return ""
    }

    func listing(_ input: ListingInput) -> ListingInterpretation {
        var text = input.text.lowercased().folding(
            options: .diacriticInsensitive, locale: Locale(identifier: "en_US_POSIX")
        )
        .replacingOccurrences(of: "['’]", with: " ", options: .regularExpression)
        var result = ListingInterpretation()
        func first(_ regex: NSRegularExpression, where accept: (NSTextCheckingResult) -> Bool = { _ in true })
            -> NSTextCheckingResult?
        {
            let source = text as NSString
            return regex.matches(in: text, range: NSRange(location: 0, length: source.length)).first(where: accept)
        }
        func part(_ m: NSTextCheckingResult, _ i: Int) -> String? {
            m.range(at: i).location == NSNotFound ? nil : (text as NSString).substring(with: m.range(at: i))
        }
        func number(_ m: NSTextCheckingResult, _ i: Int) -> Int? { part(m, i).flatMap { Int($0.filter(\.isNumber)) } }
        func remove(_ m: NSTextCheckingResult) { text = (text as NSString).replacingCharacters(in: m.range, with: " ") }
        // Price: "500 each", "2,000 per kg", "500 BIF", "at 500".
        if let m = first(Self.each) {
            result.price = number(m, 1)
            result.unit = "piece"
            remove(m)
        } else if let m = first(
            Self.per,
            where: { m in
                part(m, 2).map { Self.unit($0) != nil || Self.item(in: $0) != nil } ?? false
            })
        {
            result.price = number(m, 1)
            result.unit = part(m, 2).flatMap { Self.unit($0) } ?? "piece"
            remove(m)
        } else if let m = first(Self.charged) ?? first(Self.prefixed) {
            result.price = number(m, 1)
            remove(m)
        }
        // Stock: "40 in stock", "none left", "I have 40", "40 mangoes". A naked number is not a count.
        if let m = first(Self.soldOut) {
            result.stock = 0
            remove(m)
        } else if let m = first(Self.left) {
            result.stock = part(m, 1) != nil ? 0 : number(m, 2)
            if result.unit == nil { result.unit = part(m, 3).flatMap { Self.unit($0) } }
            remove(m)
        } else if let m = first(Self.held) {
            result.stock = number(m, 1)
            remove(m)
        } else if let m = first(
            Self.counted,
            where: { m in
                part(m, 2).map { Self.item(in: $0) != nil || ["bag", "piece", "box"].contains(Self.unit($0)) } ?? false
            })
        {
            result.stock = number(m, 1)
            remove(m)
        }
        let spoken = Self.item(in: input.text)
        let photo = input.photo?.item
        result.name = Self.title(input.text)
        if result.name.isEmpty, let photo { result.name = photo.prefix(1).uppercased() + photo.dropFirst() }
        result.itemKey = spoken ?? photo ?? MatchingService.itemKey(result.name) ?? ""
        if let spoken, let photo, spoken != photo { result.conflict = photo }
        result.category = AIService.category(input.text)
        if result.category == "Other", let clue = input.photo?.category { result.category = clue }
        if result.category == "Other", !result.itemKey.isEmpty { result.category = AIService.category(result.itemKey) }
        if Self.services.contains(result.itemKey) {
            result.service = true
        } else if Self.goods.contains(result.itemKey) || ["Groceries", "Building materials"].contains(result.category) {
            result.service = false
        } else if !["Other", "Mobile & data", "Equipment"].contains(result.category) {
            result.service = true
        }
        if result.name.isEmpty { result.missing.append(.name) }
        if result.price == nil { result.missing.append(.price) }
        if result.service != true && result.stock == nil { result.missing.append(.stock) }
        return result
    }
}
