import Foundation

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
        return adjusted/5*C.rating + Double(count)/(Double(count)+C.volumeScale)*C.volume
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
        for order in records where order.seller==seller && order.cancelled != true && order.buyer != seller {
            guard let review=order.review else{continue}
            if let item,order.listingID != item {continue}
            let value=item==nil ? review.shop:review.service
            result.buckets[value-1]+=1
        }
        return result
    }
    func score(_ seller:Int,_ listing:Listing,_ now:Int)->Double {
        typealias C=RankingConfig
        let p=ShopService.provider(self,seller,listing.walletShop ?? WalletService.primary)
        let shop=stars(seller), service=stars(seller,item:listing.id)
        let share=service.count>0 ? C.serviceShare:0
        let quality=shop.quality*(1-share)+service.quality*share
        let km=p.km ?? C.unknownDistanceKm
        let days=listing.bookable ? p.daysUntilOpen(now):7
        let ready=days==7 ? 0:C.availability/Double(1+days)
        return quality+ready+C.distance/(1+km/C.distanceScaleKm)+(p.isNew(now) ? C.newBoost:0)
    }
    func search(_ term:String,today:Int=Days.today,filter:RateFilter=RateFilter())->[(Int,Listing)] {
        let query=AIService.clean(term)
        let category=AIService.category(query)
        let values=visible.filter {seller,item in
            guard filter.accepts(item) else{return false}
            let shop=ShopService.get(self,seller,item.walletShop ?? WalletService.primary)
            let text=AIService.clean([item.name,item.summary,shop["name"],shop["short"]].joined(separator:" "))
            return query.isEmpty || text.contains(query) || (category != "Other" && AIService.category(item.name)==category && AIService.compatible(query,with:item.name,category:category))
        }
        return values.map{pair in (pair,score(pair.0,pair.1,today))}.sorted{$0.1>$1.1}.map{$0.0}
    }
    func reputation(_ seller:Int)->String {
        let provider=members[seller].profile
        return (provider.isNew(Days.today) ? "New · ":"")+stars(seller).label+(provider.km.map{" · \($0) km"} ?? "")
    }
    func eligible(_ r:Record,today:Int=Days.today)->Bool {
        r.buyer==current && r.seller != current && members.indices.contains(r.seller)
            && r.cancelled != true && r.date<=today && (r.review?.editable(today) ?? true)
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
