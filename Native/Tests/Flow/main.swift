import Foundation
@testable import HafiLegacy
var desk=Desk()
desk.orders=[Request(part:"Repair a window",amount:1,area:"Kinama",due:1)]
desk.perform("reply")
desk.perform("confirm",input:"-1")
precondition(!desk.warning.isEmpty)
desk.perform("confirm",input:"6200")
desk.perform("pick")
desk.perform("collect")
desk.perform("close")
let decoded = try JSONDecoder().decode(Desk.self,from:JSONEncoder().encode(desk))
precondition(decoded.orders[0].collected == true && decoded.orders[0].chosen == 0)
desk.perform("ask")
desk.perform("language")
precondition(desk.tabs.first=="Ask")
print("Passed request validation, quotes, stock confirmation, pickup, local restore, cancellation and language checks.")
desk.perform("profile")
precondition(desk.tab == 3 && desk.tabs == ["Ask","Requests","Shop","Profile","More"])
desk.perform("more")
precondition(desk.tab == 4)
desk.perform("area",value:1)
desk.perform("language")
precondition(desk.tabs[3]=="Profil" && desk.tabs[4]=="Plus" && desk.blocks.contains{$0.kind=="choice" && $0.index==1})
desk.perform("shop")
precondition(desk.tab == 2)
desk.perform("history")
precondition(desk.tab == 1)
desk.perform("ask")
precondition(desk.tab == 0 && desk.area==1)
print("Passed five-tab routing and preferences checks.")
let end=Days.day(2026,3,12)
precondition(Days.period(0,until:end).lowerBound==Days.day(2026,3,9))
precondition(Days.period(1,until:end).lowerBound==Days.day(2026,3,1))
precondition(Days.period(2,until:end).lowerBound==Days.day(2026,1,1))
precondition(Days.period(3,until:end).lowerBound==Days.day(2025,10,1))
precondition(Days.period(4,until:end)==Days.day(2026,1,1)...end)
precondition(Days.period(4,until:Days.day(2026,1,1)).count==1)
precondition(Days.period(1,until:Days.day(2024,2,29)).count==29)
var m=Market(today:end)
let testToken=m.me.verifier
precondition(!m.login(Market.email,"bad"))
precondition(m.login(Market.email,testToken))
precondition(m.report(4,today:end).entries.count==3)
precondition(m.report(4,today:end).total==m.report(4,today:end).breakdown.reduce(0){$0+$1.1})
precondition(m.register("25712345678","token",["A","B","C"]))
precondition(m.purchases.isEmpty && m.me.fullName=="A B C")
var item=Listing(name:"Cut",summary:"Hair",details:"Cut",price:1000,rate:1850)
precondition(item.tax==185 && item.total==1185 && Listing.parseRate("18.50")==1850)
m.save(item);item.enabled=false;m.save(item)
func publishShop(_ m:inout Market) {
    var d=ShopService.get(m,m.current)
    d.billing.phone=m.me.account.phone;d.billing.address="Kinama"
    d["category"]="Goods";d["fee"]="0";d.status=0;d.days=Array(0..<7)
    d.holder=m.me.fullName;d.logo=Attachment(file:"test.jpg",hint:"")
    precondition(ShopService.save(&m,key:WalletService.primary,details:d,number:m.me.account.phone)==nil)
}
let owner=m.current
precondition(!ShopService.open(m,owner))
publishShop(&m)
precondition(m.shop.listings.count==1)
precondition(m.login(Market.email,testToken))
precondition(!m.visible.contains{$0.1.id==item.id})
m.members[owner].profile.listings[0].enabled=true
precondition(m.visible.contains{$0.1.id==item.id})
m.log(seller:owner,item:item,date:end)
precondition(m.purchases.first?.total==1185)
precondition(m.login("25712345678","token"))
precondition(m.report(4,sales:true,today:end).tax==0)
let manualID=InvoiceService.manual(&m,order:m.records[0].id,today:end)!
precondition(InvoiceService.issue(&m,manualID,method:.cash,today:end))
precondition(m.report(4,sales:true,today:end).tax==185)
precondition(m.report(4,today:end).total==0)
m.shop.toggle(0)
precondition(!m.shop.open(Days.day(2026,3,9)))
print("Passed account separation, listing edits, schedule, invoice, tax and date boundaries.")
do {
    var m = Market(today: end)
    m.installOrderSamples(now: Double(end * 86400))
    m.trades = []
    m.records = []
    let key = WalletService.primary
    let rice = Listing(id: "A", name: "Rice", price: 1000, rate: 1800, service: false)
    for i in m.members.indices {
        var item = rice
        item.id = String(i)
        m.members[i].profile.listings = i <= 2 ? [item] : []
        m.members[i].profile.area = "Kinama"
        m.members[i].profile.sampleCounts = nil
        m.members[i].shops?[key]?["pin"] = i == 1 ? "0,0.01" : "0,0.02"
    }
    var draft = AskDraft(text: "2 bags of rice under 2360 BIF", address: "0,0")
    AIService.suggest(&draft)
    func nearby(_ model: Market) -> [Match] { model.matches(draft, today: end) }
    let ranked = nearby(m)
    precondition(ranked.map(\.seller) == [1, 2] && ranked[0].score > ranked[1].score)
    precondition(ranked[0].quote.total == 2360 && abs(ranked[0].quote.km! - 1.112) < 0.002)
    let browse = m.rankedSearch(draft.text, area: "0,0", today: end)
    precondition(browse.map(\.id) == ranked.map(\.id) && browse.map(\.score) == ranked.map(\.score))
    let expected = 40 * (1 - ranked[0].quote.km! / 5) + 35 * 0.7 + 25 + 5
    precondition(abs(ranked[0].score - expected) < 0.001)
    precondition(MatchingService.budgetFit(0, low: nil, high: 0) == 1)
    precondition(MatchingService.budgetFit(1, low: nil, high: 0) == 0)
    precondition(MatchingService.budgetFit(50, low: 100, high: 120) == 0.5)
    precondition(MatchingService.budgetFit(120, low: 100, high: 120) == 1)
    precondition(MatchingService.budgetFit(200, low: 100, high: 120)! < 1)
    precondition(MatchingService.budgetFit(0, low: nil, high: nil) == nil)
    var noBudget = draft
    noBudget.low = ""
    noBudget.high = ""
    let neutral = m.matches(noBudget, today: end)
    precondition(abs(neutral[0].score - ((expected - 25 - 5) * 100 / 75 + 5)) < 0.001)
    var x = m
    x.members[1].erased = true
    x.me.blocked = [2]
    precondition(nearby(x).isEmpty)
    x = m
    x.members[1].shops?[key]?["pin"] = "0,0.045"
    precondition(nearby(x).map(\.seller) == [2])
    x.members[1].shops?[key]?["pin"] = "0,0.0449"
    precondition(nearby(x).count == 2)
    x.members[1].shops?[key]?["pin"] = "invalid"
    precondition(nearby(x).map(\.seller) == [2])
    x = m
    precondition(OrderService.change(&x, 1, "1", 1))
    x.members[1].profile.listings[0].stock = 0
    precondition(nearby(x).map(\.seller) == [2] && x.search("rice").map { $0.0 } == [2])
    precondition(OrderService.checkout(x, seller: 1) == nil)
    x.members[1].profile.listings[0].stock = 2
    var held = Trade(buyer: 3, seller: 1, service: false, products: [BillLine(rice, quantity: 1)], listingIDs: ["1"])
    held.placed = 1
    x.trades = [held]
    precondition(nearby(x).map(\.seller) == [2])
    x = m
    x.members[1].blocked = [0]
    x.members[2].shops?[key]?.status = 1
    precondition(nearby(x).isEmpty)
    x = m
    x.members[1].profile.listings[0].enabled = false
    x.members[2].profile.listings[0].available = false
    precondition(nearby(x).isEmpty)
    x = m
    x.members[1].profile.area = "Kinama East"
    let area = x.rankedSearch("rice", area: "Kinama", today: end)
    precondition(area.count == 1 && area[0].seller == 2 && area[0].quote.km == nil)
    precondition(area[0].distanceLabel.contains("Approx") && !area[0].distanceLabel.contains("km"))
    precondition(x.rankedSearch("rice", area: "", today: end).isEmpty)
    x = m
    x.members[1].shops?[key]?["pin"] = "0,0.02"
    x.members[1].profile.sampleCounts = [0, 0, 0, 0, 1]
    x.members[2].profile.sampleCounts = [0, 0, 0, 40, 160]
    precondition(nearby(x).first?.seller == 2)
    x = m
    for i in 0..<5 {
        var sale = held
        sale.id = "sale-\(i)"
        sale.products.append(BillLine(rice, quantity: 2))
        sale.listingIDs.append("other")
        sale.walletShop = i == 0 ? "annex" : nil
        sale.stage = .completed
        sale.completed = 1
        x.trades.append(sale)
        x.records.append(
            Record(
                id: sale.id, buyer: 3, seller: 1, provider: "Test", area: "Kinama", item: "Rice", date: end,
                amount: 3000, tax: 540, issued: true))
        precondition(MatchingService.completedSales(x, seller: 1) == i + 1)
        let score = nearby(x).first { $0.seller == 1 }!.score
        precondition(abs(score - ranked[0].score + (i == 4 ? 5 : 0)) < 0.001)
    }
    x.trades[0].stage = .refunded
    precondition(MatchingService.completedSales(x, seller: 1) == 4)
    x = m
    x.members[1].branches = [WalletService.Shop(id: "other", name: "Branch")]
    var branch = ShopService.get(x, 1)
    branch["name"] = "Branch"
    x.members[1].shops?["other"] = branch
    var extra = rice
    extra.walletShop = "other"
    x.members[1].profile.listings.append(extra)
    let both = nearby(x)
    precondition(both.count == 3 && Set(both.map(\.id)).count == 3)
    x.members[1].profile.listings.reverse()
    precondition(nearby(x).map(\.id) == both.map(\.id))
    x.desk.draft = draft
    let branchID = both.first { $0.item.id == extra.id }!.id
    let thread = ChatService.enquire(&x, id: branchID)!
    precondition(ChatService.enquire(&x, id: branchID) == thread)
    let room = ChatService.room(x, thread)!
    precondition(room.name == "Branch" && room.quote.listingID == extra.id && room.messages.isEmpty)
    precondition(
        room.quote.total == 0 && x.trades.isEmpty && x.desk.orders.filter { $0.targetShop == "other" }.count == 1)
    x.current = 1
    precondition(!ChatService.room(x, thread)!.subtitle.contains("0,0"))
    x.current = 0
    x.members[1].profile.listings[0].stock = 0
    precondition(ChatService.enquire(&x, id: branchID) == nil)
    print("Nearby search, stock, scoring, sales boundary, branch chat, privacy and stale checkout passed.")
}
var data=Market(today:end)
let initial=data
data.installSeeds(today:end)
precondition(data==initial)
precondition(data.members.allSatisfy{!$0.profile.days.isEmpty && $0.profile.km != nil && $0.profile.stars != nil})
precondition(data.shop.listings.contains{!$0.enabled})
let id=data.shop.listings[0].id
precondition(data.visible.contains{$0.1.id==id})
data.shop.listings[0].enabled=false
precondition(!data.visible.contains{$0.1.id==id})
precondition(Set(data.purchases.map{Days.start($0.date)}).count==12)
precondition(data.purchases.filter{$0.cancelled==true}.allSatisfy{$0.total==0 && !$0.issued})
precondition(data.report(0,today:end).entries.count==1)
precondition(data.insight(1,sales:false,today:end).contains("Transport"))
precondition(Set(data.desk.orders.map{$0.status})==["Open","Has responses","Closed"])
for (text,expected,when) in [("Fix 2 sockets in Kinama today","Electrical",1),("Deux sacs de ciment à Kinama maintenant","Building materials",0),("Nahitaji fundi wa umeme Kinama leo","Electrical",1),("Nkeneye umuceri i Kinama ubu","Groceries",0)]{
    var draft=AskDraft(text:text)
    AIService.suggest(&draft)
    precondition(draft.category==expected && draft.address=="Kinama" && draft.urgency==when)
    draft.edit("Location");draft.address="Home";AIService.suggest(&draft)
    precondition(draft.address=="Home" && !draft.suggested.contains("Location"))
}
var ask=AskDraft(text:"phone")
AIService.suggest(&ask)
precondition(!ask.question.isEmpty)
ask.answer = "Lumitel data Kinama"
AIService.suggest(&ask)
precondition(ask.category=="Mobile & data" && ask.question.isEmpty)
ask=AskDraft(text:"Help",photos:[Attachment(file:"example.jpg",hint:AIService.imageHint("socket",red:1,green:2,blue:3))])
AIService.suggest(&ask)
precondition(ask.category=="Electrical")
ask=AskDraft(text:"Fix 2 sockets in Kinama today")
AIService.suggest(&ask)
precondition(ask.count==2)
// Exercise two providers in the same neighbourhood, including a next-day opening.
data.members[2].profile.area = "Kinama"
data.members[4].profile.sampleCounts = [0, 0, 0, 0, 500]
ask.edit("Urgency")
ask.urgency = 3
let weekend=data.matches(ask,today:Days.day(2026,3,15))
precondition(weekend.first?.quote.shop.contains("Chantal")==true)
precondition(weekend.last?.quote.reason?.contains("Off today")==true)
precondition(weekend.last?.quote.reason?.contains("rated 5/5")==true)
for (query, flag) in [("transport in Ngagara", "cancelled"), ("mechanic in Kamenge", "rated 2/5")] {
    var d=AskDraft(text:query);AIService.suggest(&d)
    precondition(data.matches(d).contains{$0.quote.reason?.contains(flag)==true})
}
ask.low="5000";ask.high="50"
precondition(ask.problem != nil)
ask.high="60000";data.submit(ask)
precondition(data.desk.selected?.quotes.count==2 && data.desk.selected?.status=="Has responses")
let roomID=ChatService.open(&data,0)!
precondition(ChatService.send(&data,roomID,text:"test"))
precondition(data.desk.selected?.quotes[0].messages?.first?.body=="test")
data.desk.perform("pick",value:0)
precondition(data.desk.selected?.status=="Closed")
precondition(data.register("25798765432","another",["Demo","","Two"]))
precondition(data.desk.orders.isEmpty && data.purchases.isEmpty && data.insight(4,sales:false,today:end).contains("No completed"))
precondition(!data.matches(ask).contains{$0.quote.reason?.contains("rated")==true})
print("Seed migration, four languages, edits, matching, photo mock, chat, history privacy, reports and cancellations passed.")
for (text,price) in [("ibiharage",3900),("rice",4600),("saruji",56640),("airtime",1000),("forfait",2000)] {
    var d = AskDraft(text: text, address: text == "saruji" ? "Kamenge" : "Kinama")
    AIService.suggest(&d)
    let results=initial.matches(d,today:end)
    precondition(results.count==1 && results.first?.quote.total==price)
}
var migrated=initial
migrated.seedVersion=nil
migrated.documentStore=nil
migrated.records.removeAll{$0.sample && $0.seller==0}
migrated.members=Array(migrated.members.prefix(4))
migrated.members[0].desk.orders=[]
migrated.members[0].profile.listings[0].name="Existing custom listing"
precondition(migrated.register("25788888888","token",["Another","","Account"]))
migrated.installSeeds(today:end)
precondition(migrated.current==4 && migrated.purchases.isEmpty && migrated.desk.orders.isEmpty)
precondition(migrated.members[0].profile.listings[0].name=="Existing custom listing")
var invalid=AskDraft(text:"Rice",quantity:"99999999999999999")
AIService.suggest(&invalid)
invalid.quantity="99999999999999999"
precondition(invalid.problem != nil && invalid.count<=9999)
print("Product-specific price checks, migration with an extra account and quantity limits passed.")

