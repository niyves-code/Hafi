import Foundation
import HafiKernel

struct Match: Identifiable {
    let seller: Int
    let item: Listing
    let score: Double
    var quote: Quote
    var warning: String?
    var branch: String { item.walletShop ?? WalletService.primary }
    var id: String { "\(seller):\(branch.utf8.count):\(branch):\(item.id)" }
    var distanceLabel: String {
        quote.km.map { String(format: "%.2f km", $0) } ?? "Approx. · Same neighbourhood"
    }
}

// A public, seller-only row. It carries no buyer, order, price, receipt or sale date.
struct PastSeller: Identifiable, Equatable {
    let seller: Int
    let branch: String
    let shop: String
    let km: Double?
    var id: String { "past:\(seller):\(branch.utf8.count):\(branch)" }
    var distanceLabel: String {
        km.map { String(format: "%.2f km", $0) } ?? "Approx. · Same neighbourhood"
    }
}

// Only a resolved search with no qualifying stock is a stock miss.
enum SearchOutcome {
    case found([Match])
    case unresolved
    case noOpenings
    case nothingFound([PastSeller])
}

enum MatchingService {
    private typealias C = RankingConfig

    struct Point {
        let latitude: Double
        let longitude: Double

        init?(_ value: String) {
            let parts = value.split(separator: ",", omittingEmptySubsequences: false)
            guard parts.count == 2,
                let lat = Double(parts[0].trimmingCharacters(in: .whitespaces)),
                let lon = Double(parts[1].trimmingCharacters(in: .whitespaces)),
                (-90...90).contains(lat), (-180...180).contains(lon)
            else { return nil }
            latitude = lat * .pi / 180
            longitude = lon * .pi / 180
        }

        func distance(to other: Point) -> Double {
            let x = sin((other.latitude - latitude) / 2)
            let y = sin((other.longitude - longitude) / 2)
            let a = x * x + cos(latitude) * cos(other.latitude) * y * y
            return 2 * 6371.0088 * asin(min(1, sqrt(a)))
        }
    }

    static func neighbourhood(_ address: String) -> String {
        let prefix = address.split(whereSeparator: { ",·\n".contains($0) }).first.map(String.init) ?? ""
        let name = AIService.clean(prefix)
        guard name.contains(where: { $0.isLetter }) else { return "" }
        return name
    }

    static func completedSales(_ m: Market, seller: Int) -> Int {
        // The trade is authoritative when a completed purchase also appears in the legacy records.
        let trades = m.trades.filter { $0.seller == seller }
        let represented = Set(trades.map(\.id))
        var completed = Set(
            trades.filter {
                $0.stage == .completed && $0.buyer != seller && $0.payment.state != .refunded
            }.map(\.id))
        for record in m.records
        where record.seller == seller && record.buyer != seller
            && !represented.contains(record.id) && record.cancelled != true
        {
            completed.insert(record.id)
        }
        return completed.count
    }

    // The seller component's input, recomputed from verified reviews on every search.
    static func reputation(_ m: Market, seller: Int) -> Double {
        m.stars(seller).quality
    }

    static func budgetFit(_ total: Int, low: Int?, high: Int?) -> Double? {
        guard low != nil || high != nil else { return nil }
        if let low, total < low { return Double(total) / Double(low) }
        if let high, total > high {
            return high == 0 ? 0 : max(0, 1 - Double(total - high) / Double(high))
        }
        return 1
    }

    private static func score(km: Double?, reputation: Double, budget: Double?, sales: Int) -> Double {
        let proximity = km.map { max(0, 1 - $0 / C.radiusKm) } ?? C.sameAreaFit
        let base = C.distance * proximity + C.reputation * reputation
        let combined =
            budget.map { base + C.budget * $0 }
            ?? base * (C.distance + C.reputation + C.budget) / (C.distance + C.reputation)
        return combined + (sales < C.introductorySales ? C.newBoost : 0)
    }

    // One unambiguous key for a product name: a known item, or the whole normalized name.
    static func itemKey(_ name: String) -> String? {
        let words = AIService.clean(name).split(separator: " ").map(String.init)
        let known = Set(words.compactMap { LocalAIProvider.item(in: $0) })
        guard known.count <= 1 else { return nil }
        let key = known.first ?? words.joined(separator: " ")
        return key.isEmpty ? nil : key
    }

