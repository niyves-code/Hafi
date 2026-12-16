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
            let text=o.number+" · "+event.title+" · "+o.title
            let notice=OrderNotice(user:user,order:o.id,time:event.time,message:text,sms:OrderConfig.reminderSteps.contains(event.stage))
            m.orderNotices.insert(notice,at:0)
        }
    }
    static func inbox(_ m:Market)->[OrderNotice] {
        m.me.notifications ? m.orderNotices.filter{$0.user==m.current}:[]
    }
}
