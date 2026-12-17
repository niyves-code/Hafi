import Foundation
import HafiKernel

// Local preview only. The backend must resolve the authenticated merchant, lock the
// affected accounts and post entries + order transitions atomically at integration.
struct WalletService:Codable,Equatable {
    struct Shop:Codable,Equatable,Identifiable {
        let id:String,name:String
    }
    enum Kind:String,Codable {
        case release="Escrow release",commission="Commission",cash="Cash commission"
        case settlement="Settlement",netting="Cash debt deducted",payout="Payout"
        case reversal="Refund reversal",suspension="Commission suspended"
    }
    // Positive debt is money owed to Hafi. Netting moves both columns equally.
    struct Entry:Codable,Equatable,Identifiable {
        let id:String,owner:Int,shop:String,time:Double,kind:Kind
        let order:String?,reference:String,detail:String
        let available:Int,debt:Int,charge:Int
        var day:Int {OrderService.day(time)}
        var change:Int {available-debt}
        var settled:Int {charge-debt}
    }
    struct Balance:Equatable {
        var held=0,available=0,owed=0
        var net:Int {available-owed}
    }
    struct Sales {
        var cash=0,digital=0,commission=0
        var gross:Int {cash+digital}
        var net:Int {gross-commission}
        var rows:[(String,Int)] {
            [("Gross sales",gross),("Cash sales",cash),("Digital sales",digital),
             ("Hafi commission",commission),("Net earnings",net)]
        }
    }
    struct Statement {
        let opening:Int,charges:[Entry],settled:Int
        var total:Int {charges.reduce(0){$0+$1.charge}}
        var owed:Int {opening+total-settled}
    }