    // The straight-line distance to a shop inside the radius, or a same-area estimate without one.
    private static func reach(_ shop: ShopDetails, point: Point?, area: String) -> (inside: Bool, km: Double?) {
        if let point {
            guard let pin = Point(shop["pin"]) else { return (false, nil) }
            let distance = point.distance(to: pin)
            return (distance <= C.radiusKm, distance)
        }
        return (!area.isEmpty && AIService.clean(shop["area"]) == area, nil)
    }

    static func available(_ m: Market, seller: Int, item: Listing, quantity: Int) -> Bool {
        let branch = item.walletShop ?? WalletService.primary
        guard m.members.indices.contains(seller), seller != m.current, m.me.active,
            item.enabled, item.bookable, ShopService.open(m, seller, branch),
            !ChatService.blocked(m, seller), quantity > 0,
            branch == WalletService.primary || m.members[seller].branches?.contains(where: { $0.id == branch }) == true
        else { return false }
        return item.service || m.unreserved(item, seller: seller) >= quantity
    }

    private static func relevant(_ item: Listing, shop: ShopDetails, draft: AskDraft, browsing: Bool) -> Bool {
        let query = AIService.clean(draft.productQuery)
        if query.isEmpty { return browsing }
        let name = AIService.clean(item.name + " " + (item.itemKey ?? ""))
        if browsing {
            let title = AIService.clean([item.name, item.summary, shop["name"], shop["short"]].joined(separator: " "))
            if title.contains(query) { return true }
        }
        guard item.category ?? AIService.category(item.name) == draft.category else { return false }
        if draft.category == "Other" {
            let key = AIService.clean(draft.itemKey ?? query)
            return !key.isEmpty && name.contains(key)
        }
        if query.contains("rental") && !name.contains("rental") { return false }
        return AIService.compatible(query, with: name, category: draft.category)
    }

    private static func quote(
        _ m: Market, seller: Int, shop: ShopDetails, item: Listing, draft: AskDraft,
        filter: RateFilter, km: Double?, today: Int, now: Double
    ) -> Quote? {
        var wait = 0
        var rate: ServiceRate?
        var periods: Int?
        var line = BillLine(item, quantity: draft.count)
        if item.service {
            var candidate = Trade(buyer: m.current, seller: seller, service: true, products: [], listingIDs: [item.id])
            candidate.walletShop = item.walletShop
            if item.timed {
                var filtered = item
                filtered.rates = item.activeRates.filter(filter.matches)
                guard let (choice, count) = filtered.suggestedRate(draft.productQuery, count: draft.count) else {
                    return nil
                }
                candidate.duration = choice
                candidate.periods = count
                rate = choice
                periods = count
            }
            guard let start = BookingCalendar.slots(m, candidate, now: now).first else { return nil }
            wait = start / 24 - today
            if draft.urgency <= 1 && wait > 0 || draft.urgency == 2 && wait >= 7 { return nil }
            if let rate, let periods {
                guard let priced = rate.line(item.name, start: start, count: periods) else { return nil }
                line = priced
            }
        }
        return Quote(
            shop: shop["name"], total: line.total, minutes: wait * 1440, listingID: item.id,
            duration: rate, periods: periods, seller: seller, km: km,
            availability: wait == 0 ? "Today" : Days.text(today + wait), tax: line.chargedTax)
    }

    static func results(_ m: Market, draft: AskDraft, browsing: Bool, filter: RateFilter, today: Int) -> [Match] {
        search(m, draft: draft, browsing: browsing, filter: filter, today: today).matches
    }

    // `unbookable` records a nearby, relevant service with no opening in the requested time.
    private static func search(
        _ m: Market, draft: AskDraft, browsing: Bool, filter: RateFilter, today: Int
    ) -> (matches: [Match], unbookable: Bool) {
        let point = Point(draft.address)
        let area = neighbourhood(draft.address)
        guard point != nil || !area.isEmpty, filter.valid else { return ([], false) }
        let now = today == Days.today ? OrderService.now : Double(today * 86400)
        var results = [Match]()
        var unbookable = false
        for seller in m.members.indices where seller != m.current && (draft.target == nil || draft.target == seller) {
            let profile = m.members[seller].profile
            let quality = reputation(m, seller: seller)
            let sales = completedSales(m, seller: seller)
            for item in profile.listings {
                let branch = item.walletShop ?? WalletService.primary
                guard draft.targetShop == nil || draft.targetShop == branch,
                    available(m, seller: seller, item: item, quantity: draft.count), filter.accepts(item)
                else { continue }
                let shop = ShopService.get(m, seller, branch)
                let place = reach(shop, point: point, area: area)
                guard place.inside, relevant(item, shop: shop, draft: draft, browsing: browsing) else { continue }
                let km = place.km
                guard
                    let offer = quote(
                        m, seller: seller, shop: shop, item: item, draft: draft,
                        filter: filter, km: km, today: today, now: now)
                else {
                    if item.service { unbookable = true }
                    continue
                }
                let fit = budgetFit(offer.total, low: Int(draft.low), high: Int(draft.high))
                let value = score(km: km, reputation: quality, budget: fit, sales: sales)
                results.append(Match(seller: seller, item: item, score: value, quote: offer))
            }
        }
        results.sort {
            if $0.score != $1.score { return $0.score > $1.score }
            if $0.quote.km != $1.quote.km { return ($0.quote.km ?? .infinity) < ($1.quote.km ?? .infinity) }
            return $0.id < $1.id
        }
        if !browsing { explain(&results, market: m, draft: draft) }
        return (results, unbookable)
    }