var social=Market()
let sellerID=2
let service=social.members[sellerID].profile.listings[0]
social.toggleSave(sellerID,favorite:false)
precondition(!social.me.bookmarks!.contains(sellerID) && social.me.favorites!.contains(sellerID))
social.askAgain(sellerID)
precondition(social.desk.draft.target==sellerID)
let cancelled=social.purchases.first{$0.cancelled==true}!
precondition(!social.rate(cancelled.id,shop:5,service:5))
social.log(seller:0,item:service,date:end)
precondition(!social.rate(social.purchases[0].id,shop:5,service:5))
social.log(seller:sellerID,item:service,date:end)
let order=social.purchases[0].id
let before=social.stars(sellerID).count
precondition(!social.rate(order,shop:6,service:4,today:end))
precondition(social.rate(order,shop:3,service:5,today:end))
precondition(social.rate(order,shop:4,service:4,today:end+6))
precondition(!social.rate(order,shop:5,service:4,today:end+7))
precondition(social.stars(sellerID).count==before+1)
precondition(!social.replyReview(order,"no"))
social.current=sellerID
precondition(!social.rate(order,shop:5,service:4,today:end))
precondition(social.replyReview(order,"Thank you") && !social.replyReview(order,"Again"))
social.reportReview(order,"Fake")
precondition(social.records[0].review?.flags[sellerID]=="Fake")
var high=Stars(buckets:[0,0,0,40,160]),single=Stars(buckets:[0,0,0,0,1])
precondition(high.quality>single.quality && high.top && !single.top)
precondition(social.shop.opened==nil)
print("Verified purchase ratings, seven-day edits, owner replies, reports, saves and ranking passed.")

var local=Market()
precondition(ChatService.unread(local)==2 && ChatService.nearby(local).count>=6)
precondition(ChatService.nearby(local).allSatisfy{$0.buyer != local.current && !$0.area.contains("House")})
let near=NearbyFilters(category:1,distance:0,urgency:1)
let job=ChatService.nearby(local,filter:near)[0]
let day=ChatService.slots(local.shop)[0]
precondition(ChatService.respond(&local,job,price:0,slot:day,text:"Hello")==nil)
precondition(ChatService.respond(&local,job,price:20000,slot:"off",text:"Hello")==nil)
let thread=ChatService.respond(&local,job,price:22000,slot:day,text:"I can help.")!
precondition(!ChatService.room(local,thread)!.area.contains("House"))
precondition(ChatService.send(&local,thread,offer:21000))
precondition(!ChatService.accept(&local,thread))
local.current=job.buyer
precondition(ChatService.room(local,thread)!.unread==2)
ChatService.markRead(&local,thread)
precondition(ChatService.room(local,thread)!.unread==0)
precondition(!ChatService.send(&local,thread,location:"1.2,3.4"))
precondition(!ChatService.send(&local,thread,offer:1))
precondition(ChatService.accept(&local,thread))
precondition(ChatService.send(&local,thread,location:"1.2,3.4"))
precondition(ChatService.send(&local,thread,audio:"sample.m4a"))
local.current=0
precondition(ChatService.room(local,thread)!.area.contains("House"))
precondition(ChatService.room(local,thread)!.quote.total==21000)
precondition(!ChatService.nearby(local).contains{$0.id==job.id})
ChatService.report(&local,thread);ChatService.toggleBlock(&local,thread)
precondition(!ChatService.send(&local,thread,text:"blocked"))
local.current=job.buyer
precondition(!ChatService.send(&local,thread,text:"blocked"))
local.current=5
precondition(ChatService.room(local,thread)==nil && !ChatService.send(&local,thread,text:"third party"))
print("Nearby filters, seller reply, chat privacy, negotiation, badge and address gating passed.")

var direct=Market()
let customer=direct.current
precondition(direct.register("25755550201","fixture",["Test","","Shop"]))
let merchant=direct.current
publishShop(&direct)
direct.save(Listing(name:"Electrician visit",summary:"Outlet repair",details:"Wiring diagnostics",price:12000))
direct.current=customer
direct.askAgain(merchant)
direct.desk.draft.address="Kinama · Private house 22"
direct.submit(direct.desk.draft)
precondition(direct.desk.selected?.quotes.isEmpty==true)
direct.current=4
precondition(!ChatService.nearby(direct).contains{$0.buyer==customer && $0.title=="Electrician visit"})
direct.current=merchant
let opportunity=ChatService.nearby(direct).first{$0.buyer==customer && $0.title=="Electrician visit"}!
precondition(opportunity.area=="Kinama")
let response=ChatService.respond(&direct,opportunity,price:12000,slot:ChatService.slots(direct.shop)[0],text:"Available today")!
direct.current=customer
precondition(ChatService.accept(&direct,response))
var booked=direct.trades[0]
precondition(booked.ask != nil && booked.placed==nil && booked.thread==response && direct.documents.allSatisfy{$0.seller != merchant})
booked.slot=OrderService.slots(direct,merchant).first
precondition(OrderService.submit(&direct,booked,approved:true)==nil)
precondition(!OrderService.act(&direct,booked.id,"accept"))
direct.current=merchant
for step in ["accept","advance","advance","advance"] {precondition(OrderService.act(&direct,booked.id,step))}
direct.current=customer
precondition(OrderService.act(&direct,booked.id,"confirm"))
precondition(direct.rate(direct.purchases[0].id,shop:5,service:5))
direct.current=merchant
precondition(direct.stars(merchant).count==1 && direct.stars(merchant,item:direct.shop.listings[0].id).count==1)
precondition(direct.shop.isNew(Days.today) && !direct.shop.isNew(Days.today+RankingConfig.newShopDays))
let roundTrip=try JSONDecoder().decode(Market.self,from:JSONEncoder().encode(direct))
precondition(roundTrip==direct)
print("Directed Ask privacy, completed purchase reviews, age boost and persisted chat round trip passed.")

var books=Market(today:end)
let incoming=InvoiceService.list(books,sales:false)
precondition(Set(incoming.map{Days.start($0.date)}).count==12)
precondition(incoming.contains{$0.kind == .receipt} && incoming.contains{$0.kind == .invoice} && incoming.contains{$0.kind == .credit})
precondition(incoming.contains{$0.state == .partial} && incoming.contains{$0.state == .paid} && incoming.contains{$0.state == .issued})
let sample=incoming.first{$0.lines.count==2}!
precondition(sample.tax==16200 && sample.money(sample.total)=="106 200 FBu")
let ledgerDraft=InvoiceService.list(books,sales:true).first{$0.state == .draft}!
let customerID=ledgerDraft.buyer
let netBefore=books.report(4,sales:true,today:end).total
books.current=customerID
precondition(InvoiceService.get(books,ledgerDraft.id)==nil)
precondition(!InvoiceService.issue(&books,ledgerDraft.id,method:.bank,today:end))
books.current=0
precondition(!InvoiceService.issue(&books,ledgerDraft.id,method:.bank,due:end-1,today:end))
books.shop.billing.tin="   "
precondition(InvoiceService.refreshed(books,ledgerDraft).kind == .receipt)
books.shop.billing.tin="DEMO"
books.shop.billing.vat=false
precondition(InvoiceService.refreshed(books,ledgerDraft).kind == .receipt)
books.shop.billing.vat=true
let priorSerial=books.documents.filter{$0.seller==0 && $0.kind == .invoice}.compactMap{$0.serial}.max() ?? 0
precondition(InvoiceService.issue(&books,ledgerDraft.id,method:.mobile,due:end+10,withholding:200,terms:"Sample",today:end))
let issuedBill=InvoiceService.get(books,ledgerDraft.id)!
precondition(issuedBill.serial==priorSerial+1 && issuedBill.total==106000 && issuedBill.kind == .invoice)
precondition(!InvoiceService.issue(&books,ledgerDraft.id,method:.bank,today:end))
books.shop.billing.tin="CHANGED"
precondition(InvoiceService.get(books,ledgerDraft.id)?.vendor.tin=="DEMO")
precondition(InvoiceService.pay(&books,ledgerDraft.id,amount:40000,method:.cash,today:end))
precondition(InvoiceService.get(books,ledgerDraft.id)?.state == .partial)
precondition(!InvoiceService.pay(&books,ledgerDraft.id,amount:66001,method:.bank,today:end))
precondition(InvoiceService.pay(&books,ledgerDraft.id,amount:66000,method:.bank,today:end))
precondition(InvoiceService.get(books,ledgerDraft.id)?.state == .paid)
precondition(books.report(4,sales:true,today:end).total==netBefore+106000)
let reversedID=InvoiceService.credit(&books,ledgerDraft.id,today:end+1)!
precondition(InvoiceService.get(books,reversedID)?.original==ledgerDraft.id)
precondition(InvoiceService.get(books,ledgerDraft.id)?.state == .cancelled)
precondition(InvoiceService.credit(&books,ledgerDraft.id,today:end+1)==nil)
precondition(books.report(4,sales:true,today:end).total==netBefore+106000 && books.report(4,sales:true,today:end+1).total==netBefore)
books.current=customerID
precondition(InvoiceService.verify(books,issuedBill.link)?.id==issuedBill.id)
precondition(InvoiceService.problem(&books,issuedBill.id) != nil)
books.current=1
precondition(InvoiceService.verify(books,issuedBill.link)==nil && InvoiceService.problem(&books,issuedBill.id)==nil)
let acceptedDraft=direct.documents.first{$0.seller==merchant}!
precondition(acceptedDraft.state == .paid && acceptedDraft.number != nil && acceptedDraft.total==12000)
precondition(InvoiceService.manual(&direct,order:direct.records[0].id)==nil)
print("Invoice access, numbering, confirmation, split payments, locking, credits, report dates and verification passed.")