    private var entries=[Entry]()
    static let primary="main"
    static func shops(_ m:Market)->[Shop] {
        [Shop(id:primary,name:m.shop.name)]+(m.me.branches ?? [])
    }
    static func rate(_ o:Trade)->Int {
        o.payment.commissionRate ?? OrderConfig.categoryCommission[o.category ?? ""] ?? OrderConfig.commissionBasisPoints
    }
    static func amount(_ o:Trade)->Int {
        let bps=rate(o)
        // Round once to the nearest whole franc, including half-franc ties.
        return o.total/10000*bps + (o.total%10000*bps+5000)/10000
    }
    static func money(_ n:Int)->String {
        (n<0 ? "−":"")+ServiceRate.money(abs(n))
    }
    static func history(_ m:Market,shop:String?=nil)->[Entry] {
        (m.wallet?.entries ?? []).filter{$0.owner==m.current && (shop==nil || $0.shop==shop)}
            .sorted{$0.time<$1.time}
    }
    static func balance(_ m:Market,shop:String?=nil)->Balance {
        var result=Balance()
        for row in history(m,shop:shop){
            result.available+=row.available
            result.owed+=row.debt
        }
        for o in m.trades where o.seller==m.current && (shop==nil || o.shopKey==shop) {
            if o.payment.method != .cash && [.held,.disputed].contains(o.payment.state){result.held+=o.total}
        }
        return result
    }
    private static func debt(_ m:Market,_ o:Trade)->Int {
        (m.wallet?.entries ?? []).reduce(0){$0+($1.owner==o.seller && $1.shop==o.shopKey ? $1.debt:0)}
    }
    static func canAccept(_ m:Market,_ o:Trade)->Bool {
        o.payment.method != .cash || debt(m,o)<=OrderConfig.cashDebtLimit
    }
    static var warningAt:Int {(OrderConfig.cashDebtLimit*OrderConfig.debtReminderPercent+99)/100}
    private static func post(_ m:inout Market,_ owner:Int,_ shop:String,_ time:Double,_ kind:Kind,
                             order:Trade?=nil,available:Int=0,debt:Int=0,charge:Int=0,detail:String=""){
        if m.wallet==nil {m.wallet=WalletService()}
        let id=UUID().uuidString
        let row=Entry(id:id,owner:owner,shop:shop,time:time,kind:kind,order:order?.id,
                      reference:order?.number ?? "TX-"+String(id.prefix(8)),detail:detail,
                      available:available,debt:debt,charge:charge)
        m.wallet?.entries.append(row)
        if debt>0,let order {
            let owed=Self.debt(m,order)
            if owed>=warningAt && owed-debt<warningAt {
                NotificationService.commissionReminder(&m,order,time,owed)
            }
        }
    }
    static func record(_ m:inout Market,_ o:Trade,_ time:Double){
        guard !o.problem,!o.closed, o.placed != nil,
              m.wallet?.entries.contains(where:{$0.order==o.id && ($0.kind == .cash || $0.kind == .release)}) != true else{return}
        let fee=amount(o),owner=o.seller,shop=o.shopKey
        let info=o.title+" · "+TaxConfig.rateLabel(rate(o))
        if o.payment.method == .cash {
            guard o.payment.state == .received else{return}
            post(&m,owner,shop,time,.cash,order:o,debt:fee,charge:fee,detail:info)
        }else{
            guard o.payment.state == .released,o.completed != nil else{return}
            post(&m,owner,shop,time,.release,order:o,available:o.total,detail:o.title)
            post(&m,owner,shop,time,.commission,order:o,available:-fee,charge:fee,detail:info)
            let offset=min(debt(m,o),o.total-fee)
            if offset>0 {
                post(&m,owner,shop,time,.netting,order:o,available:-offset,debt:-offset,detail:"Applied to cash commission")
            }
        }
    }
    // Reverse exactly what was posted. A settled cash charge is credited to
    // available funds. A recovered payout can leave a negative available balance.
    static func reverse(_ m:inout Market,_ o:Trade,_ time:Double,disputed:Bool=false){
        let rows=(m.wallet?.entries ?? []).filter{$0.order==o.id && $0.owner==o.seller}
        guard !rows.contains(where:{$0.kind == .reversal || $0.kind == .suspension}),
              let original=rows.first(where:{$0.kind == .cash || $0.kind == .commission}) else{return}
        let fee=original.charge
        let cash=original.kind == .cash
        let offset=rows.first{$0.kind == .netting}.map{-$0.debt} ?? 0
        // If the underlying cash sale was also reversed, its debt must not
        // reappear when the digital sale that covered it is later refunded.
        let owed=debt(m,o)
        let cashIDs=Set((m.wallet?.entries ?? []).filter{$0.kind == .cash}.compactMap{$0.order})
        let outstanding=(m.wallet?.entries ?? []).filter{$0.owner==o.seller && $0.shop==o.shopKey}.reduce(0){
            $0+(cashIDs.contains($1.order ?? "") ? $1.charge:0)+($1.kind == .settlement ? $1.debt:0)
        }
        let adjustment=cash ? -min(fee,owed):min(offset,max(0,outstanding-owed))
        let restored=cash ? fee+adjustment:fee-o.total+adjustment
        post(&m,o.seller,o.shopKey,time,disputed ? .suspension:.reversal,order:o,
             available:restored,debt:adjustment,charge:-fee,detail:o.title+" · commission reversed "+money(fee))
    }
    static func migrate(_ m:inout Market){
        guard m.wallet==nil else{return}
        m.wallet=WalletService()
        let old=m.trades.sorted{($0.completed ?? $0.placed ?? 0)<($1.completed ?? $1.placed ?? 0)}
        for var o in old where !o.closed && !o.problem {
            if let i=m.trades.firstIndex(where:{$0.id==o.id}){
                o.payment.commissionRate=rate(o)
                m.trades[i].payment.commissionRate=o.payment.commissionRate
            }
            let paid=o.events.first{$0.stage == .paid}?.time
            if let date=o.payment.method == .cash ? paid:o.completed {record(&m,o,date)}
        }
    }
    static func split(_ m:Market,_ o:Trade)->[(String,Int)] {
        guard m.current==o.seller else{return []}
        let reversed=o.closed || o.stage == .disputed || (o.stage == .requested && o.payment.method != .cash)
        let fee=reversed ? 0:amount(o)
        let offset=reversed ? 0:-(m.wallet?.entries.first{$0.order==o.id && $0.kind == .netting}?.debt ?? 0)
        var rows=[("Order amount",o.total),("Hafi commission",fee)]
        if offset>0 {rows.append(("Cash debt deducted",offset))}
        rows.append(("Seller receives",reversed ? 0:o.total-fee-offset))
        return rows
    }

