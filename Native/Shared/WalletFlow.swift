import Foundation
import HafiKernel

// Shared presentation state. Amounts are rechecked by WalletService on confirmation.
struct WalletFlow:Codable {
    var shop:String?,origin:String?
    var month=Days.start(Days.today)
    var action=WalletService.Transfer.withdraw
    var expected=0,network=0
    var receipt=""
    static let networks:[Tender]=[.lumi,.eco]
    func months(_ m:Market)->[Int] {
        let start=Days.start(WalletService.history(m,shop:shop).first?.day ?? Days.today)
        var result=[Days.start(Days.today)]
        while let last=result.last,last>start {result.append(Days.start(last,-1))}
        return result
    }
}

extension OrderFlow {
    private typealias W=WalletService
    mutating func walletUpdate(_ m:inout Market,_ action:String,_ i:Int){
        let shop=walletView.shop
        walletView.receipt=""
        switch action {
        case "back": page="wallet";fields.removeValue(forKey:"walletPhone")
        case "walletShop":
            let choices:[String?]=[nil]+W.shops(m).map{$0.id}
            guard choices.indices.contains(i) else{return}
            walletView.shop=choices[i]
        case "walletLog","walletStatement":
            page=action;walletView.month=Days.start(Days.today)
        case "walletMonth":
            let choices=walletView.months(m)
            if choices.indices.contains(i){walletView.month=choices[i]}
        case "walletOrder":
            guard m.trades.indices.contains(i),m.trades[i].seller==m.current else{return}
            walletView.origin=page;show(m,m.trades[i])
        case "walletSettle","walletWithdraw":
            walletView.action=action=="walletSettle" ? .settle:.withdraw
            walletView.expected=W.transferAmount(W.balance(m,shop:shop),walletView.action)
            let phone=walletView.action == .settle ? BillingParty(m.me).phone:""
            fields["walletPhone"]=Market.phoneOK(Market.identity(phone)) ? phone:""
            page="walletTransfer"
        case "walletNetwork":
            if WalletFlow.networks.indices.contains(i){walletView.network=i}
        case "walletConfirm" where page=="walletTransfer":
            let network=WalletFlow.networks[walletView.network]
            if let error=W.transfer(&m,shop:shop,action:walletView.action,network:network,
                    phone:fields["walletPhone"] ?? "",expected:walletView.expected,registered:walletView.action == .withdraw){
                failure=error;return
            }
            let label=walletView.action == .withdraw ? "Withdrawal":"Settlement"
            walletView.receipt=label+" simulated · "+W.money(walletView.expected)+(walletView.action == .withdraw ? " to registered payout account":" via "+network.rawValue)
            fields.removeValue(forKey:"walletPhone")
            page="wallet"
        default:break
        }
    }

