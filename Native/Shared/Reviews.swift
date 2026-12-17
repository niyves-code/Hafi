import Foundation
import HafiKernel

struct Review:Codable,Equatable {
    var shop:Int, service:Int, written:Int
    var text="", photo:Attachment?, reply:String?
    var flags=[Int:String]()
    func editable(_ now:Int)->Bool {
        now>=written && now-written<RankingConfig.editDays
    }
}

struct Stars:Equatable {
    var buckets=[Int](repeating:0,count:5)
    var count:Int {buckets.reduce(0,+)}
    var sum:Int {buckets.enumerated().reduce(0){$0+($1.offset+1)*$1.element}}
    var average:Double {count==0 ? 0:Double(sum)/Double(count)}
    var top:Bool {count>=RankingConfig.topMinimum && average>=RankingConfig.topAverage}
    var label:String {count==0 ? "No ratings":String(format:"%.1f",average)+" ★ · \(count) ratings"+(top ? " · Top rated":"")}
    var quality:Double {
        typealias C=RankingConfig
        let adjusted=(Double(sum)+C.priorStars*C.priorCount)/(Double(count)+C.priorCount)
        return adjusted / 5
    }
}
extension Provider {
    func isNew(_ today:Int)->Bool {
        guard let opened else{return false}
        return today>=opened && today-opened<RankingConfig.newShopDays
    }
    func daysUntilOpen(_ date:Int)->Int { (0..<7).first{open(date+$0)} ?? 7 }
}

extension Market {
    func stars(_ seller:Int,item:String?=nil)->Stars {
        var result=Stars()
        if item==nil,let buckets=members[seller].profile.sampleCounts {result.buckets=buckets}
        // Only verified purchases count, so a review, edit or reversal changes ranking on the next search.
        for order in records where order.seller == seller && order.review != nil && verifiedPurchase(order) {
            guard let review=order.review else{continue}
            if let item,order.listingID != item {continue}
            let value=item==nil ? review.shop:review.service
            result.buckets[value-1]+=1
        }
        return result
    }
    func reputation(_ seller:Int)->String {
        let provider=members[seller].profile
        return (provider.isNew(Days.today) ? "New · " : "") + stars(seller).label
    }
    // The order behind a purchase record. A placed trade for the same Ask is authoritative.
    func purchaseOrder(_ r: Record) -> Trade? {
        trades.first { $0.id == r.id }
            ?? r.askID.flatMap { key in trades.first { $0.ask == key && $0.placed != nil } }
    }

    // A completed purchase between two different accounts that was not cancelled, refunded,
    // returned or disputed. A legacy record without an order is complete when it was recorded.
    func verifiedPurchase(_ r: Record) -> Bool {
        guard r.buyer != r.seller, r.cancelled != true, members.indices.contains(r.buyer),
            members.indices.contains(r.seller)
        else { return false }
        guard let order = purchaseOrder(r) else { return true }
        return order.id == r.id && order.buyer == r.buyer && order.seller == r.seller
            && order.stage == .completed && order.completed != nil && order.payment.state != .refunded
    }

    func eligible(_ r: Record, today: Int = Days.today) -> Bool {
        r.buyer == current && r.seller != current && me.active && verifiedPurchase(r)
            && members[r.seller].erased != true && r.date <= today && (r.review?.editable(today) ?? true)
    }

    // Tells the buyer whether their rating currently feeds the seller's ranking.
    func ratingStatus(_ r: Record) -> String? {
        guard r.review != nil else { return nil }
        if verifiedPurchase(r) { return "Your rating counts toward this shop’s ranking." }
        if r.cancelled != true, purchaseOrder(r)?.problem == true {
            return "Rating paused while a return or dispute is open."
        }
        return "Rating not counted. This order was refunded or cancelled."
    }
    // Re-read the canonical completed purchase rather than trusting the form.
    @discardableResult mutating func rate(_ order:String,shop:Int,service:Int,text:String="",photo:Attachment?=nil,today:Int=Days.today)->Bool {
        guard let i=records.firstIndex(where:{$0.id==order}),eligible(records[i],today:today),
              (1...5).contains(shop),(1...5).contains(service) else{return false}
        var r=records[i].review ?? Review(shop:shop,service:service,written:today)
        r.shop=shop;r.service=service;r.text=text.trimmingCharacters(in:.whitespacesAndNewlines);r.photo=photo
        records[i].review=r;records[i].rating=shop
        return true
    }
    @discardableResult mutating func replyReview(_ order:String,_ text:String)->Bool {
        let message=text.trimmingCharacters(in:.whitespacesAndNewlines)
        guard let i=records.firstIndex(where:{$0.id==order}),records[i].seller==current,
              records[i].review != nil,records[i].review?.reply==nil,!message.isEmpty else{return false}
        records[i].review?.reply=message;return true
    }
    mutating func reportReview(_ id:String,_ reason:String){
        guard let i=records.firstIndex(where:{$0.id==id}),records[i].buyer != current else{return}
        records[i].review?.flags[current]=reason
    }
    var saved:[Int] {
        let ids=(me.favorites ?? []).union(me.bookmarks ?? [])
        return ids.filter{members[$0].active}.sorted{members[$0].profile.name<members[$1].profile.name}
    }
    mutating func toggleSave(_ id:Int,favorite:Bool){
        guard members.indices.contains(id),id != current else{return}
        var ids=(favorite ? me.favorites:me.bookmarks) ?? []
        ids.formSymmetricDifference([id])
        if favorite {me.favorites=ids}else{me.bookmarks=ids}
    }
    mutating func askAgain(_ seller:Int,shopKey:String?=nil){
        let products=members[seller].profile.listings.filter{
            let key=$0.walletShop ?? WalletService.primary
            return $0.enabled && $0.available && (shopKey==nil || key==shopKey) && ShopService.open(self,seller,key)
        }
        let previous=purchases.first{$0.seller==seller && $0.cancelled != true}
        let item=products.first{$0.id==previous?.listingID} ?? products.first
        var draft=AskDraft(text:item?.name ?? previous?.item ?? "")
        draft.language=me.account.language
        AIService.suggest(&draft)
        draft.target=seller;draft.targetShop=shopKey
        desk.draft=draft
        desk.perform("ask")
    }
}