    static func outcome(_ m: Market, draft: AskDraft, browsing: Bool, filter: RateFilter, today: Int) -> SearchOutcome {
        let found = search(m, draft: draft, browsing: browsing, filter: filter, today: today)
        if !found.matches.isEmpty { return .found(found.matches) }
        let located = Point(draft.address) != nil || !neighbourhood(draft.address).isEmpty
        let complete = browsing ? filter.valid && !filter.active : draft.problem == nil
        guard located, complete, !AIService.clean(draft.itemKey ?? "").isEmpty else { return .unresolved }
        if found.unbookable { return .noOpenings }
        return .nothingFound(pastSellers(m, draft: draft))
    }

    // Completed goods sales of the requested item, latest per seller and shop, newest first.
    // Live stock is ignored here. Geography, blocking and publication rules still apply.
    static func pastSellers(_ m: Market, draft: AskDraft) -> [PastSeller] {
        let key = AIService.clean(draft.itemKey ?? "")
        let point = Point(draft.address)
        let area = neighbourhood(draft.address)
        guard !key.isEmpty, point != nil || !area.isEmpty, m.me.active else { return [] }
        var latest = [String: (row: PastSeller, time: Double)]()
        func consider(_ seller: Int, _ branch: String, _ time: Double) {
            guard seller != m.current, m.members.indices.contains(seller),
                draft.target == nil || draft.target == seller, draft.targetShop == nil || draft.targetShop == branch,
                branch == WalletService.primary
                    || m.members[seller].branches?.contains(where: { $0.id == branch }) == true,
                ShopService.open(m, seller, branch), !ChatService.blocked(m, seller)
            else { return }
            let shop = ShopService.get(m, seller, branch)
            let place = reach(shop, point: point, area: area)
            guard place.inside else { return }
            let row = PastSeller(seller: seller, branch: branch, shop: shop["name"], km: place.km)
            if time > latest[row.id]?.time ?? -.infinity { latest[row.id] = (row, time) }
        }
        // The trade is authoritative. Only completed, unreversed goods orders count.
        for o in m.trades where o.stage == .completed && !o.service && o.buyer != o.seller {
            guard let time = o.completed, o.payment.state != .refunded else { continue }
            let sold = o.products.indices.contains { i in
                let snapshot = o.itemKeys.flatMap { $0.indices.contains(i) ? $0[i] : nil }
                return sells(o.products[i], snapshot: snapshot, key: key, unit: draft.unit)
            }
            if sold { consider(o.seller, o.shopKey, time) }
        }
        // Older records count only through a link to one of the seller's goods listings.
        let traded = Set(m.trades.map(\.id))
        for r in m.records where !traded.contains(r.id) && r.cancelled != true && r.buyer != r.seller {
            guard let id = r.listingID, m.members.indices.contains(r.seller),
                let listing = m.members[r.seller].profile.listings.first(where: { $0.id == id }), !listing.service
            else { continue }
            let lines =
                r.billingLines ?? [BillLine(name: r.item, quantity: 1, unit: "", price: 0, discount: 0, rate: 0)]
            if lines.contains(where: { sells($0, snapshot: nil, key: key, unit: draft.unit) }) {
                consider(r.seller, listing.walletShop ?? WalletService.primary, Double(r.date * 86400))
            }
        }
        return latest.values.sorted {
            $0.time != $1.time ? $0.time > $1.time : $0.row.id < $1.row.id
        }.map(\.row)
    }

