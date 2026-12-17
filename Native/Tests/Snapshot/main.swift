import CryptoKit
import Foundation
@testable import HafiAndroid
@testable import HafiLegacy

// Phase 0 safety nets for docs/modular-monolith-plan.md.
// Run through Tests/snapshot.zsh, which fixes the clock, the hash seed and the time zone.
//   (no arguments)  decode every stored-data fixture and compare the behaviour snapshot
//   --record        rewrite the fixtures and the snapshot from the current code
//   --dump DIR      also write each step's full normalised store to DIR, for diffing

let arguments = CommandLine.arguments
let record = arguments.contains("--record")
let dumpDirectory = arguments.firstIndex(of: "--dump").flatMap { $0 + 1 < arguments.count ? arguments[$0 + 1] : nil }
let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let fixtures = root.appendingPathComponent("Fixtures")
let clock = 1_773_309_600.0  // 2026-03-12 10:00 UTC, 12:00 in Bujumbura.

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data(("FAILED: " + message + "\n").utf8))
    exit(1)
}
func check(_ condition: Bool, _ message: @autoclosure () -> String) {
    if !condition { fail(message()) }
}
guard abs(Date().timeIntervalSince1970 - clock) < 1 else {
    fail("The clock is not fixed. Run Tests/snapshot.zsh instead of the binary.")
}

// MARK: JSON helpers

func tree(_ data: Data) -> Any {
    guard let value = try? JSONSerialization.jsonObject(with: data, options: [.fragmentsAllowed]) else {
        fail("Not valid JSON")
    }
    return value
}
func bytes(_ value: Any, pretty: Bool = true) -> Data {
    let options: JSONSerialization.WritingOptions = pretty ? [.sortedKeys, .prettyPrinted] : [.sortedKeys]
    guard let data = try? JSONSerialization.data(withJSONObject: value, options: options) else {
        fail("Cannot serialise JSON")
    }
    return data
}
func encoded(_ market: Market) -> Data {
    guard let data = try? JSONEncoder().encode(market) else { fail("Market did not encode") }
    return data
}
// Lists the first differences between two JSON trees, by path.
func differences(_ a: Any, _ b: Any, _ path: String = "$", limit: Int = 10) -> [String] {
    var found = [String]()
    func walk(_ a: Any, _ b: Any, _ path: String) {
        guard found.count < limit else { return }
        switch (a, b) {
        case (let x as [String: Any], let y as [String: Any]):
            for key in Set(x.keys).union(y.keys).sorted() {
                guard let left = x[key] else {
                    found.append("\(path).\(key): only in expected")
                    continue
                }
                guard let right = y[key] else {
                    found.append("\(path).\(key): only in actual")
                    continue
                }
                walk(left, right, "\(path).\(key)")
            }
        case (let x as [Any], let y as [Any]):
            if x.count != y.count { found.append("\(path): \(y.count) items expected, \(x.count) found") }
            for (index, pair) in zip(x, y).enumerated() { walk(pair.0, pair.1, "\(path)[\(index)]") }
        case (let x as NSNumber, let y as NSNumber):
            if x != y { found.append("\(path): expected \(y), found \(x)") }
        case (let x as String, let y as String):
            if x != y { found.append("\(path): expected \"\(y)\", found \"\(x)\"") }
        case (is NSNull, is NSNull):
            break
        default:
            found.append("\(path): expected \(b), found \(a)")
        }
    }
    walk(a, b, path)
    return found
}

// The demo login comes from the git-ignored LocalDemo.swift, which differs on every machine and must never be
// committed. Its values are replaced before anything is compared or saved.
func redacted(_ s: String) -> String {
    s.replacingOccurrences(of: Market.email, with: "demo@example.invalid")
        .replacingOccurrences(of: Market.demoVerifier, with: "demo-verifier")
}
func scrubbed(_ v: Any) -> Any {
    switch v {
    case let d as [String: Any]:
        return Dictionary(uniqueKeysWithValues: d.map { (redacted($0.key), scrubbed($0.value)) })
    case let a as [Any]: return a.map(scrubbed)
    case let s as String: return redacted(s)
    default: return v
    }
}