    func walletBlocks(_ m:Market)->[Block] {
        let selected=walletView.shop,shops=W.shops(m)
        let names=["All shops"]+shops.map{$0.name}
        let index=shops.firstIndex{$0.id==selected}.map{$0+1} ?? 0
        var b=[Block]()
        func metric(_ name:String,_ value:Int){b.append(Block("metric",name,W.money(value)))}
        func entry(_ row:W.Entry,_ title:String,_ extra:String=""){
            let branch=shops.first{$0.id==row.shop}?.name ?? ""
            let name=selected==nil ? branch+" · ":""
            let info=name+row.reference+"\n"+OrderService.stamp(row.time)+"\n"+row.detail+extra
            if let id=row.order,let i=m.trades.firstIndex(where:{$0.id==id && $0.seller==m.current}){
                b.append(Block("row",title,info,"o.walletOrder",[],i))
            }else{b.append(Block("card",title,info))}
        }
        switch page {
        case "wallet":
            let total=W.balance(m,shop:selected)
            b.append(Block("balance",W.money(total.net),"Available less cash commission owed"))
            if !walletView.receipt.isEmpty {b.append(Block("event",walletView.receipt,"No money moved."))}
            b.append(Block("period","Shop",names[index],"o.walletShop",names,index))
            metric("Held in escrow",total.held)
            metric("Available balance",total.available)
            metric("Commission owed",total.owed)
            let minimum=OrderConfig.minimumWithdrawal
            b.append(total.net>=minimum && total.net>0 ? Block("button","Withdraw","","o.walletWithdraw"):Block("disabled","Withdraw"))
            b.append(total.owed>0 ? Block("link","Settle now","","o.walletSettle"):Block("disabled","Settle now"))
            b.append(Block("row","Transaction history","Orders, payments and running balance","o.walletLog"))
            b.append(Block("row","Monthly statements","Commission charged and settled","o.walletStatement"))
            let limit=OrderConfig.cashDebtLimit
            for shop in shops where selected==nil || shop.id==selected {
                let debt=W.balance(m,shop:shop.id).owed
                if debt>=W.warningAt {
                    let status=debt>limit ? "New cash orders paused":"Near cash limit"
                    b.append(Block("card",status+" · "+shop.name,W.money(debt)+" of "+W.money(limit)+" owed. Settle now or use your next digital payout."))
                }
            }
            b.append(Block("note","Minimum withdrawal · "+W.money(minimum)+"\nCash debt limit per shop · "+W.money(limit)+"\nMobile money transfers are simulated."))
        case "walletTransfer":
            let pay=walletView.action == .settle
            let networks=WalletFlow.networks.map{$0.rawValue}
            let i=walletView.network
            b.append(Block("hero",pay ? "Settle commission":"Withdraw",names[index]))
            metric(pay ? "Amount to settle":"Net payout",walletView.expected)
            if !pay {
                for branch in shops where (selected==nil || selected==branch.id) && W.balance(m,shop:branch.id).net>0 {
                    b.append(Block("card",branch.name,ShopService.get(m,m.current,branch.id).payout))
                }
            }else{
            b.append(Block("period","Network",networks[i],"o.walletNetwork",networks,i))
            b.append(Block("field","Mobile money number",fields["walletPhone"] ?? "","walletPhone"))
            }
            b.append(Block("note","Simulation only. Your demo ledger will update. No money will move."))
            b.append(Block("button",pay ? "Confirm settlement":"Confirm withdrawal","","o.walletConfirm"))
        case "walletLog":
            let log=W.history(m,shop:selected)
            b.append(Block("hero","Transaction history",names[index]+" · Newest first"))
            var running=W.balance(m,shop:selected).net
            for row in log.reversed(){
                let amount=row.kind == .netting ? -row.debt:row.change
                let plus=amount>0 && row.kind != .netting ? "+":""
                entry(row,row.kind.rawValue+" · "+plus+W.money(amount),"\nNet balance · "+W.money(running))
                running-=row.change
            }
            if log.isEmpty {b.append(Block("note","No transactions yet. Complete an order to see your first entry."))}
        case "walletStatement":
            let months=walletView.months(m)
            let choices=months.map{Days.text($0,monthOnly:true)}
            let i=months.firstIndex(of:walletView.month) ?? 0
            let statement=W.statement(m,shop:selected,month:months[i])
            b.append(Block("hero","Commission statement","Hafi · "+names[index]+(i==0 ? " · Month to date":"")))
            b.append(Block("period","Month",choices[i],"o.walletMonth",choices,i))
            metric("Opening debt",statement.opening)
            metric("Total commission",statement.total)
            metric("Settled",statement.settled)
            metric("Balance owed",statement.owed)
            b.append(Block("disabled","Download · Coming Soon"))
            if statement.charges.isEmpty {b.append(Block("note","No charges this month. Check another period or shop."))}
            for row in statement.charges.reversed(){entry(row,row.kind.rawValue+" · "+W.money(row.charge))}
        default:break
        }
        if !failure.isEmpty {b.insert(Block("error",failure),at:0)}
        return b
    }
}