    // A snapshot can name the item inside a longer product name. An older line needs an exact
    // normalized item and, when the buyer names one, the same unit.
    private static func sells(_ line: BillLine, snapshot: String?, key: String, unit: String?) -> Bool {
        let legacy = snapshot == nil
        guard let sold = snapshot.map(AIService.clean) ?? itemKey(line.name), !sold.isEmpty else { return false }
        let same =
            sold == key || !legacy && LocalAIProvider.item(in: key) == nil && " \(sold) ".contains(" \(key) ")
        guard same, let unit else { return same }
        let units = Set(
            AIService.clean(line.unit).split(separator: " ").compactMap { LocalAIProvider.unit(String($0)) })
        return units.contains(unit) || !legacy && units.isEmpty
    }

    // Personal history changes the explanation only, never the listing score.
    private static func explain(_ results: inout [Match], market: Market, draft: AskDraft) {
        let closest = results.compactMap { $0.quote.km }.min()
        let lowest = results.map { $0.quote.total }.min()
        let prior = market.purchases.filter { ($0.category ?? AIService.category($0.item)) == draft.category }
        for i in results.indices {
            let result = results[i]
            let q = result.quote
            let history = prior.filter { $0.seller == result.seller }
            var reasons = [String]()
            var warnings = [String]()
            if results.count > 1, let closest, q.km == closest { reasons.append("Closest") }
            if results.count > 1, q.total == lowest { reasons.append("Lowest price") }
            if let rate = q.duration, let count = q.periods { reasons.append(rate.label(count) + " including VAT") }
            reasons.append(q.minutes == 0 ? "Available today" : "Next opening " + (q.availability ?? ""))
            if let best = history.first(where: { $0.cancelled != true && ($0.rating ?? 0) >= C.good }),
                let rating = best.rating
            {
                reasons.append(
                    "You rated \(rating)/5 · \(Days.text(best.date, monthOnly: true)) · paid \(market.desk.money(best.total))"
                )
            } else if market.desk.orders.contains(where: { r in
                r.orderOnly != true && r.category == draft.category && r.quotes.contains { $0.seller == result.seller }
            }) {
                reasons.append("Responded to a past Ask")
            }
            if history.contains(where: { $0.cancelled == true }) { warnings.append("Past order cancelled") }
            if let rating = history.compactMap(\.rating).min(), rating <= C.bad {
                warnings.append("You rated \(rating)/5")
            }
            if q.minutes > 0 && !history.isEmpty { warnings.append("Off today") }
            if let high = Int(draft.high), q.total > high { warnings.append("Over budget") }
            if !warnings.isEmpty {
                results[i].warning = warnings.joined(separator: " · ")
                reasons.append("⚠ " + warnings.joined(separator: " · "))
            }
            results[i].quote.reason = reasons.joined(separator: " · ")
        }
    }
}

extension Market {
    func matches(_ draft: AskDraft, today: Int = Days.today) -> [Match] {
        MatchingService.results(self, draft: draft, browsing: false, filter: RateFilter(), today: today)
    }

    func askOutcome(_ draft: AskDraft, today: Int = Days.today) -> SearchOutcome {
        MatchingService.outcome(self, draft: draft, browsing: false, filter: RateFilter(), today: today)
    }

    func searchDraft(_ term: String, area: String? = nil, filter: RateFilter = RateFilter()) -> AskDraft {
        var draft = AskDraft(text: term)
        AIService.suggest(&draft)
        if let area { draft.address = area } else if draft.address.isEmpty { draft.address = me.account.area }
        if !filter.low.isEmpty { draft.low = filter.low }
        if !filter.high.isEmpty { draft.high = filter.high }
        return draft
    }

    func rankedSearch(_ term: String, area: String? = nil, today: Int = Days.today, filter: RateFilter = RateFilter())
        -> [Match]
    {
        let draft = searchDraft(term, area: area, filter: filter)
        return MatchingService.results(self, draft: draft, browsing: true, filter: filter, today: today)
    }

    func searchOutcome(
        _ term: String, area: String? = nil, today: Int = Days.today, filter: RateFilter = RateFilter()
    ) -> SearchOutcome {
        let draft = searchDraft(term, area: area, filter: filter)
        return MatchingService.outcome(self, draft: draft, browsing: true, filter: filter, today: today)
    }

    func search(_ term: String, area: String? = nil, today: Int = Days.today, filter: RateFilter = RateFilter()) -> [(
        Int, Listing
    )] {
        rankedSearch(term, area: area, today: today, filter: filter).map { ($0.seller, $0.item) }
    }
}