// Replaces random UUIDs, wherever they appear, with uuid-1, uuid-2... in order of first appearance.
// References cut from a UUID's first 8 characters (HF-, TX-, "Order ", "Ask ") become ref-1, ref-2...
final class Normaliser {
    private var names = [String: String]()
    private var references = [String: String]()
    private let pattern = try! NSRegularExpression(
        pattern: "[0-9A-Fa-f]{8}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{4}-[0-9A-Fa-f]{12}")
    private let reference = try! NSRegularExpression(pattern: "(?<=HF-|TX-|Order |Ask )[0-9A-Fa-f]{8}(?![0-9A-Fa-f])")
    private func replace(_ s: String, _ regex: NSRegularExpression, _ map: inout [String: String], _ label: String)
        -> String
    {
        let matches = regex.matches(in: s, range: NSRange(s.startIndex..., in: s))
        let ids = matches.map { (s as NSString).substring(with: $0.range).uppercased() }
        for id in ids where map[id] == nil { map[id] = "\(label)-\(map.count + 1)" }
        var out = s as NSString
        for (match, id) in zip(matches, ids).reversed() {
            out = out.replacingCharacters(in: match.range, with: map[id]!) as NSString
        }
        return out as String
    }
    func text(_ s: String) -> String {
        replace(replace(redacted(s), pattern, &names, "uuid"), reference, &references, "ref")
    }
    func value(_ v: Any) -> Any {
        switch v {
        case let d as [String: Any]:
            var out = [String: Any]()
            for key in d.keys.sorted() { out[text(key)] = value(d[key]!) }
            return out
        case let a as [Any]:
            return a.map(value)
        case let s as String:
            return text(s)
        default:
            return v
        }
    }
    func market(_ m: Market) -> Any { value(tree(encoded(m))) }
}

// MARK: Stored-data fixtures

// The same calls the apps make: AccountRoot.load on iOS, hafi("start") on Android.
func iosSeeded() -> Market {
    var market = Market()
    market.installOrderSamples()
    AccountService.purge(&market)  // iOS then deletes the returned media files.
    return market
}
func androidStorage(_ state: String) -> String? {
    let reply = state.withCString { s in "start".withCString { a in "{}".withCString { f in hafi(s, a, 0, f) } } }
    guard let reply else { return nil }
    defer { free(reply) }
    let display = tree(Data(String(cString: reply).utf8)) as? [String: Any]
    return display?["storage"] as? String
}

func roundTrip(_ name: String, _ data: Data) {
    guard let market = try? JSONDecoder().decode(Market.self, from: data) else {
        fail("\(name) no longer decodes as Market")
    }
    let again = encoded(market)
    let problems = differences(tree(again), tree(data))
    check(problems.isEmpty, "\(name) changed after decode and encode:\n  " + problems.joined(separator: "\n  "))
    guard let reloaded = try? JSONDecoder().decode(Market.self, from: again) else { fail("\(name) re-encode failed") }
    check(reloaded == market, "\(name) is not equal to itself after a second round trip")
}

// MARK: Behaviour scenario

struct Step {
    let name: String
    let observed: [String: Any]
    let state: Any
}

func balance(_ m: Market, _ shop: String?, _ given: WalletService.Balance? = nil) -> [String: Any] {
    let b = given ?? WalletService.balance(m, shop: shop)
    return ["held": b.held, "available": b.available, "owed": b.owed]
}
func bill(_ m: Market, _ id: String) -> [String: Any] {
    guard let b = InvoiceService.get(m, id) else { return [:] }
    return [
        "kind": "\(b.kind)", "state": "\(b.state)", "number": b.number ?? "", "total": b.total, "tax": b.tax,
        "balance": b.balance,
    ]
}