let priced=Listing(name:"Fitting",unit:"hour",discount:500,price:10500,rate:TaxConfig.defaultVAT)
let normal=BillLine.agreed("Repair",2,20000,3600,priced)[0]
precondition(normal.discount==1000 && normal.total==23600 && normal.unit=="hour")
let negotiated=BillLine.agreed("Repair",2,17700,0,priced)[0]
precondition(negotiated.total==17700 && negotiated.chargedTax==2700 && negotiated.rate==TaxConfig.defaultVAT)
books.current=0
let sellerFilter=incoming.first{$0.balance>0 && $0.date==end}!.seller
let filteredBills=InvoiceService.list(books,sales:false,filter:BillFilter(status:6,seller:sellerFilter,from:end-30,through:end))
precondition(!filteredBills.isEmpty && filteredBills.allSatisfy{$0.seller==sellerFilter})
precondition(filteredBills.allSatisfy{$0.balance>0 && $0.date>=end-30 && $0.date<=end})

var orders=Market()
orders.installOrderSamples()
let allStages=Set(orders.trades.flatMap{$0.events.map{$0.stage}})
precondition(allStages==Set(OrderStage.allCases))
precondition(Set(orders.trades.map{$0.payment.method})==Set(Tender.allCases))
precondition(orders.trades.contains{$0.rider==0 && $0.riderAccepted})
precondition(orders.trades.allSatisfy{$0.payment.method == .cash || $0.bill != nil})
precondition(NotificationService.inbox(orders).allSatisfy{$0.user==orders.current})
precondition(NotificationService.inbox(orders).contains{$0.sms})
let serviceOrder=orders.trades.first{$0.stage == .done && $0.buyer==0}!
let deliveredAt=serviceOrder.delivered!
var expired=orders
OrderService.reconcile(&expired,now:deliveredAt+OrderConfig.release)
precondition(expired.trades.first{$0.id==serviceOrder.id}!.payment.state == .released)
precondition(expired.trades.contains{$0.stage == .disputed && $0.payment.state == .disputed})
precondition(expired.trades.contains{$0.stage == .requested && $0.payment.state == .held})
let unpaid=orders.trades.first{$0.waiting && $0.payment.state == .held}!
let late=expired.trades.first{$0.id==unpaid.id}!
precondition(late.stage == .refunded && late.credit != nil)
let complaint=orders.trades.first{$0.stage == .requested && $0.buyer==0}!
orders.current=complaint.seller
precondition(!OrderService.act(&orders,complaint.id,"refuse"))
precondition(OrderService.act(&orders,complaint.id,"refuse",reason:"Missing photo"))
orders.current=0
precondition(OrderService.act(&orders,complaint.id,"dispute"))
precondition(!OrderService.act(&orders,complaint.id,"confirm"))
let cashJob=orders.trades.first{$0.seller==0 && $0.stage == .ready}!
precondition(!OrderService.act(&orders,cashJob.id,"advance"))
precondition(OrderService.act(&orders,cashJob.id,"cash"))
precondition(!OrderService.act(&orders,cashJob.id,"cash"))
precondition(OrderService.act(&orders,cashJob.id,"advance"))
precondition(orders.trades.first{$0.id==cashJob.id}!.payment.state == .received)
let product=orders.members[11].profile.listings.first!
let count=product.remaining
precondition(OrderService.change(&orders,11,product.id,2))
var basketOrder=OrderService.checkout(orders,seller:11)!
basketOrder.payment.method = .card
precondition(OrderService.submit(&orders,basketOrder,approved:false) != nil)
precondition(OrderService.cart(orders).count==1 && orders.members[11].profile.listings[0].remaining==count)
precondition(OrderService.submit(&orders,basketOrder,approved:true)==nil)
precondition(OrderService.submit(&orders,basketOrder,approved:true) != nil)
precondition(orders.members[11].profile.listings[0].remaining==count-2 && OrderService.cart(orders).isEmpty)
precondition(OrderService.act(&orders,basketOrder.id,"cancel"))
precondition(orders.members[11].profile.listings[0].remaining==count)
precondition(!OrderService.act(&orders,basketOrder.id,"cancel"))
precondition(!PaymentService.options(.rider).contains(.cash) && !PaymentService.options(.visit).contains(.cash))
print("Order stages, seller and rider actions, refunds, escrow deadlines, disputes, cash, stock, cart and notifications passed.")
let afterRelease=orders.trades.first{$0.buyer==0 && $0.stage == .completed && !$0.service}!
let afterID=afterRelease.id,returnAt=afterRelease.delivered!+OrderConfig.returns
precondition(!OrderService.act(&orders,afterID,"return",reason:"Late",now:returnAt+1))
precondition(OrderService.act(&orders,afterID,"return",reason:"Damaged",photos:[Attachment(file:"evidence.jpg",hint:"")]))
precondition(orders.trades.first{$0.id==afterID}!.payment.state == .held)
orders.current=afterRelease.seller
precondition(OrderService.act(&orders,afterID,"refuse",reason:"Please review"))
orders.current=afterRelease.buyer
precondition(OrderService.act(&orders,afterID,"dispute"))
let heldClaim=orders.trades.first{$0.id==afterID}!
precondition(heldClaim.payment.state == .disputed && heldClaim.photos.count==1)

// A held order is billed immediately but counts once, at completion.
var delivery=Market()
let start=OrderService.now
let deliveryDay=OrderService.day(start)
let prior=delivery.report(4,today:deliveryDay).total
let rice=delivery.members[11].profile.listings[0]
let cementItem=delivery.members[10].profile.listings[0]
precondition(OrderService.change(&delivery,11,rice.id,2))
precondition(OrderService.change(&delivery,10,cementItem.id,1))
let sale=OrderService.checkout(delivery,seller:11)!
precondition(OrderService.submit(&delivery,sale,approved:true,now:start)==nil)
precondition(delivery.report(4,today:deliveryDay).total==prior && OrderService.cart(delivery).map{$0.seller}==[10])
delivery.current=11
for action in ["accept","advance","advance","advance"] {precondition(OrderService.act(&delivery,sale.id,action,now:start))}
delivery.current=0
precondition(!OrderService.act(&delivery,sale.id,"cancel",now:start))
precondition(OrderService.act(&delivery,sale.id,"confirm",now:start))
precondition(delivery.report(4,today:deliveryDay).total==prior+sale.total)
precondition(OrderService.act(&delivery,sale.id,"return",reason:"Damaged",now:start))
delivery.current=11
precondition(OrderService.act(&delivery,sale.id,"approve",now:start))
precondition(!OrderService.act(&delivery,sale.id,"approve",now:start))
precondition(delivery.shop.listings[0].remaining==rice.remaining)
delivery.current=0
precondition(delivery.report(4,today:deliveryDay).total==prior)
precondition(!delivery.rate(sale.id,shop:5,service:5))
let listingID=delivery.members[2].profile.listings[0].id
var visit=OrderService.checkout(delivery,seller:2,service:listingID)!
visit.address="Kinama";visit.slot=OrderService.slots(delivery,2,now:start).first
var duplicate=visit;duplicate.id=UUID().uuidString
precondition(OrderService.submit(&delivery,visit,approved:true,now:start)==nil)
precondition(OrderService.submit(&delivery,duplicate,approved:true,now:start) != nil)
OrderService.reconcile(&delivery,now:start+OrderConfig.acceptance-1)
precondition(delivery.trades[0].waiting)
OrderService.reconcile(&delivery,now:start+OrderConfig.acceptance)
precondition(delivery.trades[0].payment.state == .refunded)
precondition(OrderService.slots(delivery,2,now:start).contains(visit.slot!))
print("Checked grouped checkout, payment-to-completion reports, refund credit, slot conflicts and exact timeout.")

// Whole calendar periods and end-exclusive reservations
let monthlyRate=ServiceRate(unit:.month,price:10000,tax:TaxConfig.defaultVAT,automatic:true)
let jan31=Days.day(2028,1,31)*24+10
let leapDay=Days.day(2028,2,29)*24+10
precondition(monthlyRate.end(jan31,1)==leapDay)
precondition(monthlyRate.line("Rental",start:jan31,count:1)?.total==342200)
precondition(monthlyRate.end(jan31,2)==Days.day(2028,3,31)*24+10)
let annual=ServiceRate(unit:.year,price:1900000,tax:TaxConfig.defaultVAT)
precondition(annual.end(leapDay,1)==Days.day(2029,2,28)*24+10)
let custom=ServiceRate(unit:.day,days:17,price:10000,tax:1800,automatic:true,minimum:2)
precondition(custom.line("Rental",start:jan31,count:1)==nil)
precondition(custom.line("Rental",start:jan31,count:2)?.total==401200)
let block=jan31..<(jan31+24)
let weekShop=Provider(name:"Test",area:"Kinama",days:Array(0...6))
precondition(!BookingCalendar.free((jan31-2)..<(jan31+26),provider:weekShop,busy:[block]))
precondition(BookingCalendar.free((jan31+24)..<(jan31+28),provider:weekShop,busy:[block]))
precondition(!BookingCalendar.free(jan31..<(jan31+168),provider:Provider(name:"Weekdays",area:"Kinama"),busy:[]))