    static func statement(_ m:Market,shop:String?,month:Int)->Statement {
        let log=history(m,shop:shop)
        let start=Days.start(month)
        let current=log.filter{(start..<Days.start(start,1)).contains($0.day)}
        return Statement(opening:log.filter{$0.day<start}.reduce(0){$0+$1.debt},
                         charges:current.filter{$0.charge != 0},settled:current.reduce(0){$0+$1.settled})
    }
    static func sales(_ m:Market,range:ClosedRange<Int>)->Sales {
        var totals=Sales()
        // Sales are recognized on completion. A reversal in a later reporting
        // period offsets the original sale on the date of the claim or refund.
        for o in m.trades where o.seller==m.current {
            guard let completed=o.completed else{continue}
            let reversed=o.events.first{event in
                event.time>=completed && ([.refunded,.cancelled,.disputed].contains(event.stage)
                    || (event.stage == .requested && o.payment.method != .cash))
            }
            let sign=(range.contains(OrderService.day(completed)) ? 1:0) -
                (reversed.map{range.contains(OrderService.day($0.time)) ? 1:0} ?? 0)
            if o.payment.method == .cash {totals.cash+=sign*o.total}
            else {totals.digital+=sign*o.total}
            totals.commission+=sign*amount(o)
        }
        return totals
    }

    enum Transfer:String,Codable {case settle="Settle now",withdraw="Withdraw"}
    static func transferAmount(_ balance:Balance,_ action:Transfer)->Int {
        action == .settle ? balance.owed:max(0,balance.net)
    }
    static func transfer(_ m:inout Market,shop:String?,action:Transfer,network:Tender,phone:String,
                         expected:Int,time:Double=OrderService.now,registered:Bool=false)->String? {
        let selected=shops(m).filter{shop==nil || $0.id==shop}
        guard !selected.isEmpty,[Tender.lumi,.eco].contains(network),
              (registered && action == .withdraw || Market.phoneOK(Market.identity(phone))) else{return "Choose mobile money and enter a valid phone number."}
        let total=transferAmount(balance(m,shop:shop),action)
        guard total>0,total==expected else{return "Balance changed. Review the amount and try again."}
        if action == .withdraw && total<OrderConfig.minimumWithdrawal {
            return "Minimum withdrawal is "+money(OrderConfig.minimumWithdrawal)+"."
        }
        var work=m,remaining=total
        for branch in selected where remaining>0 {
            let value=min(remaining,transferAmount(balance(work,shop:branch.id),action))
            guard value>0 else{continue}
            let d=ShopService.get(m,m.current,branch.id)
            if registered && d.lastFour.isEmpty{return "Set up payout details for "+branch.name}
            let detail=(registered ? d.payout:network.rawValue+" · ••• "+String(Market.identity(phone).suffix(4)))+" · Simulation"
            let cash=action == .settle
            post(&work,m.current,branch.id,time,cash ? .settlement:.payout,
                 available:cash ? 0:-value,debt:cash ? -value:0,detail:detail)
            remaining-=value
        }
        guard remaining==0 else{return "Could not confirm the balance. Try again."}
        m=work
        return nil
    }
}
extension Trade {
    var shopKey:String {walletShop ?? WalletService.primary}
}