func scenario() -> (steps: [Step], fixtures: [String: Market]) {
    var steps = [Step]()
    var saved = [String: Market]()
    let normaliser = Normaliser()
    var m = iosSeeded()
    func step(_ name: String, _ observed: [String: Any]) {
        steps.append(
            Step(name: name, observed: normaliser.value(observed) as! [String: Any], state: normaliser.market(m)))
    }
    func trade(_ id: String) -> Trade {
        guard let t = m.trades.first(where: { $0.id == id }) else { fail("Order \(id) is missing") }
        return t
    }
    func summary(_ t: Trade) -> [String: Any] {
        [
            "id": t.id, "stage": t.stage.rawValue, "payment": t.payment.state.rawValue,
            "method": t.payment.method.rawValue,
            "total": t.total, "tax": t.tax, "bill": t.bill ?? "", "credit": t.credit ?? "",
            "events": t.events.map { $0.title },
        ]
    }
    let seller = 0
    let goodsSeller = 11
    let serviceSeller = 2

    // 1. A new buyer registers.
    let proof = "scenario-proof"
    check(m.register("25755550301", proof, ["Scenario", "", "Buyer"]), "register")
    let buyer = m.current
    step("register", ["buyer": buyer, "name": m.me.fullName, "members": m.members.count])

    // 2. The buyer types an Ask and the local AI reads it.
    var draft = AskDraft(text: "Fix 2 sockets in Kinama today")
    AIService.suggest(&draft)
    step("ask", ["category": draft.category, "address": draft.address, "urgency": draft.urgency, "count": draft.count])

    // 3. Matching ranks nearby shops.
    let found = m.matches(draft)
    check(!found.isEmpty, "match")
    step(
        "match",
        [
            "matches": found.map {
                [
                    "shop": $0.quote.shop, "total": $0.quote.total, "reason": $0.quote.reason ?? "",
                    "score": $0.score, "distance": $0.distanceLabel, "warning": $0.warning ?? "",
                ]
            }
        ])

    // 4. The buyer posts the Ask and opens a shop enquiry.
    m.submit(draft)
    let posted = m.desk.selected
    guard let thread = ShopService.chat(&m, serviceSeller, WalletService.primary) else { fail("enquiry") }
    check(!ChatService.accept(&m, thread), "an enquiry without an offer cannot be accepted")
    m.current = serviceSeller
    check(ChatService.send(&m, thread, text: "I can come today."), "seller reply")
    check(ChatService.send(&m, thread, offer: 15000), "seller offer")
    m.current = buyer
    step(
        "enquiry",
        [
            "status": posted?.status ?? "", "quotes": posted?.quotes.count ?? -1, "thread": thread,
            "unread": ChatService.unread(m),
        ])

    // 5. The buyer accepts the quote, then shares media in the chat.
    check(ChatService.accept(&m, thread), "quote acceptance")
    guard var booked = m.trades.first(where: { $0.thread == thread }) else { fail("accepted order") }
    check(ChatService.send(&m, thread, photo: Attachment(file: "scenario-photo.jpg", hint: "socket")), "photo")
    check(ChatService.send(&m, thread, location: "-3.3614,29.3599"), "location")
    check(ChatService.send(&m, thread, audio: "scenario-note.m4a"), "audio")
    saved["chat-media"] = m
    step(
        "quote acceptance",
        ["order": summary(booked), "documents": m.documents.filter { $0.seller == serviceSeller }.count])

    // 6. Checkout: the accepted service gets a slot, and a cash pickup basket is placed.
    booked.slot = OrderService.slots(m, serviceSeller).first
    check(OrderService.submit(&m, booked, approved: true) == nil, "service checkout")
    guard let rice = m.members[goodsSeller].profile.listings.first else { fail("goods listing") }
    check(OrderService.change(&m, goodsSeller, rice.id, 2), "add to cart")
    guard var basket = OrderService.checkout(m, seller: goodsSeller) else { fail("basket checkout") }
    basket.payment.method = .cash
    check(OrderService.submit(&m, basket, approved: true) == nil, "cash checkout")
    step(
        "checkout",
        [
            "service": summary(trade(booked.id)), "goods": summary(trade(basket.id)),
            "stock": m.members[goodsSeller].profile.listings[0].remaining, "cart": OrderService.cart(m).count,
        ])

    // 7. The goods seller accepts and receives cash at pickup.
    m.current = goodsSeller
    check(OrderService.act(&m, basket.id, "accept"), "accept goods")
    check(OrderService.act(&m, basket.id, "cash"), "cash receipt")
    for action in ["advance", "advance", "advance"] {
        check(OrderService.act(&m, basket.id, action), "goods " + action)
    }
    step("cash receipt", ["goods": summary(trade(basket.id)), "wallet": balance(m, WalletService.primary)])

    // 8. Both orders complete.
    m.current = buyer
    check(OrderService.act(&m, basket.id, "confirm"), "confirm goods")
    m.current = serviceSeller
    for action in ["accept", "advance", "advance", "advance"] {
        check(OrderService.act(&m, booked.id, action), "service " + action)
    }
    m.current = buyer
    check(OrderService.act(&m, booked.id, "confirm"), "confirm service")
    step(
        "completion",
        [
            "goods": summary(trade(basket.id)), "service": summary(trade(booked.id)),
            "purchases": m.purchases.map { ["item": $0.item, "amount": $0.amount, "tax": $0.tax] },
            "spent": m.report(4).total,
        ])

    // 9. The buyer reviews the service, and the seller replies.
    guard let serviceRecord = m.purchases.first(where: { $0.seller == serviceSeller }) else { fail("service record") }
    check(m.rate(serviceRecord.id, shop: 5, service: 4, text: "On time"), "review")
    m.current = serviceSeller
    check(m.replyReview(serviceRecord.id, "Thank you"), "review reply")
    m.current = buyer
    let stars = m.stars(serviceSeller)
    step("review", ["count": stars.count, "quality": stars.quality, "top": stars.top])

    // 10. The buyer returns the goods and the seller approves the refund.
    check(OrderService.act(&m, basket.id, "return", reason: "Damaged bag"), "return")
    m.current = goodsSeller
    check(OrderService.act(&m, basket.id, "approve"), "approve return")
    m.current = buyer
    saved["goods-refund"] = m
    step(
        "refund",
        [
            "goods": summary(trade(basket.id)), "stock": m.members[goodsSeller].profile.listings[0].remaining,
            "spent": m.report(4).total,
        ])

    // 11. The seeded seller issues an invoice, takes two payments and credits it.
    m.current = seller
    guard let draftBill = InvoiceService.list(m, sales: true).first(where: { $0.state == .draft }) else {
        fail("draft invoice")
    }
    let today = Days.today
    check(
        InvoiceService.issue(&m, draftBill.id, method: .mobile, due: today + 10, terms: "Scenario", today: today),
        "issue")
    guard let issued = InvoiceService.get(m, draftBill.id) else { fail("issued invoice") }
    check(InvoiceService.pay(&m, draftBill.id, amount: issued.total / 2, method: .cash, today: today), "first payment")
    check(
        InvoiceService.pay(&m, draftBill.id, amount: issued.total - issued.total / 2, method: .bank, today: today),
        "second payment")
    guard let creditID = InvoiceService.credit(&m, draftBill.id, today: today + 1) else { fail("credit note") }
    saved["invoice-credit"] = m
    step(
        "invoice",
        ["invoice": bill(m, draftBill.id), "credit": bill(m, creditID), "sales": m.report(4, sales: true).total])

    // 12. The seller settles cash commission and withdraws the balance.
    let phone = BillingParty(m.me).phone
    let before = WalletService.balance(m, shop: WalletService.primary)
    check(
        WalletService.transfer(
            &m, shop: WalletService.primary, action: .settle, network: .lumi, phone: phone,
            expected: before.owed) == nil, "settle")
    let total = WalletService.balance(m)
    check(
        WalletService.transfer(&m, shop: nil, action: .withdraw, network: .eco, phone: phone, expected: total.net)
            == nil,
        "withdraw")
    saved["wallet-settlement"] = m
    step(
        "wallet settlement",
        [
            "before": balance(m, nil, before), "after": balance(m, nil),
            "history": WalletService.history(m).prefix(5).map { ["kind": "\($0.kind)", "change": $0.change] },
        ])

    // 13. The buyer deletes their account and the grace period ends.
    m.current = buyer
    check(AccountService.blockers(m).isEmpty, "buyer has no blockers")
    check(AccountService.deactivate(&m, word: "DELETE", proof: proof, otp: "", reason: "Scenario") == nil, "deactivate")
    let removed = AccountService.purge(&m, today: Days.today + ProfileConfig.graceDays)
    step(
        "account deletion",
        [
            "erased": m.members[buyer].erased == true, "removed": removed.sorted(),
            "login": m.login("25755550301", proof),
        ])
    return (steps, saved)
}