var rentalMarket=Market()
rentalMarket.installOrderSamples()
let rentals=rentalMarket.search("equipment rental")
let (toolShop,tools)=rentals.first!
let car = rentalMarket.search("Car rental", area: "Rohero").first { $0.1.name == "Car rental" }!
precondition(car.1.priceLabel()=="From 59 000 FBu / day")
precondition(rentalMarket.search("equipment",filter:RateFilter(type:2,low:"88000",high:"89000")).count==1)
precondition(rentalMarket.search("equipment",filter:RateFilter(type:3,low:"88000",high:"89000")).isEmpty)
precondition(rentalMarket.search("cleaner", area: "Ngagara", filter: RateFilter(type: 5)).count == 1)
var testListing=tools
testListing.rates?[0].enabled=false
precondition(testListing.cheapest()?.days==3)
var edited=RateDraft(testListing.activeRates[0])
edited.days="1"
precondition(edited.problem(testListing) != nil)
edited.days="0"
precondition(edited.value==nil)
edited.days="27";edited.minimum="3";edited.percent="12.50"
precondition(edited.value?.tax==1250 && edited.value?.minimum==3)
var timedFlow=OrderFlow()
timedFlow.product(&rentalMarket,toolShop,tools)
timedFlow.update(&rentalMarket,"o.option",1)
let threeDays=timedFlow.checkout!
let rentalStart=threeDays.slot!
precondition(threeDays.endSlot==rentalStart+72 && threeDays.tax==13500 && threeDays.total==88500)
let frozen=try JSONDecoder().decode(Trade.self,from:JSONEncoder().encode(threeDays))
precondition(frozen==threeDays)
let initialSpend=rentalMarket.report(4).total
timedFlow.fields["destination"]="Bujumbura"
for a in ["o.pay","o.approvePayment","o.result"] {timedFlow.update(&rentalMarket,a)}
precondition(timedFlow.page=="success")
let rented=rentalMarket.trades[0]
let line=InvoiceService.get(rentalMarket,rented.bill!)!.lines[0]
precondition(line.quantity==3 && line.unit=="day" && line.price==25000 && line.total==88500)
precondition(!BookingCalendar.slots(rentalMarket,threeDays).contains(rentalStart+24))
precondition(BookingCalendar.slots(rentalMarket,threeDays).contains(rentalStart+72))
var conflict=threeDays
conflict.id=UUID().uuidString;conflict.slot=rentalStart+24;conflict.address="Kinama"
precondition(OrderService.submit(&rentalMarket,conflict,approved:true) != nil)
var cancellation=rentalMarket
precondition(OrderService.act(&cancellation,rented.id,"cancel"))
precondition(BookingCalendar.slots(cancellation,threeDays).contains(rentalStart))
rentalMarket.current=toolShop
for action in ["accept","advance","advance","advance"]{precondition(OrderService.act(&rentalMarket,rented.id,action))}
rentalMarket.current=0
precondition(OrderService.act(&rentalMarket,rented.id,"confirm"))
precondition(rentalMarket.report(4).total==initialSpend+88500)
precondition(rentalMarket.insight(4,sales:false).contains("3 days"))
precondition(RateUnit.requested("Electrician this week")==nil)
precondition(RateUnit.requested("Car rental for 3 days this week") == .day)
precondition(RateUnit.requested("Nettoyage pour une année") == .year)
do {
    for text in [
        "2 bags of rice in Kinama today under 15 000 FBu",
        "Deux sacs de riz à Kinama aujourd’hui, maximum 15 000 BIF",
        "Nahitaji mifuko miwili ya mchele Kinama leo, bajeti 15000",
        "Nkeneye imifuko ibiri y’umuceri i Kinama uyu musi, 15000 FBu",
    ] {
        var d = AskDraft(text: text)
        AIService.suggest(&d)
        precondition(d.itemKey == "rice" && d.category == "Groceries" && d.unit == "bag")
        precondition(d.count == 2 && d.address == "Kinama" && d.urgency == 1 && d.high == "15000")
        precondition(d.question.isEmpty)
    }
    var d = AskDraft(text: "2 bags of cement, 50 kg each, Kinama, budget 50,000–90,000 BIF")
    AIService.suggest(&d)
    precondition(d.low == "50000" && d.high == "90000" && d.count == 2 && d.unit == "bag")
    d.edit("Maximum budget")
    d.high = "75000"
    d.text = "Lumitel data 5 GB for 2000 FBu in Kinama"
    AIService.suggest(&d)
    precondition(d.count == 1 && d.high == "75000" && d.low.isEmpty && d.itemKey == "data")
    var photo = AskDraft(address: "Kinama", photos: [Attachment(file: "one", hint: "Other")])
    photo.edit("Location")
    AIService.suggest(&photo)
    precondition(!photo.question.isEmpty && photo.problem != nil)
    photo.photos = [Attachment(file: "two", hint: "Electrical", itemKey: "socket")]
    var shop = Market()
    shop.submit(photo)
    precondition(shop.desk.selected?.itemKey == "socket" && shop.desk.selected?.part == "Socket")
    let rice = AIService.photo(file: "rice", name: "rice.jpg", red: 100, green: 100, blue: 100)
    var groceries = AskDraft(address: "Kinama", photos: [rice])
    AIService.suggest(&groceries)
    precondition(shop.matches(groceries, today: end).map { $0.quote.total } == [4600])
    groceries.photos.append(AIService.photo(file: "beans", name: "beans.jpg", red: 0, green: 0, blue: 0))
    AIService.suggest(&groceries)
    precondition(groceries.problem != nil)
    shop.submit(AskDraft(text: "Rice -3.3810, 29.3612", address: "-3.3810, 29.3612"))
    precondition(shop.desk.selected?.part == "Rice" && shop.desk.selected?.area == "-3.38, 29.36")
    var hire = AskDraft(text: "Car rental for 3 days, up to 180 000 FBu")
    AIService.suggest(&hire)
    precondition(hire.count == 3 && hire.unit == "day" && hire.high == "180000")
    precondition(hire.needsArea == true)
    let before = shop.desk.orders.count
    shop.submit(hire)
    precondition(shop.desk.orders.count == before)
    hire.edit("Location")
    hire.address = "Rohero"
    shop.submit(hire)
    precondition(shop.desk.selected?.area == "Rohero" && shop.desk.selected?.budgetHigh == 180000)
    var vague = AskDraft(text: "Help")
    AIService.suggest(&vague)
    precondition(vague.question == "What item or service do you need?")
    vague.answer = "Rice"
    AIService.suggest(&vague)
    precondition(vague.question == "Which neighbourhood?" && vague.high.isEmpty)
    vague.edit("Location")
    vague.address = "Bwiza"
    AIService.suggest(&vague)
    precondition(vague.question.isEmpty && vague.urgency == 3 && vague.count == 1)
    struct Stub: AIProvider {
        func understand(_ input: AskInput) -> AskInterpretation {
            precondition(!input.text.contains("29.3612"))
            return AskInterpretation(itemKey: "rice", category: "Groceries", location: "Kinama")
        }
    }
    var first = AskDraft(text: "Rice -3.3810, 29.3612")
    let pending = AskRevision(owner: 0, draft: first)
    AIService.suggest(&first, provider: Stub())
    precondition(first.itemKey == "rice" && first.address == "Kinama")
    precondition(!pending.matches(owner: 1, draft: first))
    first.text = "mechanic"
    precondition(!pending.matches(owner: 0, draft: first))
    precondition(AIService.redacted("Rice -3.3810, 29.3612") == "Rice")
    print("Ask understanding, privacy, late responses, budget, languages and photos passed.")
}
var rentalAsk = AskDraft(text: "Car rental for 3 days in Rohero")
AIService.suggest(&rentalAsk)
let offer=rentalMarket.matches(rentalAsk).first!.quote
precondition(offer.duration?.unit == .day && offer.periods==3 && offer.total==177000)
do {
    var calendar = rentalMarket
    let seller = calendar.matches(rentalAsk, today: end)[0].seller
    let weekly = RateFilter(type: 3)
    let results = calendar.rankedSearch("Car rental", area: "Rohero", today: end, filter: weekly)
    precondition(results.first?.quote.duration?.unit == .week)
    calendar.members[seller].profile.days = [Days.weekday(end)]
    precondition(calendar.matches(rentalAsk, today: end).isEmpty)
    precondition(calendar.rankedSearch("Car rental", area: "Rohero", today: end, filter: weekly).isEmpty)
}
rentalMarket.submit(rentalAsk)
precondition(InvoiceService.accepted(&rentalMarket,order:0,quote:0))
precondition(rentalMarket.trades[0].units==3 && rentalMarket.trades[0].total==offer.total)
print("Duration pricing passed for minimums, filters, calendar boundaries, collisions, VAT, invoice, reports and Ask.")

// Wallet integration exercises the real order transitions, including refunds after release.
do {
    typealias W=WalletService
    var shop=Market()
    shop.installOrderSamples()
    let branch=W.shops(shop)[1].id,main=W.primary
    let initial=W.balance(shop),primary=W.balance(shop,shop:main),second=W.balance(shop,shop:branch)
    precondition(initial.net==primary.net+second.net && initial.available==primary.available+second.available)
    precondition(initial.held>0 && primary.owed>=W.warningAt && primary.owed<=OrderConfig.cashDebtLimit)
    precondition(second.owed==0 && second.available>0 && primary.net>OrderConfig.minimumWithdrawal)
    let log=W.history(shop)
    for kind:W.Kind in [.cash,.release,.commission,.settlement,.netting,.payout,.reversal] {
        precondition(log.contains{$0.kind==kind})
    }
    precondition(log.reduce(0){$0+$1.change}==initial.net)
    precondition(NotificationService.inbox(shop).contains{$0.message.contains("Cash commission")})
    let last=W.statement(shop,shop:nil,month:Days.start(Days.today,-1))
    let thisMonth=W.statement(shop,shop:nil,month:Days.today)
    precondition(last.owed==thisMonth.opening && thisMonth.owed==initial.owed)
    precondition(last.settled>0 && !last.charges.isEmpty)
    let restoredData=try JSONEncoder().encode(shop)
    var copy=try JSONDecoder().decode(Market.self,from:restoredData)
    copy.installOrderSamples()
    precondition(W.history(copy)==log)
    let phone=BillingParty(shop.me).phone
    precondition(W.transfer(&copy,shop:nil,action:.withdraw,network:.card,phone:phone,expected:initial.net) != nil)
    precondition(W.transfer(&copy,shop:nil,action:.withdraw,network:.eco,phone:phone,expected:initial.net)==nil)
    precondition(W.balance(copy).net==0)
    precondition(W.transfer(&copy,shop:nil,action:.withdraw,network:.eco,phone:phone,expected:initial.net) != nil)
    precondition(W.transfer(&copy,shop:main,action:.settle,network:.lumi,phone:phone,expected:primary.owed)==nil)
    precondition(W.balance(copy).owed==0 && W.balance(copy,shop:branch).owed==0)
    precondition(W.history(copy).prefix(log.count).elementsEqual(log))
    let cash=shop.trades.first{$0.seller==0 && $0.stage == .ready}!
    let before=W.balance(shop)
    precondition(OrderService.act(&shop,cash.id,"cash"))
    let received=shop.trades.first{$0.id==cash.id}!
    precondition(W.balance(shop).owed==before.owed+W.amount(received))
    precondition(!OrderService.act(&shop,cash.id,"cash"))
    precondition(shop.documents.first{$0.id==received.bill}?.total==cash.total)
    let buyer=cash.buyer
    shop.current=buyer
    precondition(W.split(shop,received).isEmpty && !W.history(shop).contains{$0.order==cash.id})
    precondition(OrderService.act(&shop,cash.id,"dispute",reason:"Check delivery"))
    shop.current=0
    precondition(W.balance(shop)==before && W.split(shop,shop.trades.first{$0.id==cash.id}!).last?.1==0)
    var digital=shop.trades.first{$0.seller==0 && $0.waiting && $0.payment.method != .cash}!
    var incoming=digital
    incoming.payment.method = .cash
    incoming.bill=nil;incoming.payment.state = .pending
    incoming.id=UUID().uuidString
    shop.trades.append(incoming)
    var large=received
    large.id=UUID().uuidString
    large.products=BillLine.agreed("Example",1,OrderConfig.cashDebtLimit*5,0,nil)
    W.record(&shop,large,OrderService.now)
    precondition(W.balance(shop,shop:main).owed>OrderConfig.cashDebtLimit)
    precondition(!OrderService.act(&shop,incoming.id,"accept"))
    precondition(OrderService.act(&shop,digital.id,"accept"))
    for _ in 0..<3 {precondition(OrderService.act(&shop,digital.id,"advance"))}
    let debt=W.balance(shop,shop:main).owed
    let available=W.balance(shop,shop:main).available
    shop.current=digital.buyer
    precondition(OrderService.act(&shop,digital.id,"confirm"))
    shop.current=0
    digital=shop.trades.first{$0.id==digital.id}!
    let offset=min(digital.total-W.amount(digital),debt)
    let netted=W.balance(shop,shop:main)
    precondition(netted.owed==debt-offset && netted.available==available+digital.total-W.amount(digital)-offset)
    precondition(W.split(shop,digital).last?.1==digital.total-W.amount(digital)-offset)
    let count=W.history(shop).count
    W.record(&shop,digital,OrderService.now)
    precondition(W.history(shop).count==count)
    shop.current=digital.buyer
    precondition(OrderService.act(&shop,digital.id,"return",reason:"Incorrect order"))
    shop.current=0
    precondition(OrderService.act(&shop,digital.id,"approve"))
    precondition(W.balance(shop,shop:main).available==available && W.balance(shop,shop:main).owed==debt)
    precondition(W.history(shop).filter{$0.order==digital.id && $0.kind == .reversal}.count==1)
    precondition(W.transfer(&shop,shop:main,action:.settle,network:.eco,phone:phone,expected:debt)==nil)
    precondition(OrderService.act(&shop,incoming.id,"accept"))
    W.reverse(&shop,large,OrderService.now)
    precondition(W.balance(shop,shop:main).available==available+W.amount(large))
    var rounded=large
    rounded.payment.commissionRate=500
    rounded.products=BillLine.agreed("Example",1,10,0,nil)
    precondition(W.amount(rounded)==1)
    for period in Days.filters.indices {
        let sales=W.sales(shop,range:Days.period(period,until:Days.today))
        precondition(sales.gross==sales.cash+sales.digital && sales.net==sales.gross-sales.commission)
    }
    let released=expired.trades.first{$0.id==serviceOrder.id}!
    var auto=expired
    auto.current=released.seller
    precondition(W.history(auto).contains{$0.order==released.id && $0.kind == .commission && $0.charge==W.amount(released)})
    print("Wallet passed settlement, payout, posting, rounding, netting, links, reversals, aging, privacy and cash limit tests.")
}

