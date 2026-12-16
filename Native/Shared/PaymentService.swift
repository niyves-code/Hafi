import Foundation

enum Tender:String,Codable,CaseIterable {
    case lumi="Lumicash",eco="EcoCash",card="Credit / debit card",cash="Cash"
    var billing:PayMethod {self == .cash ? .cash:self == .card ? .card:.mobile}
}
enum Escrow:String,Codable {
    case pending="Pending",held="Held",released="Released",refunded="Refunded",disputed="Disputed",received="Cash received",void="Cancelled"
}
struct Payment:Codable,Equatable {
    var method=Tender.lumi,state=Escrow.pending
    var fee=0
    var label:String {state == .disputed ? "Disputed · Funds held":state.rawValue}
}

// A token-only simulator. No card inputs, PANs, CVVs, wallet PINs or gateway keys.
enum PaymentService {
    static func options(_ delivery:Delivery)->[Tender] {
        Tender.allCases.filter{$0 != .cash || delivery == .pickup || delivery == .seller}
    }
    static func authorize(_ order:inout Trade,approved:Bool)->String? {
        guard order.payment.state == .pending,options(order.delivery).contains(order.payment.method) else{return "Choose an eligible payment method."}
        guard approved else{return order.payment.method == .card ? "The mock card issuer declined this payment.":"The wallet prompt was declined or timed out."}
        if order.payment.method != .cash {
            order.payment.state = .held
            order.payment.fee=TaxConfig.tax(order.itemsTotal,OrderConfig.platformBasisPoints)
        }
        return nil
    }
    static func receive(_ order:inout Trade){
        if order.payment.method == .cash && order.payment.state == .pending {order.payment.state = .received}
    }
    static func release(_ order:inout Trade){
        if order.payment.state == .held {order.payment.state = .released}
    }
    static func reverse(_ order:inout Trade){
        order.payment.state = order.payment.state == .pending ? .void:.refunded
        order.payment.fee=0
    }
    // A post-release claim needs a gateway-supported payout reversal in production.
    static func reserveClaim(_ order:inout Trade){
        if order.payment.state == .released {order.payment.state = .held}
    }
    static func freeze(_ order:inout Trade){
        reserveClaim(&order)
        if order.payment.state == .held {order.payment.state = .disputed}
    }
}
