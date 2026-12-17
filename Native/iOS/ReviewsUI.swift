import SwiftUI
@testable import HafiLegacy

struct SaveShop:View {
    @Binding var market:Market
    let seller:Int
    var body:some View {
        if seller != market.current {
            HStack {
                let heart=market.me.favorites?.contains(seller)==true
                let saved=market.me.bookmarks?.contains(seller)==true
                Button(heart ? "Favorited":"Favorite",systemImage:heart ? "heart.fill":"heart"){market.toggleSave(seller,favorite:true)}
                Spacer()
                Button(saved ? "Bookmarked":"Bookmark",systemImage:saved ? "bookmark.fill":"bookmark"){market.toggleSave(seller,favorite:false)}
            }.buttonStyle(.borderless).font(.subheadline)
        }
    }
}

struct FavoritesView:View {
    @Binding var market:Market
    @Environment(\.dismiss) private var dismiss
    var body:some View {
        List {
            ForEach(market.saved,id:\.self){id in
                let p=market.members[id].profile
                Section {
                    NavigationLink {ShopReviews(market:$market,seller:id)} label:{
                        VStack(alignment:.leading,spacing:6){
                            Text(p.name).font(.headline)
                            Text(p.area+" · "+market.reputation(id)).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                    SaveShop(market:$market,seller:id)
                    Button("Ask again",systemImage:"arrow.uturn.right.circle"){dismiss();market.askAgain(id)}
                }
            }
        }.marketList($market).navigationTitle("Favorites")
        .overlay{if market.saved.isEmpty {ContentUnavailableView("No saved shops",systemImage:"heart",description:Text("Bookmark or favorite a shop from a listing."))}}
    }
}
struct RatingForm:View {
    @Binding var market:Market
    let order:Record
    @Environment(\.dismiss) private var dismiss
    @State private var shop=0
    @State private var service=0
    @State private var text=""
    @State private var photo=[Attachment]()
    @State private var problem=false
    func stars(_ title:String,_ value:Binding<Int>)->some View {
        VStack(alignment:.leading,spacing:12){
            Text(title).font(.headline)
            HStack(spacing:12) {
                ForEach(1...5,id:\.self){i in
                    Button{value.wrappedValue=i} label:{
                        Image(systemName:i<=value.wrappedValue ? "star.fill":"star").font(.title2).foregroundStyle(.orange).frame(minHeight:36)
                    }.accessibilityLabel("\(title) \(i) stars")
                }
            }.buttonStyle(.borderless).dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        }
    }
    var body:some View {
        Form {
            Section(order.provider){stars("Shop",$shop)}
            Section(order.item){stars("Service or item",$service)}
            Section{
                TextField("Write a review (optional)",text:$text,axis:.vertical).lineLimit(3...8)
                Pictures(photos:$photo,limit:1)
            } footer:{Text("Public review · Editable for \(RankingConfig.editDays) days from your first rating.")}
            if problem {Text("This purchase is no longer eligible for changes.")}
            Button("Save rating"){
                if market.rate(order.id,shop:shop,service:service,text:text,photo:photo.first){dismiss()}else{problem=true}
            }.disabled(shop==0 || service==0)
        }.scrollDismissesKeyboard(.interactively).navigationTitle("Verified rating")
        .onAppear{if let r=order.review {shop=r.shop;service=r.service;text=r.text;photo=r.photo.map{[$0]} ?? []}}
    }
}

struct ShopReviews:View {
    @Binding var market:Market
    let seller:Int
    var key=WalletService.primary
    @State private var chatID:String?
    @State private var chatting=false
    @Environment(\.dismiss) private var dismiss
    @State private var replies=[String:String]()
    var body:some View {
        let stats=market.stars(seller)
        let p=ShopService.provider(market,seller,key)
        let d=ShopService.get(market,seller,key)
        List {
            Section {
                ProfileHeader(banner:d.banner,photo:d.logo,initials:String(p.name.prefix(1)))
                Text(p.name).font(.title2.bold())
                Text(d["category"]+" · "+d["area"]).foregroundStyle(.secondary)
                if seller != market.current && ShopService.open(market,seller,key){
                    Button("Ask this shop",systemImage:"bubble.left.and.text.bubble.right"){market.askAgain(seller,shopKey:key);dismiss()}
                    Button("Chat",systemImage:"message"){chatID=ShopService.chat(&market,seller,key);chatting=chatID != nil}
                        .disabled(ChatService.blocked(market,seller))
                }
                DisclosureGroup("About this shop"){
                    let lines=ShopService.summary(market,seller,key)
                    ForEach(lines.indices,id:\.self){Text(lines[$0])}
                }
                DisclosureGroup("Listings"){
                    let listings = p.listings.filter {
                        ($0.walletShop ?? WalletService.primary) == key
                            && (seller == market.current
                                || MatchingService.available(market, seller: seller, item: $0, quantity: 1))
                    }
                    if listings.isEmpty {Text("No listings yet")}
                    ForEach(listings){item in NavigationLink(item.name){ListingDetail(market:$market,item:item,seller:seller)}}
                }
                Text(market.reputation(seller)).foregroundStyle(Color.hafi).font(.headline)
                ForEach((1...5).reversed(),id:\.self){i in
                    HStack {
                        Text("\(i) ★").foregroundStyle(.orange)
                        ProgressView(value:Double(stats.buckets[i-1]),total:Double(max(1,stats.count)))
                        Text("\(stats.buckets[i-1])").monospacedDigit()
                    }.font(.caption)
                }
                SaveShop(market:$market,seller:seller)
                DisclosureGroup("Working calendar"){WorkCalendar(provider:p,busy:market.blockedHours(seller))}
            }
            if stats.count==0 {Text("No ratings yet. Reviews appear after a completed purchase.")}
            // Only reviews that count toward the stars are listed as verified purchases.
            let counted = market.records.filter {
                $0.seller == seller && $0.review != nil && market.verifiedPurchase($0)
            }
            ForEach(counted) { r in
                reviewSection(r)
            }
        }.marketList($market).navigationTitle("Shop reviews").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented:$chatting){ChatsView(market:$market,selected:chatID)}
    }
    @ViewBuilder private func reviewSection(_ r:Record)->some View {
                if let review=r.review {
                    Section("Verified purchase · "+Days.text(review.written)) {
                        if market.members.indices.contains(r.buyer){
                            let buyer=market.members[r.buyer]
                            HStack{Portrait(photo:buyer.profile.avatar,initials:buyer.initials);Text(buyer.fullName)}
                        }
                        VStack(alignment:.leading,spacing:8){
                            Text("Shop \(review.shop) ★  ·  Service \(review.service) ★").bold()
                            if !review.text.isEmpty {Text(review.text)}
                            if let photo=review.photo {Thumbnail(p:photo)}
                            if let answer=review.reply {Text("Owner · "+answer).foregroundStyle(.secondary)}
                        }
                        if seller==market.current && review.reply==nil {
                            TextField("Public reply",text:Binding(get:{replies[r.id] ?? ""},set:{replies[r.id]=$0}))
                            Button("Reply once"){market.replyReview(r.id,replies[r.id] ?? "")}.disabled((replies[r.id] ?? "").trimmingCharacters(in:.whitespacesAndNewlines).isEmpty)
                        }
                        if r.buyer != market.current {
                            if review.flags[market.current] != nil {Text("Reported · Local demo").font(.footnote)}
                            else {Menu("Report review",systemImage:"flag"){
                                ForEach(["Fake","Abusive"],id:\.self){reason in Button(reason){market.reportReview(r.id,reason)}}
                            }}
                        }
                    }
                }
    }
}