// Two shops under one owner must not share a cart charge or debt collection.
do {
    typealias W=WalletService
    var m=Market()
    m.installOrderSamples()
    let primary=m.shop.listings.first{!$0.service && $0.enabled}!
    let branch=W.shops(m)[1].id
    var other=primary
    other.name="Branch fitting";other.id=UUID().uuidString
    other.walletShop="unknown"
    precondition(!m.canSave(other))
    other.walletShop=branch
    m.save(other)
    let debt=W.balance(m,shop:W.primary).owed,opening=W.balance(m,shop:branch)
    m.current=1
    precondition(OrderService.change(&m,0,primary.id,1))
    precondition(OrderService.change(&m,0,other.id,2))
    var flow=OrderFlow("cart")
    let blocks=flow.blocks(m)
    precondition(blocks.contains{$0.action=="o.checkout"})
    let button=blocks.first{$0.action=="o.branchCheckout"}!
    flow.update(&m,button.action,button.index)
    var order=flow.checkout!
    precondition(order.walletShop==branch && order.listingIDs==[other.id])
    order.payment.commissionRate=0
    precondition(OrderService.submit(&m,order,approved:true)==nil)
    precondition(OrderService.cart(m).map{$0.listing}==[primary.id])
    m.current=0
    precondition(W.balance(m,shop:branch).held==opening.held+order.total)
    for step in ["accept","advance","advance","advance"]{precondition(OrderService.act(&m,order.id,step))}
    m.current=1
    precondition(OrderService.act(&m,order.id,"confirm"))
    m.current=0
    order=m.trades.first{$0.id==order.id}!
    precondition(W.amount(order)>0 && W.balance(m,shop:branch).available==opening.available+order.total-W.amount(order))
    precondition(W.balance(m,shop:W.primary).owed==debt)
    print("Multi-shop checkout, payout attribution and debt isolation passed.")
}

do {
    var m=Market()
    m.installOrderSamples()
    let key=WalletService.primary
    precondition(!AccountService.blockers(m).isEmpty && m.me.account.verified)
    precondition(ShopService.open(m,0) && !ShopService.open(m,0,"studio"))
    precondition(AccountService.deactivate(&m,word:"DELETE",proof:m.me.verifier,otp:"",reason:"") != nil)
    var d=ShopService.get(m,0)
    d.billing.tin="DEMO-CHANGE";d.billing.vat.toggle()
    precondition(ShopService.save(&m,key:key,details:d,number:"25700012345") != nil)
    precondition(ShopService.save(&m,key:key,details:d,number:"25700012345",otp:Market.otp)==nil)
    let saved=ShopService.get(m,0)
    precondition(saved.audit.count==3 && saved.lastFour=="2345" && !ShopService.summary(m,0,key).joined().contains(d.billing.tin))
    precondition(m.register("25700012222",UUID().uuidString,["Clean","","Test"]))
    let id=m.current,proof=m.me.verifier,next=UUID().uuidString
    precondition(AccountService.change(&m,current:next,new:next,confirm:next,valid:true) != nil)
    precondition(AccountService.change(&m,current:proof,new:next,confirm:next,valid:true)==nil)
    precondition(AccountService.setPhone(&m,"25700013333",otp:Market.otp)==nil)
    precondition(!m.login("25700012222",next) && m.login("25700013333",next))
    publishShop(&m)
    for day in [1,10] {
        precondition(AccountService.deactivate(&m,word:"DELETE",proof:next,otp:"",reason:"",today:day)==nil)
        precondition(!ShopService.open(m,id))
        if day==1 {precondition(AccountService.restore(&m,today:2) && ShopService.open(m,id))}
    }
    AccountService.purge(&m,today:10+ProfileConfig.graceDays)
    precondition(m.me.erased==true && m.me.verifier.isEmpty && !m.login("25700013333",next))
    print("Profile, audit, payout protection, blockers, credentials, grace and expiry passed.")
}

do {
    var market=Market()
    market.installOrderSamples()
    let owner=market.current
    let primary=WalletService.primary
    let allowed=ShopService.get(market,owner)
    var changed=allowed
    for key in ProfileConfig.required {
        changed=allowed
        switch key {
        case "Name":changed["name"]=""
        case "Category":changed["category"]=""
        case "Location":changed["area"]=""
        case "Logo":changed.logo=nil
        case "Phone":changed.billing.phone=""
        case "Working day":changed.days=[]
        default:changed.holder=""
        }
        precondition(changed.missing.contains(key))
        precondition(ShopService.save(&market,key:primary,details:changed) != nil)
    }
    changed=allowed;changed.status=1
    precondition(ShopService.save(&market,key:primary,details:changed)==nil)
    market.current=1
    precondition(!market.visible.contains{$0.0==owner && $0.1.walletShop==nil})
    precondition(!market.search("Tap repair").contains{$0.1.name.contains("PVC")})
    precondition(market.register("25700015555",UUID().uuidString,["A","","B"]))
    let id=market.current
    let file=UUID().uuidString+".jpg"
    MediaService.set(&market,"picture",Attachment(file:file,hint:""))
    let enquiry=ShopService.chat(&market,2,primary)!
    precondition(ShopService.chat(&market,2,primary)==enquiry && !ChatService.accept(&market,enquiry))
    let branch=WalletService.shops(market)[0].id
    precondition(branch==primary)
    let branchKey=market.members[owner].branches!.first!.id
    let thread=ShopService.chat(&market,owner,branchKey)!
    market.current=owner
    precondition(ChatService.send(&market,thread,offer:5000))
    market.current=id
    precondition(ChatService.accept(&market,thread) && market.trades.first{$0.thread==thread}?.shopKey==branchKey)
    market.trades.removeAll{$0.thread==thread}
    AccountService.language(&market,3)
    precondition(market.desk.draft.language==3 && market.desk.tabs.first=="Baza")
    let next=UUID().uuidString
    precondition(AccountService.reset(&market,phone:market.me.account.phone,otp:Market.otp,new:next,confirm:next,valid:true)==nil)
    var bill=market.documents.first{$0.issued != nil}!
    bill.buyer=id;bill.customer=BillingParty(market.me)
    market.documents.insert(bill,at:0)
    precondition(AccountService.deactivate(&market,word:"DELETE",proof:next,otp:"",reason:"")==nil)
    precondition(!AccountService.restore(&market,today:Days.today+ProfileConfig.graceDays))
    let removed=AccountService.purge(&market,today:Days.today+ProfileConfig.graceDays)
    precondition(removed.contains(file) && market.documents.first?.customer.name=="Deleted account")
    precondition(market.documents.first?.number==bill.number && market.me.desk.orders.isEmpty)
    print("Required fields, closed shops, shop chat, OTP reset, media cleanup and financial anonymization passed.")
}