// Duration booking: a three-day equipment rental, paid by mobile money.
func durationBooking() -> Market {
    var m = iosSeeded()
    guard let (shop, tools) = m.search("equipment rental").first else { fail("rental listing") }
    var flow = OrderFlow()
    flow.product(&m, shop, tools)
    flow.update(&m, "o.option", 1)
    flow.fields["destination"] = "Bujumbura"
    for action in ["o.pay", "o.approvePayment", "o.result"] { flow.update(&m, action) }
    check(flow.page == "success" && m.trades.first?.endSlot != nil, "duration booking")
    return m
}

// MARK: Run

let names = [
    "ios-seeded", "android-seeded", "chat-media", "goods-refund", "invoice-credit", "wallet-settlement",
    "duration-booking",
]
let run = scenario()
func digest(_ state: Any) -> String {
    SHA256.hash(data: bytes(state, pretty: false)).map { String(format: "%02x", $0) }.joined()
}
let snapshot: [String: Any] = [
    "clock": clock,
    "steps": run.steps.map { ["step": $0.name, "observed": $0.observed, "state": digest($0.state)] },
    "final": run.steps.last!.state,
]
if let dumpDirectory {
    let folder = URL(fileURLWithPath: dumpDirectory)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for (index, step) in run.steps.enumerated() {
        let name = String(format: "%02d-", index + 1) + step.name.replacingOccurrences(of: " ", with: "-") + ".json"
        try bytes(step.state).write(to: folder.appendingPathComponent(name))
    }
}

