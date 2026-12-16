import Foundation

struct OrderNotice:Codable,Equatable,Identifiable {
    var id=UUID().uuidString
    let user:Int,order:String,time:Double,message:String,sms:Bool
    var detail:String {OrderService.stamp(time)+(sms ? " · SMS preview":"")}
}
enum NotificationService {
    static func publish(_ m:inout Market,_ o:Trade,_ event:OrderEvent) {
        let recipients=Set([o.buyer,o.seller,o.rider].compactMap{$0})
        for user in recipients {
            let paid=[OrderStage.paid,.refunded].contains(event.stage)
            guard m.members[user].account.alerts[paid ? 3:0] else{continue}
            let text=o.number+" · "+event.title+" · "+o.title
            let notice=OrderNotice(user:user,order:o.id,time:event.time,message:text,sms:OrderConfig.reminderSteps.contains(event.stage))
            m.orderNotices.insert(notice,at:0)
        }
    }
    static func commissionReminder(_ m:inout Market,_ o:Trade,_ time:Double,_ owed:Int) {
        guard m.members[o.seller].account.alerts[3] else{return}
        let message="Cash commission · "+WalletService.money(owed)+" of "+WalletService.money(OrderConfig.cashDebtLimit)+". Settle in Seller Wallet to keep accepting cash."
        m.orderNotices.insert(OrderNotice(user:o.seller,order:o.id,time:time,message:message,sms:false),at:0)
    }
    static func inbox(_ m:Market)->[OrderNotice] {
        m.me.notifications ? m.orderNotices.filter{$0.user==m.current}:[]
    }
}

extension Market {
    // Resolve opaque IDs in the current account. Never trust a destination from an intent.
    func notifiedOrder(_ id:String)->Trade? {
        guard let n=orderNotices.first(where:{$0.id==id && $0.user==current}) else{return nil}
        return trades.first{$0.id==n.order && $0.party(current)}
    }
    func linkedOrder(_ b:Bill)->Trade? {
        trades.first{$0.party(current) && ($0.bill==b.id || $0.credit==b.id || ($0.reference==b.reference && $0.seller==b.seller && $0.buyer==b.buyer))}
    }
    func issuedDocument(_ r:Record)->Bill? {
        documents.first{$0.buyer==current && $0.seller==r.seller && $0.reference==(r.askID ?? r.id) && $0.kind != .credit && $0.issued != nil}
    }
}