// Feature 3: one stock deduction point, shared reservations, restock and freshness notices.
do {
    let start = OrderService.now
    let interval = OrderConfig.staleStock
    var m = Market()
    m.installOrderSamples()
    let buyer = m.current
    OrderService.reconcile(&m, now: start)
    // The seeded demo shop has one listing due for a check. Fictional shops get a date but no reminders.
    let demoChecks = m.orderNotices.filter { $0.kind == .stockCheck && $0.user == buyer }
    precondition(demoChecks.count == 1 && m.notifiedListing(demoChecks[0].id)?.name == "PVC elbow 25 mm")
    precondition(m.members[11].profile.listings.filter { !$0.service }.allSatisfy { $0.stockChecked != nil })
    precondition(!m.orderNotices.contains { $0.user == 11 && $0.kind != nil })

    precondition(m.register("25700017777", "stock-proof", ["Stock", "", "Seller"]))
    let seller = m.current
    publishShop(&m)
    m.save(
        Listing(
            name: "Flour bag", summary: "Flour", details: "One 5 kg bag of maize flour", stock: 6, price: 9000,
            service: false))
    m.save(Listing(name: "Clay pot", summary: "Pot", details: "Cooking pot", stock: 4, price: 5000, service: false))
    m.save(Listing(name: "Delivery help", summary: "Help", details: "Carry goods", price: 3000))
    func id(_ name: String) -> String { m.members[seller].profile.listings.first { $0.name == name }!.id }
    let flour = id("Flour bag")
    let pot = id("Clay pot")
    let help = id("Delivery help")
    func item(_ key: String) -> Listing { m.members[seller].profile.listings.first { $0.id == key }! }
    func checks() -> [OrderNotice] { m.orderNotices.filter { $0.user == seller && $0.kind == .stockCheck } }
    func restocks() -> [OrderNotice] { m.orderNotices.filter { $0.user == seller && $0.kind == .restock } }
    precondition(item(flour).stockChecked != nil && item(help).stockChecked == nil)

    // Two quantities on two lines: a declined payment changes nothing, a paid one deducts once.
    m.current = buyer
    precondition(OrderService.change(&m, seller, flour, 2) && OrderService.change(&m, seller, pot, 1))
    let cart = OrderService.checkout(m, seller: seller)!
    precondition(OrderService.submit(&m, cart, approved: false) != nil && item(flour).remaining == 6)
    precondition(OrderService.submit(&m, cart, approved: true, now: start) == nil)
    precondition(item(flour).remaining == 4 && item(pot).remaining == 3 && m.reserved(flour, seller: seller) == 0)
    precondition(item(flour).stockChecked == start)
    precondition(OrderService.submit(&m, cart, approved: true, now: start) != nil && item(flour).remaining == 4)
    m.current = seller
    for a in ["accept", "advance", "advance", "advance"] { precondition(OrderService.act(&m, cart.id, a, now: start)) }
    m.current = buyer
    precondition(
        OrderService.act(&m, cart.id, "confirm", now: start) && item(flour).remaining == 4 && item(pot).remaining == 3)
    precondition(OrderService.act(&m, cart.id, "return", reason: "Cracked", now: start))
    m.current = seller
    precondition(
        OrderService.act(&m, cart.id, "approve", now: start) && item(flour).remaining == 6 && item(pot).remaining == 4)

    // An accepted Ask offer for a listed good holds no stock until it is placed and paid.
    m.current = buyer
    var ask = AskDraft(text: "Flour bag in Kinama")
    AIService.suggest(&ask)
    ask.edit("Quantity")
    ask.quantity = "3"
    precondition(m.matches(ask).contains { $0.quote.seller == seller && $0.quote.listingID == flour })
    m.submit(ask)
    let askKey = m.desk.selected!.key!
    m.current = seller
    let card = ChatService.nearby(m).first { $0.id == askKey }!
    let thread = ChatService.respond(
        &m, card, price: 27000, slot: ChatService.slots(m.shop)[0], text: "Three bags ready")!
    m.current = buyer
    precondition(ChatService.accept(&m, thread))
    let negotiated = m.trades.first { $0.ask == askKey }!
    precondition(negotiated.listingIDs == [flour] && negotiated.products[0].quantity == 3 && !negotiated.service)
    precondition(negotiated.placed == nil && m.reserved(flour, seller: seller) == 0)
    precondition(MatchingService.available(m, seller: seller, item: item(flour), quantity: 6))
    precondition(OrderService.submit(&m, negotiated, approved: true, now: start) == nil && item(flour).remaining == 3)

    // A cash order reserves units until the seller confirms receipt, then deducts them once.
    precondition(OrderService.change(&m, seller, flour, 2))
    var cash = OrderService.checkout(m, seller: seller)!
    cash.payment.method = .cash
    precondition(OrderService.submit(&m, cash, approved: true, now: start) == nil)
    precondition(item(flour).remaining == 3 && m.reserved(flour, seller: seller) == 2)
    precondition(MatchingService.available(m, seller: seller, item: item(flour), quantity: 1))
    precondition(
        !MatchingService.available(m, seller: seller, item: item(flour), quantity: 2)
            && !OrderService.change(&m, seller, flour, 2))
    m.current = seller
    var short = m
    let slot = short.members[seller].profile.listings.firstIndex { $0.id == flour }!
    short.members[seller].profile.listings[slot].stock = 1
    precondition(
        OrderService.act(&short, cash.id, "accept", now: start)
            && !OrderService.act(&short, cash.id, "cash", now: start))
    precondition(
        short.trades.first { $0.id == cash.id }?.bill == nil && short.members[seller].profile.listings[slot].stock == 1)
    precondition(
        OrderService.act(&m, cash.id, "accept", now: start) && OrderService.act(&m, cash.id, "cash", now: start))
    precondition(item(flour).remaining == 1 && m.reserved(flour, seller: seller) == 0 && restocks().isEmpty)
    precondition(!OrderService.act(&m, cash.id, "cash", now: start) && item(flour).remaining == 1)

    // Cancelling a paid order before acceptance restores its units.
    m.current = buyer
    precondition(OrderService.change(&m, seller, pot, 2))
    let cancelled = OrderService.checkout(m, seller: seller)!
    precondition(OrderService.submit(&m, cancelled, approved: true, now: start) == nil && item(pot).remaining == 2)
    precondition(OrderService.act(&m, cancelled.id, "cancel", now: start) && item(pot).remaining == 4)

    // Selling the last unit hides the listing and sends one notice to its owner only.
    precondition(OrderService.change(&m, seller, flour, 1))
    let last = OrderService.checkout(m, seller: seller)!
    precondition(OrderService.submit(&m, last, approved: true, now: start) == nil && item(flour).remaining == 0)
    precondition(restocks().count == 1 && restocks()[0].listing == flour && restocks()[0].shop == WalletService.primary)
    precondition(
        m.notifiedListing(restocks()[0].id) == nil
            && !NotificationService.inbox(m).contains { $0.kind != nil && $0.user != buyer })
    precondition(!MatchingService.available(m, seller: seller, item: item(flour), quantity: 1))
    // A reservation alone hides a listing but is not a restock.
    precondition(OrderService.change(&m, seller, pot, 4))
    var hold = OrderService.checkout(m, seller: seller)!
    hold.payment.method = .cash
    precondition(OrderService.submit(&m, hold, approved: true, now: start) == nil && item(pot).remaining == 4)
    precondition(!MatchingService.available(m, seller: seller, item: item(pot), quantity: 1) && restocks().count == 1)
    precondition(
        OrderService.act(&m, hold.id, "cancel", now: start)
            && MatchingService.available(m, seller: seller, item: item(pot), quantity: 1))
    // Restocking makes it visible again. The next depletion sends a new notice.
    m.current = seller
    precondition(m.notifiedListing(restocks()[0].id)?.id == flour)
    var refill = item(flour)
    refill.stock = 2
    m.save(refill)
    m.current = buyer
    precondition(
        MatchingService.available(m, seller: seller, item: item(flour), quantity: 2)
            && OrderService.change(&m, seller, flour, 2))
    let again = OrderService.checkout(m, seller: seller)!
    precondition(
        OrderService.submit(&m, again, approved: true, now: start) == nil && item(flour).remaining == 0
            && restocks().count == 2)

    // Services never touch stock.
    var visit = OrderService.checkout(m, seller: seller, service: help)!
    visit.address = "Kinama"
    visit.slot = OrderService.slots(m, seller, now: start).first
    precondition(OrderService.submit(&m, visit, approved: true, now: start) == nil && item(help).stock == nil)

    // Freshness: no reminder before 7 days, one at day 7, nothing more until the next interval.
    m.current = seller
    m.save(Listing(name: "Eggs tray", summary: "Eggs", details: "Thirty eggs", stock: 10, price: 12000, service: false))
    m.save(
        Listing(name: "Milk crate", summary: "Milk", details: "Twelve bottles", stock: 0, price: 15000, service: false))
    let eggs = id("Eggs tray")
    let milk = id("Milk crate")
    func eggChecks() -> [OrderNotice] { checks().filter { $0.listing == eggs } }
    let fresh = item(eggs).stockChecked!
    OrderService.reconcile(&m, now: fresh + interval - 1)
    precondition(eggChecks().isEmpty)
    OrderService.reconcile(&m, now: fresh + interval)
    precondition(
        eggChecks().count == 1 && m.stockCheckDue(eggs)
            && !checks().contains { $0.listing == milk || $0.listing == help })
    OrderService.reconcile(&m, now: fresh + interval + 3600)
    precondition(eggChecks().count == 1)
    // A relaunch reloads the store without repeating the reminder.
    var reloaded = try JSONDecoder().decode(Market.self, from: JSONEncoder().encode(m))
    OrderService.reconcile(&reloaded, now: fresh + interval + 7200)
    precondition(
        reloaded.orderNotices.filter { $0.user == seller && $0.kind == .stockCheck && $0.listing == eggs }.count == 1)
    // Only the owner can open or confirm it.
    m.current = buyer
    precondition(
        !OrderService.confirmStock(&m, listing: eggs, now: fresh + interval + 60)
            && m.notifiedListing(eggChecks()[0].id) == nil)
    precondition(!NotificationService.inbox(m).contains { $0.user == seller })
    m.current = seller
    precondition(m.notifiedListing(eggChecks()[0].id)?.id == eggs)
    precondition(OrderService.confirmStock(&m, listing: eggs, now: fresh + interval + 60) && !m.stockCheckDue(eggs))
    OrderService.reconcile(&m, now: fresh + 2 * interval + 59)
    precondition(eggChecks().count == 1)
    OrderService.reconcile(&m, now: fresh + 2 * interval + 60)
    precondition(eggChecks().count == 2)
    // An unanswered reminder repeats once per interval.
    OrderService.reconcile(&m, now: fresh + 3 * interval + 59)
    precondition(eggChecks().count == 2)
    OrderService.reconcile(&m, now: fresh + 3 * interval + 60)
    precondition(eggChecks().count == 3 && !checks().contains { $0.listing == milk })
    // With in-app notifications off, notices are kept but not shown.
    m.me.notifications = false
    precondition(NotificationService.inbox(m).isEmpty)
    m.me.notifications = true
    precondition(NotificationService.inbox(m).contains { $0.kind == .stockCheck })
    print(
        "Stock passed one deduction, cart, Ask and cash reservations, refunds, services, restock and freshness notices."
    )
}
// Feature 4: past sellers when nothing nearby is in stock.
do {
    let t0 = Double(end * 86400)
    var m = Market(today: end)
    m.installOrderSamples(now: t0)
    // The demo store has one fictional seller whose mangoes sold out.
    var mango = AskDraft(text: "mangoes in Kinama")
    AIService.suggest(&mango)
    guard case .nothingFound(let seeded) = m.askOutcome(mango, today: end) else { preconditionFailure("seeded") }
    precondition(
        seeded.map(\.shop) == ["Odette Niyonzima"] && !m.orderNotices.contains { $0.user == 11 && $0.kind == .restock })
    m.trades = []
    m.records = []
    let key = WalletService.primary
    let history = 15
    for i in m.members.indices where i > 0 {
        m.members[i].profile.listings = []
        m.members[i].profile.area = "Kinama"
        m.members[i].shops?[key]?["pin"] = "0,0.01"
    }
    func goods(_ id: String, _ name: String, stock: Int, unit: String? = nil) -> Listing {
        Listing(id: id, name: name, stock: stock, unit: unit, price: 1000, service: false)
    }
    m.members[1].profile.listings = [goods("a", "Rice", stock: 2)]
    m.members[2].profile.listings = [goods("b", "Rice", stock: 0)]
    m.members[3].profile.listings = [goods("c", "Beans", stock: 5)]
    m.members[4].profile.listings = [goods("d", "Rice 5 kg", stock: 0)]
    m.members[5].profile.listings = [goods("e", "Rice", stock: 0, unit: "kg")]
    for i in 6...14 { m.members[i].profile.listings = [goods("x\(i)", "Rice", stock: 0)] }
    var draft = AskDraft(text: "rice", address: "0,0")
    AIService.suggest(&draft)
    var bags = AskDraft(text: "2 bags of rice", address: "0,0")
    AIService.suggest(&bags)
    precondition(bags.unit == "bag")
    func past(_ d: AskDraft) -> [Int]? {
        guard case .nothingFound(let list) = m.askOutcome(d, today: end) else { return nil }
        return list.map(\.seller)
    }
    // Live stock is an ordinary result, never a fallback.
    guard case .found(let live) = m.askOutcome(draft, today: end) else { preconditionFailure("live") }
    precondition(live.map(\.seller) == [1])

    // A real sale takes the last units and snapshots the item key on completion.
    precondition(OrderService.change(&m, 1, "a", 2))
    let order = OrderService.checkout(m, seller: 1)!
    precondition(OrderService.submit(&m, order, approved: true, now: t0) == nil)
    m.current = 1
    precondition(OrderService.act(&m, order.id, "accept", now: t0 + 10))
    var step = 20.0
    while m.trades.first(where: { $0.id == order.id })!.stage != .delivered && step < 100 {
        precondition(OrderService.act(&m, order.id, "advance", now: t0 + step))
        step += 10
    }
    m.current = 0
    precondition(OrderService.act(&m, order.id, "confirm", now: t0 + 100))
    let done = m.trades.first { $0.id == order.id }!
    precondition(done.stage == .completed && done.itemKeys == ["rice"])
    precondition(m.members[1].profile.listings[0].remaining == 0)
    precondition(past(draft) == [1])

    func sale(
        _ id: String, _ seller: Int, _ lines: [Listing], at time: Double, stage: OrderStage = .completed,
        snapshot: Bool = true
    ) {
        var o = Trade(
            buyer: history, seller: seller, service: false, products: lines.map { BillLine($0, quantity: 1) },
            listingIDs: lines.map(\.id))
        o.id = id
        o.stage = stage
        o.placed = time - 600
        o.completed = time
        if snapshot { o.itemKeys = OrderService.itemKeys(m, o) }
        m.trades.append(o)
    }
    // Most recent seller first, one row per seller and shop.
    sale("s2", 2, m.members[2].profile.listings, at: t0 + 1000)
    precondition(past(draft) == [2, 1])
    sale("s1", 1, m.members[1].profile.listings, at: t0 + 2000)
    precondition(past(draft) == [1, 2])
    // The second line of a basket counts. The unrelated first line doesn't.
    sale("s3", 3, [goods("c", "Beans", stock: 5), goods("old", "Rice", stock: 0)], at: t0 - 500)
    // The snapshot survives a later rename.
    sale("s4", 4, m.members[4].profile.listings, at: t0 - 600)
    m.members[4].profile.listings[0].name = "Maize flour"
    // A different unit is excluded only when the buyer names a unit.
    sale("s5", 5, m.members[5].profile.listings, at: t0 - 700)
    // Excluded sellers and reversals, all newer than the rest.
    m.me.blocked = [6]
    sale("s6", 6, m.members[6].profile.listings, at: t0 + 3000)
    m.members[7].shops?[key]?.status = 1
    sale("s7", 7, m.members[7].profile.listings, at: t0 + 3000)
    m.members[8].shops?[key]?["pin"] = "0,0.2"
    sale("s8", 8, m.members[8].profile.listings, at: t0 + 3000)
    sale("s9", 9, m.members[9].profile.listings, at: t0 + 3000, stage: .refunded)
    sale("s10", 10, m.members[10].profile.listings, at: t0 + 3000, stage: .disputed)
    sale("s11", 11, m.members[11].profile.listings, at: t0 + 3000, stage: .cancelled)
    m.members[12].erased = true
    sale("s12", 12, m.members[12].profile.listings, at: t0 + 3000)
    sale("own", 0, [goods("mine", "Rice", stock: 0)], at: t0 + 3000)
    // A mirrored record never revives a refunded order.
    m.records.append(
        Record(
            id: "s9", buyer: history, seller: 9, provider: "Test", area: "Kinama", item: "Rice", date: end,
            amount: 1000, tax: 0, issued: true, listingID: "x9"))
    // Older data: a record linked to a goods listing counts, an ambiguous unsnapshotted line doesn't.
    m.records.append(
        Record(
            id: "r13", buyer: history, seller: 13, provider: "Test", area: "Kinama", item: "Rice", date: end - 1,
            amount: 1000, tax: 0, issued: true, billingLines: [BillLine(goods("x13", "Rice", stock: 0))],
            listingID: "x13"))
    sale("s14", 14, [goods("x14", "Rice and beans", stock: 0)], at: t0 + 3000, snapshot: false)
    precondition(past(draft) == [1, 2, 3, 4, 5, 13])
    precondition(past(bags) == [1, 2, 3, 4])
    var flour = AskDraft(text: "flour", address: "0,0")
    AIService.suggest(&flour)
    precondition(past(flour) == [])
    var eggs = AskDraft(text: "eggs", address: "0,0")
    AIService.suggest(&eggs)
    precondition(past(eggs) == [])
    // Buyer search uses the same rules.
    guard case .nothingFound(let searched) = m.searchOutcome("rice", area: "0,0", today: end) else {
        preconditionFailure("search")
    }
    precondition(searched.map(\.seller) == [1, 2, 3, 4, 5, 13])

    // Incomplete input, filters and unavailable service times are not stock misses.
    var unplaced = AskDraft(text: "rice")
    AIService.suggest(&unplaced)
    var vague = AskDraft(text: "please", address: "0,0")
    AIService.suggest(&vague)
    for d in [unplaced, vague] {
        guard case .unresolved = m.askOutcome(d, today: end) else { preconditionFailure("unresolved") }
    }
    var budget = RateFilter()
    budget.high = "500"
    guard case .unresolved = m.searchOutcome("rice", area: "0,0", today: end, filter: budget) else {
        preconditionFailure("filter")
    }
    let closed = (0..<7).filter { $0 != Days.weekday(end) }
    m.members[13].profile.days = closed
    m.members[13].shops?[key]?.days = closed
    m.members[13].profile.listings.append(
        Listing(id: "fix", name: "Electrician · Socket repair", summary: "Repair", details: "Repair", price: 9000))
    var now = AskDraft(text: "electrician now", address: "0,0")
    AIService.suggest(&now)
    guard case .noOpenings = m.askOutcome(now, today: end) else { preconditionFailure("slots") }
    now.urgency = 3
    guard case .found = m.askOutcome(now, today: end) else { preconditionFailure("flexible") }
    m.members[13].profile.listings.removeLast()

    // Showing the list creates nothing. Asking opens one empty, private enquiry on consent.
    let sellers: [PastSeller]
    if case .nothingFound(let list) = m.askOutcome(draft, today: end) { sellers = list } else { sellers = [] }
    let requests = m.desk.orders.count
    let trades = m.trades.count
    precondition(requests == m.desk.orders.count && Set(sellers.map(\.id)).count == sellers.count)
    precondition(Mirror(reflecting: sellers[0]).children.map(\.label) == ["seller", "branch", "shop", "km"])
    let thread = ChatService.askPastSeller(&m, id: sellers[0].id, draft: draft, today: end)!
    precondition(ChatService.askPastSeller(&m, id: sellers[0].id, draft: draft, today: end) == thread)
    let room = ChatService.room(m, thread)!
    precondition(room.messages.isEmpty && room.quote.total == 0 && room.quote.listingID == nil && room.pending)
    precondition(m.desk.orders.count == requests + 1 && m.desk.orders.last?.orderOnly == true)
    let prompt = ChatService.pastSellerPrompt(draft)
    precondition(prompt.contains("rice") && !prompt.contains("0,0") && !prompt.contains("BIF"))
    // The historical row cannot be bought as stock.
    m.desk.draft = draft
    precondition(ChatService.enquire(&m, id: sellers[0].id) == nil && !ChatService.accept(&m, thread))
    precondition(!OrderService.change(&m, 1, "a", 1) && m.trades.count == trades)
    m.current = 1
    precondition(!ChatService.room(m, thread)!.subtitle.contains("0,0") && ChatService.room(m, thread)!.buying == false)
    m.current = 0
    // Restocking removes the fallback and its stale rows.
    m.members[2].profile.listings[0].stock = 4
    guard case .found(let back) = m.askOutcome(draft, today: end) else { preconditionFailure("restock") }
    precondition(
        back.map(\.seller) == [2] && ChatService.askPastSeller(&m, id: sellers[1].id, draft: draft, today: end) == nil)
    // Older stores decode without snapshots.
    var plain = try JSONSerialization.jsonObject(with: JSONEncoder().encode(done)) as! [String: Any]
    plain["itemKeys"] = nil
    let legacy = try JSONDecoder().decode(Trade.self, from: JSONSerialization.data(withJSONObject: plain))
    precondition(legacy.itemKeys == nil && legacy.products == done.products)
    print(
        "Past sellers passed sold out, newest first, repeats, baskets, renames, units, exclusions, legacy data, consent and privacy."
    )
}
// Feature 5: listing creation from a spoken or typed offer.
do {
    let ai = LocalAIProvider()
    func parse(_ text: String, photo: String? = nil) -> ListingInterpretation {
        let clue = photo.map {
            AskInput.PhotoClue(category: AIService.category($0), item: LocalAIProvider.item(in: $0))
        }
        return ai.listing(ListingInput(text: text, photo: clue))
    }
    let mango = parse("Mangoes, 500 each")
    precondition(mango.name == "Mangoes" && mango.price == 500 && mango.unit == "piece" && mango.stock == nil)
    precondition(mango.itemKey == "mango" && mango.category == "Groceries" && mango.service == false)
    precondition(mango.missing == [.stock])
    let stocked = parse("Mangoes, 500 each, 40 in stock")
    precondition(stocked.price == 500 && stocked.stock == 40 && stocked.missing.isEmpty)
    // Price versus count. A naked number is neither.
    let counted = parse("I have 40 mangoes at 500 each")
    precondition(counted.name == "Mangoes" && counted.stock == 40 && counted.price == 500)
    let swapped = parse("500 mangoes, 40 BIF each")
    precondition(swapped.stock == 500 && swapped.price == 40)
    let rice = parse("Rice 2,000 per kg, 50 kg available")
    precondition(rice.name == "Rice" && rice.price == 2000 && rice.unit == "kg" && rice.stock == 50)
    let naked = parse("Mangoes 500")
    precondition(naked.price == nil && naked.stock == nil && naked.missing == [.price, .stock])
    let french = parse("Mangues 500 FBu la pièce, 30 en stock")
    precondition(french.price == 500 && french.unit == "piece" && french.stock == 30)
    let swahili = parse("Maembe 500 kila moja, nina 25")
    precondition(swahili.itemKey == "mango" && swahili.price == 500 && swahili.stock == 25)
    // Zero stock is an answer, not a missing value.
    precondition(parse("Mangoes, 500 each, none left").stock == 0)
    precondition(parse("Mangoes 500 each, 0 in stock").missing.isEmpty)
    // The spoken item wins over a photo and raises a check. A photo alone names the item.
    let conflict = parse("Mangoes, 500 each", photo: "rice.jpg")
    precondition(conflict.name == "Mangoes" && conflict.itemKey == "mango" && conflict.conflict == "rice")
    let pictured = parse("", photo: "rice.jpg")
    precondition(pictured.name == "Rice" && pictured.itemKey == "rice" && pictured.missing == [.price, .stock])
    let plumber = parse("Plumber, 15000 per hour")
    precondition(plumber.service == true && plumber.price == 15000 && plumber.unit == "hour")
    precondition(plumber.missing.isEmpty)

    // The editor draft fills fields, keeps corrections and publishes nothing.
    var m = Market(today: end)
    m.installOrderSamples(now: Double(end * 86400))
    let seller = m.members.firstIndex { $0.profile.name == "Odette Niyonzima" }!
    m.current = seller
    let untouched = m
    var listing = Listing()
    precondition(listing.stockField == "" && Listing(name: "Rice", stock: nil).stockField == "20")
    var price = String(listing.price)
    var stock = listing.stockField
    var offer = ListingDraft(listing, price: price, stock: stock)
    precondition(offer.question == "What are you selling?" && !offer.needsReview)
    // Denied or cancelled dictation leaves the text empty. Nothing is suggested.
    AIService.prefill(&offer, listing: &listing, price: &price, stock: &stock)
    precondition(offer.suggested.isEmpty && listing.name.isEmpty && price == "0" && listing.service)
    offer.text = "Mangoes, 500 each"
    AIService.prefill(&offer, listing: &listing, price: &price, stock: &stock)
    precondition(listing.name == "Mangoes" && price == "500" && listing.unit == "piece" && !listing.service)
    precondition(stock.isEmpty && offer.suggested == ["Name", "Price", "Unit", "Type"])
    precondition(offer.question == "How many are in stock?" && offer.problem == "How many are in stock?")
    precondition(listing.itemKey == "mango" && listing.category == "Groceries")
    // Manual corrections survive another dictation.
    price = "450"
    listing.name = "Ripe mangoes"
    offer.text = "Mangoes, 500 each, 40 in stock"
    AIService.prefill(&offer, listing: &listing, price: &price, stock: &stock)
    precondition(listing.name == "Ripe mangoes" && price == "450" && stock == "40")
    precondition(offer.manual == ["Name", "Price"] && offer.suggested == ["Unit", "Type", "Stock"])
    precondition(offer.problem == nil && offer.question.isEmpty)
    // A suggestion the new text no longer supports is cleared, never kept as an invented count.
    offer.text = "Mangoes 500 each"
    AIService.prefill(&offer, listing: &listing, price: &price, stock: &stock)
    precondition(stock.isEmpty && offer.problem == "How many are in stock?")
    offer.text = "Mangoes 500 each, 40 in stock"
    AIService.prefill(&offer, listing: &listing, price: &price, stock: &stock)
    precondition(stock == "40" && offer.needsReview)
    precondition(offer.summary == "Ripe mangoes · 450 BIF per piece · 40 in stock")
    // A photo of something else raises a check without replacing the spoken item.
    listing.photo = AIService.photo(file: "p.jpg", name: "rice.jpg", red: 0, green: 0, blue: 0)
    AIService.prefill(&offer, listing: &listing, price: &price, stock: &stock)
    precondition(offer.conflict == "The photo looks like rice. Check the name." && listing.itemKey == "mango")
    listing.photo = nil
    AIService.prefill(&offer, listing: &listing, price: &price, stock: &stock)
    precondition(offer.conflict.isEmpty)
    // Zero stock is accepted.
    var zero = Listing()
    var zeroPrice = "0"
    var zeroStock = ""
    var zeroOffer = ListingDraft(zero, price: zeroPrice, stock: zeroStock)
    zeroOffer.text = "Mangoes, 500 each, 0 in stock"
    AIService.prefill(&zeroOffer, listing: &zero, price: &zeroPrice, stock: &zeroStock)
    precondition(zeroStock == "0" && zeroOffer.problem == nil)
    // An existing listing's values count as the seller's own.
    var rental = Listing(
        name: "Office rental", summary: "Room", details: "Room",
        rates: [ServiceRate(unit: .day, price: 50000, tax: 0)], price: 0)
    let rates = rental.rates
    var rentalPrice = "0"
    var rentalStock = rental.stockField
    var rentalOffer = ListingDraft(rental, price: rentalPrice, stock: rentalStock)
    rentalOffer.text = "Mangoes 60000 per day, 5 in stock"
    AIService.prefill(&rentalOffer, listing: &rental, price: &rentalPrice, stock: &rentalStock)
    precondition(rental.name == "Office rental" && rental.service && rental.rates == rates && rentalPrice == "0")
    // Cancelling discards the draft. Nothing reached the store.
    precondition(m == untouched)

    // Saving needs the seller's own branch. Matching needs an open, complete shop.
    listing.price = Int(price)!
    listing.stock = Int(stock)!
    (listing.summary, listing.details) = AIService.describe(listing, area: "Kinama")
    var wrong = listing
    wrong.walletShop = "missing-branch"
    precondition(!m.canSave(wrong))
    m.save(wrong)
    precondition(m == untouched)
    let key = WalletService.primary
    m.members[seller].shops?[key]?.status = 1
    m.save(listing)
    let saved = m.shop.listings.first { $0.id == listing.id }!
    precondition(saved.itemKey == "mango" && saved.category == "Groceries" && saved.stockChecked != nil)
    m.current = 0
    var ask = AskDraft(text: "mangoes in Kinama")
    AIService.suggest(&ask)
    func listed(_ id: String) -> Bool {
        guard case .found(let results) = m.askOutcome(ask, today: end) else { return false }
        return results.contains { $0.item.id == id }
    }
    precondition(!listed(listing.id))
    m.members[seller].shops?[key]?.status = 0
    precondition(listed(listing.id))
    let holder = m.members[seller].shops?[key]?.holder ?? ""
    m.members[seller].shops?[key]?.holder = ""
    precondition(!listed(listing.id))
    m.members[seller].shops?[key]?.holder = holder
    precondition(listed(listing.id))
    // A sold-out listing is saved but never matched. A photo clue matches a vaguely named listing.
    m.current = seller
    var empty = listing
    empty.id = "zero-mangoes"
    empty.stock = 0
    m.save(empty)
    var fruit = listing
    fruit.id = "fruit"
    fruit.name = "Fresh fruit"
    fruit.itemKey = "mango"
    m.save(fruit)
    var renamed = listing
    renamed.id = "renamed"
    renamed.name = "Rice"
    m.save(renamed)
    precondition(m.shop.listings.first { $0.id == "renamed" }?.itemKey == "rice")
    m.current = 0
    precondition(!listed("zero-mangoes") && listed("fruit") && !listed("renamed"))
    // Older stores decode without the new fields.
    var plain = try JSONSerialization.jsonObject(with: JSONEncoder().encode(saved)) as! [String: Any]
    plain["itemKey"] = nil
    plain["category"] = nil
    let legacy = try JSONDecoder().decode(Listing.self, from: JSONSerialization.data(withJSONObject: plain))
    precondition(legacy.itemKey == nil && legacy.category == nil && legacy.name == saved.name)
    print(
        "Listing creation passed the mango example, stock, price versus count, languages, photos, corrections, review and publication."
    )
}
// Feature 6: verified ratings feed the seller component of ranking.
do {
    let t0 = Double(end * 86400)
    var m = Market(today: end)
    m.installOrderSamples(now: t0)
    // Seeded legacy reviews still count exactly as before.
    for seller in m.members.indices {
        var legacy = Stars()
        if let buckets = m.members[seller].profile.sampleCounts { legacy.buckets = buckets }
        for r in m.records where r.seller == seller && r.cancelled != true && r.buyer != seller {
            if let value = r.review?.shop { legacy.buckets[value - 1] += 1 }
        }
        precondition(m.stars(seller) == legacy)
    }
    func fictional(_ name: String) -> Int {
        m.members.indices.first { m.members[$0].identity.isEmpty && m.members[$0].profile.name == name }!
    }
    let first = fictional("Laiterie Amahoro")
    let second = fictional("Ferme Ubuntu")
    let members = m.members.count
    m.installOrderSamples(now: t0 + 60)
    precondition(m.members.count == members && m.seedVersion == 13)
    var milk = AskDraft(text: "Fresh milk in Kinama")
    AIService.suggest(&milk)
    func ranked() -> [Match] { m.matches(milk, today: end) }
    func order() -> [Int] { ranked().map(\.seller) }
    func score(_ seller: Int) -> Double { ranked().first { $0.seller == seller }!.score }
    // Two unrated sellers tie. The stable ID puts the first one ahead.
    precondition(order() == [first, second] && score(first) == score(second))
    precondition(m.stars(first).count == 0 && m.stars(second).count == 0)
    let prior = MatchingService.reputation(m, seller: second)
    precondition(prior == Stars().quality)
    let seeded = m.purchases.first { $0.seller == second }!
    precondition(m.eligible(seeded, today: end) && seeded.review == nil && m.ratingStatus(seeded) == nil)

    // A completed purchase, a rating and the same search: the score and the order change.
    let unrated = score(second)
    precondition(m.rate(seeded.id, shop: 5, service: 5, today: end))
    precondition(MatchingService.reputation(m, seller: second) > prior && score(second) > unrated)
    precondition(order() == [second, first] && m.stars(second).count == 1)
    let counted = "Your rating counts toward this shop’s ranking."
    precondition(m.ratingStatus(m.purchases.first { $0.id == seeded.id }!) == counted)
    // An edit replaces the stars. There is still one review and the seller falls behind.
    precondition(m.rate(seeded.id, shop: 1, service: 2, today: end + 1))
    precondition(m.stars(second).count == 1 && m.stars(second).buckets[0] == 1)
    precondition(order() == [first, second] && score(second) < score(first))
    // The edit window closes seven days after the first rating.
    precondition(!m.rate(seeded.id, shop: 5, service: 5, today: end + 7))
    precondition(m.rate(seeded.id, shop: 5, service: 5, today: end + 6) && order() == [second, first])
    // Only the signed-in buyer of the order can rate it, never the seller or another account.
    m.current = second
    precondition(!m.eligible(seeded) && !m.rate(seeded.id, shop: 1, service: 1, today: end))
    m.current = first
    precondition(!m.rate(seeded.id, shop: 1, service: 1, today: end))
    m.current = 0
    precondition(m.stars(second).buckets[4] == 1)

    // A real checkout from the first seller, used for incomplete orders and reversals.
    func buy(_ seller: Int, at t: Double, confirm: Bool = true) -> String {
        let id = m.members[seller].profile.listings[0].id
        precondition(OrderService.change(&m, seller, id, 1))
        let cart = OrderService.checkout(m, seller: seller)!
        precondition(OrderService.submit(&m, cart, approved: true, now: t) == nil)
        m.current = seller
        precondition(OrderService.act(&m, cart.id, "accept", now: t + 10))
        var step = 20.0
        while m.trades.first(where: { $0.id == cart.id })!.stage != .delivered && step < 100 {
            precondition(OrderService.act(&m, cart.id, "advance", now: t + step))
            step += 10
        }
        m.current = 0
        if confirm { precondition(OrderService.act(&m, cart.id, "confirm", now: t + 100)) }
        return cart.id
    }
    // An order that is delivered but not confirmed cannot be rated, even through a mirrored record.
    let open = buy(first, at: t0, confirm: false)
    precondition(!m.purchases.contains { $0.id == open } && !m.rate(open, shop: 5, service: 5, today: end))
    let owner = m.members[first].profile
    let mirror = Record(
        id: open, buyer: 0, seller: first, provider: owner.name, area: owner.area, item: "Fresh milk",
        date: end, amount: 1500, tax: 0, issued: false)
    m.records.insert(mirror, at: 0)
    precondition(!m.verifiedPurchase(mirror) && !m.eligible(mirror, today: end))
    precondition(!m.rate(open, shop: 5, service: 5, today: end))
    m.records.removeAll { $0.id == open }
    // A legacy pickup record for a placed trade's Ask is a duplicate of that order.
    let i = m.trades.firstIndex { $0.id == open }!
    m.trades[i].ask = "ask-milk"
    var pickup = mirror
    pickup.id = "pickup-milk"
    pickup.askID = "ask-milk"
    m.records.insert(pickup, at: 0)
    precondition(!m.verifiedPurchase(pickup) && !m.rate(pickup.id, shop: 5, service: 5, today: end))
    precondition(OrderService.act(&m, open, "confirm", now: t0 + 200))
    let completed = m.purchases.first { $0.id == open }!
    precondition(m.verifiedPurchase(completed) && !m.verifiedPurchase(pickup))
    precondition(m.rate(open, shop: 4, service: 4, today: end) && m.stars(first).count == 1)

    // An open return pauses the rating. A declined return and a dispute keep it paused.
    precondition(OrderService.act(&m, seeded.id, "return", reason: "Sour", now: t0 + 300))
    let returned = m.purchases.first { $0.id == seeded.id }!
    precondition(!m.verifiedPurchase(returned) && !m.eligible(returned, today: end))
    precondition(!m.rate(seeded.id, shop: 5, service: 5, today: end) && m.stars(second).count == 0)
    let paused = "Rating paused while a return or dispute is open."
    precondition(m.ratingStatus(returned) == paused && returned.review?.shop == 5)
    precondition(order() == [first, second] && MatchingService.reputation(m, seller: second) == prior)
    m.current = second
    precondition(OrderService.act(&m, seeded.id, "refuse", reason: "It was fresh", now: t0 + 310))
    m.current = 0
    precondition(OrderService.act(&m, seeded.id, "dispute", reason: "Sour", now: t0 + 320))
    precondition(m.stars(second).count == 0 && m.ratingStatus(returned) == paused)

    // A refund removes a rating from ranking. The unrated seller stays in the results.
    let refunded = buy(first, at: t0 + 400)
    precondition(m.rate(refunded, shop: 5, service: 5, today: end) && m.stars(first).count == 2)
    let rated = score(first)
    precondition(OrderService.act(&m, refunded, "return", reason: "Spilled", now: t0 + 500))
    m.current = first
    precondition(OrderService.act(&m, refunded, "approve", now: t0 + 510))
    m.current = 0
    let reversal = m.purchases.first { $0.id == refunded }!
    precondition(reversal.cancelled == true && !m.eligible(reversal, today: end))
    precondition(!m.rate(refunded, shop: 5, service: 5, today: end))
    precondition(m.ratingStatus(reversal) == "Rating not counted. This order was refunded or cancelled.")
    precondition(m.stars(first).count == 1 && score(first) < rated)
    precondition(Set(order()) == [first, second] && m.stars(second).count == 0)

    // Verified legacy purchases keep working. A self-purchase never counts.
    let milkListing = m.members[first].profile.listings[0]
    m.log(seller: first, item: milkListing, date: end)
    let legacy = m.purchases[0]
    precondition(m.verifiedPurchase(legacy) && m.rate(legacy.id, shop: 3, service: 3, today: end))
    precondition(m.stars(first).count == 2)
    m.current = first
    m.log(seller: first, item: milkListing, date: end)
    let own = m.records[0]
    precondition(!m.verifiedPurchase(own) && !m.eligible(own, today: end))
    m.current = 0
    let roundTrip = try JSONDecoder().decode(Market.self, from: JSONEncoder().encode(m))
    precondition(roundTrip == m && roundTrip.stars(first) == m.stars(first))
    print(
        "Ratings passed verified purchases, ranking changes, edits, the edit window, other accounts, incomplete orders, returns, disputes, refunds and legacy records."
    )
}

// Phase 1 kernel: MemberID encodes as a plain number, so stored JSON keeps its shape.
do {
    let ids: [MemberID] = [16, MemberID(3)]
    let encoded = try JSONEncoder().encode(ids)
    precondition(String(decoding: encoded, as: UTF8.self) == "[16,3]")
    let decoded = try JSONDecoder().decode([MemberID].self, from: Data("[16,3]".utf8))
    precondition(decoded == ids)
    precondition(ids.sorted() == [3, 16] && MemberID(16).description == "16")
    precondition(BIF.format(7000) == "7 000 BIF" && BIF.format(0) == "0 BIF")
    precondition(BIF.format(1_234_567) == "1 234 567 BIF")
    precondition(Desk().money(23600) == "23 600 BIF")
    print("Kernel passed MemberID number encoding, ordering and BIF grouping.")
}