let scenarioFile = fixtures.appendingPathComponent("scenario.json")
if record {
    try FileManager.default.createDirectory(at: fixtures, withIntermediateDirectories: true)
    guard let android = androidStorage("") else { fail("hafi(\"start\") returned nothing") }
    var stores = run.fixtures.mapValues(encoded)
    stores["ios-seeded"] = encoded(iosSeeded())
    stores["android-seeded"] = Data(android.utf8)
    stores["duration-booking"] = encoded(durationBooking())
    for name in names {
        guard let data = stores[name] else { fail("No fixture recorded for \(name)") }
        try bytes(scrubbed(tree(data))).write(to: fixtures.appendingPathComponent(name + ".json"))
    }
    try bytes(snapshot).write(to: scenarioFile)
    print("Recorded \(names.count) stored-data fixtures and a \(run.steps.count)-step behaviour snapshot.")
}

for name in names {
    guard let data = try? Data(contentsOf: fixtures.appendingPathComponent(name + ".json")) else {
        fail("Missing fixture \(name)")
    }
    roundTrip(name, data)
}
guard let android = try? String(contentsOf: fixtures.appendingPathComponent("android-seeded.json"), encoding: .utf8),
    let restored = androidStorage(android),
    (try? JSONDecoder().decode(Market.self, from: Data(restored.utf8))) != nil
else {
    fail("The Android bridge no longer starts from android-seeded.json")
}
print("Passed decode and encode round trips for \(names.count) stored-data fixtures, and an Android bridge restart.")

guard let expected = try? Data(contentsOf: scenarioFile) else { fail("Missing scenario.json. Run with --record once.") }
let problems = differences(tree(bytes(snapshot)), tree(expected))
if !problems.isEmpty {
    let actual = root.deletingLastPathComponent().appendingPathComponent(".build/scenario-actual.json")
    try? FileManager.default.createDirectory(at: actual.deletingLastPathComponent(), withIntermediateDirectories: true)
    try? bytes(snapshot).write(to: actual)
    fail(
        "The behaviour snapshot changed. Actual output: .build/scenario-actual.json\n  "
            + problems.joined(separator: "\n  "))
}
print(
    "Passed the \(run.steps.count)-step behaviour snapshot: register, Ask, match, enquiry, quote acceptance, checkout, "
        + "cash receipt, completion, review, refund, invoice, wallet settlement and account deletion.")
