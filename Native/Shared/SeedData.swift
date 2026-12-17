import Foundation
import HafiKernel

// The only fixture source. Replace this bootstrap when accounts come from the server.
extension Market {
    mutating func installSeeds(today:Int=Days.today) {
        defer {installReviews(today);installChats(today);installDocuments(today)}
        guard seedVersion == nil else{return}
        let daily=Array(0...6), weekdays=Array(0...4), regular=Array(0...5)
        func item(_ name:String,_ summary:String,_ price:Int,_ rate:Int=0,goods:Bool=false,disabled:Bool=false)->Listing {
            Listing(name:name,summary:summary,details:summary+(goods ? ". Price per unit for collection at the shop.":". Confirm a time and address before booking. Materials billed separately."),price:price,rate:rate,service:!goods,enabled:!disabled)
        }
        func shop(_ name:String,_ area:String,_ days:[Int],_ stars:Double,_ km:Double,_ listings:[Listing])->Provider {
            Provider(name:name,area:area,days:days,listings:listings,stars:stars,km:km)
        }
        let tap=item("Tap repair","Leak check and washer fitting",15000,TaxConfig.defaultVAT)
        let elbow=item("PVC elbow 25 mm","Right angle pipe fitting",3000,goods:true)
        let mine=shop("Atelier Ndayizeye","Kinama",regular,4.8,0.6,[
            tap,elbow,item("Socket installation","One wall outlet and safety check",19000,TaxConfig.defaultVAT),
            item("Motorbike transport","Short ride within Kinama",3000),
            item("Phone data bundle","One day of mobile data",1500,disabled:true)])
        let shops=[
            shop("Aline Niyonkuru","Kinama",regular,4.7,0.8,[item("Tap repair","Kitchen or bathroom tap repair",14000,TaxConfig.defaultVAT),item("PVC elbow 25 mm","Pipe fitting for a sink",2700,goods:true)]),
            shop("Jean Ndayishimiye","Kamenge",weekdays,4.9,2.1,[item("Electrician · Socket repair","Repair one wall socket",22000,TaxConfig.defaultVAT)]),
            shop("Bella Irakoze","Asiatique",[0,2,3,4,5],4.6,3.2,[item("Phone screen replacement","Install and test a new screen",34000,TaxConfig.defaultVAT)]),
            shop("Chantal Ntahombaye","Kinama",daily,4.8,0.4,[item("Electrician · Outlet repair","Inspect and repair a faulty outlet",17500,TaxConfig.defaultVAT)]),
            shop("Eric Manirakiza","Ngagara",regular,4.3,2.7,[item("Taxi transport","Ride for up to three passengers",12000)]),
            shop("Diane Nizigiyimana","Kinama",daily,4.9,0.7,[item("Moto transport","One local trip",3500)]),
            shop("Garage Hakizimana","Kamenge",regular,4.5,1.9,[item("Mechanic · Engine check","Motorcycle diagnostics",18000,TaxConfig.defaultVAT)]),
            shop("Claude Nduwayo","Ngagara",daily,4.9,1.5,[item("Mechanic · Motorbike repair","Brake inspection and adjustment",14000,TaxConfig.defaultVAT)]),
            shop("Divine Uwimana","Kinama",daily,4.8,0.3,[item("Lumitel data bundle","Mobile data activation",2000),item("Airtime","Phone credit top-up",1000)]),
            shop("Quincaillerie Mugisha","Kamenge",regular,4.6,1.4,[item("Cement 50 kg","One sealed bag of cement",48000,TaxConfig.defaultVAT,goods:true),item("PVC elbow 25 mm","Water pipe fitting",3100,goods:true)]),
            shop("Odette Niyonzima","Kinama",daily,4.9,0.5,[item("Rice 1 kg","Local white rice",4600,goods:true),item("Beans 1 kg","Red beans",3900,goods:true)]),
            shop("Salon Keza","Mutanga",[1,2,3,4,5,6],4.7,4.2,[item("Hair braiding","Simple natural braids",25000)])]
        let fresh=members.isEmpty
        if fresh {
            members.append(Member(identity:Self.email,verifier:Self.demoVerifier,first:"Hafi",middle:"",last:"Demo",profile:mine))
        } else {
            guard members.first?.identity==Self.email else{return}
            if members[0].profile.name=="My workshop"{members[0].profile.name=mine.name}
            members[0].profile.stars=mine.stars
            members[0].profile.km=mine.km
            for product in mine.listings.dropFirst(2) where !members[0].profile.listings.contains(where:{$0.name==product.name}){
                members[0].profile.listings.append(product)
            }
            records.removeAll{$0.sample && $0.buyer==0}
        }
        var ids=[0]
        for (i,p) in shops.enumerated(){
            if !fresh && i<3 && members.indices.contains(i+1) && members[i+1].identity.isEmpty {
                members[i+1].profile=p
                ids.append(i+1)
            } else {
                ids.append(members.count)
                members.append(Member(identity:"",verifier:"",first:p.name,middle:"",last:"",profile:p))
            }
        }
        let previous=current
        current=0
        defer {current=previous;seedVersion=2}
        let vendors=[6,2,7,9,5,1,11,3,4,10,12,8]
        var past=[Request]()
        for offset in (0..<12).reversed() {
            let start=Days.start(today,-offset)
            let date=offset==0 ? today : start+min(7,Days.parts(today).day-1)
            let seller=ids[vendors[offset]], p=members[seller].profile, product=p.listings[0]
            log(seller:seller,item:product,date:date,issued:offset != 4,sample:true)
            records[0].rating=offset==2 ? 2 : offset%3==0 ? 4:5
            let category=AIService.category(product.name)
            records[0].category=category
            let quote=Quote(shop:p.name,total:product.total,minutes:30,seller:seller,km:p.km,availability:"Booked",tax:product.tax)
            past.insert(Request(part:product.name,amount:1,area:p.area,due:1,quotes:[quote],chosen:0,collected:true,category:category,date:date),at:0)
        }
        let taxi=members[ids[5]].profile, service=taxi.listings[0]
        log(seller:ids[5],item:service,date:today,issued:false,sample:true)
        records[0].cancelled=true
        past.insert(Request(part:service.name,amount:1,area:taxi.area,due:1,quotes:[Quote(shop:taxi.name,total:service.total,minutes:15,seller:ids[5],km:taxi.km,availability:"Cancelled")],chosen:0,collected:false,category:"Transport",date:today),at:0)
        let cement=BillLine(shops[9].listings[0],quantity:2)
        past.insert(Request(part:"Two bags of cement",amount:2,area:"Kinama",due:2,quotes:[Quote(shop:shops[9].name,total:cement.total,minutes:30,listingID:shops[9].listings[0].id,seller:ids[10],km:shops[9].km,availability:"This week",tax:cement.tax)],category:"Building materials",date:today),at:0)
        past.insert(Request(part:"School uniform alteration",amount:1,area:"Kinama",due:2,category:"Other",date:today),at:0)
        desk.orders += past
    }

    private mutating func installReviews(_ today:Int) {
        guard seedVersion==2 else{return}
        let providers=members.indices.filter{$0==0 || members[$0].identity.isEmpty}
        guard providers.count>=13 else{return}
        members[0].favorites=[providers[2],providers[6]]
        members[0].bookmarks=[providers[2],providers[9]]
        for (i,seller) in providers.enumerated(){
            let p=members[seller].profile
            let count=i==4 ? 200:10*(i+1)
            let fours=Int(((5-(p.stars ?? 5))*Double(count)).rounded())
            members[seller].profile.sampleCounts=[0,0,0,fours,count-fours]
        }
        for i in records.indices where records[i].sample && records[i].buyer==0 {
            let order=records[i]
            guard let value=order.rating,order.cancelled != true else{continue}
            let text=value==2 ? "The repair took longer than agreed.":"Friendly service and clear pricing."
            records[i].review=Review(shop:value,service:value,written:order.date,text:text,reply:value==5 ? "Thank you for coming back!":nil)
            records[i].listingID=members[order.seller].profile.listings.first{$0.name==order.item}?.id
        }
        if let item=members[0].profile.listings.first {
            let customer=providers[1]
            let order=Record(id:"DEMO-R1",buyer:customer,seller:0,provider:members[0].profile.name,area:"Kinama",item:item.name,date:today-2,amount:item.price,tax:item.tax,issued:true,sample:true,rating:5,review:Review(shop:5,service:4,written:today-1,text:"Arrived on time and explained the repair."),listingID:item.id)
            records.append(order)
        }
        seedVersion=3
    }

    private mutating func installChats(_ today:Int) {
        guard seedVersion==3 else{return}
        let now=Date().timeIntervalSince1970
        let ids=members.indices.filter{$0==0 || members[$0].identity.isEmpty}
        for b in members.indices {
            for i in members[b].desk.orders.indices {
                var r=members[b].desk.orders[i]
                r.key=UUID().uuidString
                r.posted=Days.date(r.date ?? today).timeIntervalSince1970
                for j in r.quotes.indices {
                    if let texts=r.quotes[j].chat, r.quotes[j].seller != nil {
                        r.quotes[j].thread=UUID().uuidString
                        r.quotes[j].messages=texts.map{ChatMessage(sender:b,body:$0,read:true)}
                    }
                }
                members[b].desk.orders[i]=r
            }
        }
        let nearby:[(Int,String,String,String,Double,Int)]=[
            (1,"Replace a kitchen socket","Electrical","Kinama",0.6,0),
            (3,"Moto ride to the market","Transport","Kamenge",2.4,1),
            (6,"Check motorcycle brakes","Mechanic","Ngagara",3.1,2),
            (8,"Lumitel data bundle","Mobile & data","Kinama",0.9,0),
            (9,"Two bags of cement","Building materials","Kamenge",1.7,1),
            (12,"Local rice, 5 kg","Groceries","Mutanga",4.4,2)]
        for (i,d) in nearby.enumerated(){
            let r=Request(part:d.1,amount:1,area:d.3+" · House 12",due:d.5,key:UUID().uuidString,posted:now-Double(180+i*480),distance:d.4,category:d.2,date:today)
            members[ids[d.0]].desk.orders.append(r)
        }
        for (i,entry) in [(10,"I can reserve both bags for you."),(6,"Thank you for riding with me!"),(2,"Is the new socket working well?")].enumerated(){
            let seller=ids[entry.0]
            guard let j=members[0].desk.orders.firstIndex(where:{$0.quotes.first?.seller==seller && $0.quotes.first?.thread==nil}) else{continue}
            members[0].desk.orders[j].quotes[0].thread=UUID().uuidString
            members[0].desk.orders[j].quotes[0].messages=[ChatMessage(sender:seller,body:entry.1,time:now-Double(360+i*2700),read:i==2)]
        }
        seedVersion=4
    }

    private mutating func installDocuments(_ today:Int) {
        guard seedVersion==4 else{return}
        let saved=current
        defer {current=saved;seedVersion=5}
        let ids=members.indices.filter{$0==0 || members[$0].identity.isEmpty}
        guard ids.count>=13 else{return}
        for (n,i) in ids.enumerated() {
            let vat=[0,1,2,3,4,7,8,10].contains(n)
            var p=BillingProfile()
            p.vat=vat;p.tin=vat ? "DEMO-\(100000+n)":""
            p.phone="+257 00 00 "+String(format:"%04d",n)
            p.address=members[i].profile.area+", Bujumbura"
            p.french=n==3 || n==9
            p.terms=p.french ? "Merci de votre confiance.":"Thank you for choosing our shop."
            members[i].profile.billing=p
        }
        // Rebuild historical issued snapshots once, oldest first.
        for order in records.sorted(by:{$0.date<$1.date}) where order.cancelled != true && members.indices.contains(order.seller) && (order.issued || order.sample) {
            current=order.seller
            guard let id=InvoiceService.manual(&self,order:order.id,today:order.date) else{continue}
            let age=Days.parts(today).month-Days.parts(order.date).month+(Days.parts(today).year-Days.parts(order.date).year)*12
            let method=PayMethod.allCases[abs(age)%PayMethod.allCases.count]
            InvoiceService.issue(&self,id,method:method,due:order.date+14,today:order.date)
            if age%4 != 0 || order.seller==0 {
                InvoiceService.pay(&self,id,amount:age%4==1 ? order.total/2:order.total,method:method,today:order.date)
            }
            if order.sample && age==8 {InvoiceService.credit(&self,id,today:order.date)}
        }
        current=0
        let rate=TaxConfig.defaultVAT
        let lines=[BillLine(name:"Electrical repair",quantity:1,unit:"service",price:60000,discount:0,rate:rate),
                   BillLine(name:"Wall socket",quantity:2,unit:"item",price:15000,discount:0,rate:rate)]
        let seller=ids[2]
        let fixture=Record(id:"DEMO-BI-01",buyer:0,seller:seller,provider:members[seller].profile.name,area:"Kamenge",item:"Electrical repair and sockets",date:Days.start(today,-3),amount:90000,tax:TaxConfig.tax(90000,rate),issued:true,sample:true,category:"Electrical",billingLines:lines)
        records.append(fixture)
        current=seller
        if let id=InvoiceService.manual(&self,order:fixture.id,today:fixture.date){
            InvoiceService.issue(&self,id,method:.mobile,terms:"Three-month warranty on parts.",today:fixture.date)
            InvoiceService.pay(&self,id,amount:fixture.total,method:.mobile,today:fixture.date)
        }
        current=0
        for (n,buyer) in [ids[3],ids[4],ids[5]].enumerated(){
            var order=fixture
            order.id="DEMO-SALE-\(n)";order.seller=0;order.provider=shop.name;order.buyer=buyer
            order.date=today-n;order.issued=false
            records.append(order)
            if n<2,let id=InvoiceService.manual(&self,order:order.id,today:order.date),n==1 {
                InvoiceService.issue(&self,id,method:.mobile,today:order.date)
            }
        }
    }
}

extension Market {
    // App preview fixtures use the same transitions as a real checkout.
    mutating func installOrderSamples(now:Double=OrderService.now) {
        defer {
            installDurationSamples()
            installWalletSamples(now)
            installProfiles()
            installDemoPins()
            installStockCheck(now)
            installPastSale(now)
            installRatingExample(now)
        }
        guard seedVersion==5, members.first?.identity==Self.email else{return}
        let ids=[0]+members.indices.filter{members[$0].identity.isEmpty}
        guard ids.count>=13 else{return}
        let viewer=current,oldCart=basket
        defer{current=viewer;basket=oldCart;seedVersion=6}
        basket=[]
        for (n,id) in ids.enumerated() {
            if members[id].profile.deliveryFee==nil {members[id].profile.deliveryFee=1500+(n%3)*500}
            if [0,5,6].contains(n) {
                members[id].profile.rideFee=n==5 ? 6000:3000
                members[id].profile.vehicle=n==5 ? "Car":"Motorcycle"
            }
        }
        var elapsed=Double(3600)
        func seed(_ m:inout Market,_ buyer:Int,_ seller:Int,_ service:Bool,_ method:Tender,_ delivery:Delivery,_ steps:[String],rider:Int=6) {
            let customer=ids[buyer],vendor=ids[seller]
            m.current=customer
            guard let listing=m.members[vendor].profile.listings.first(where:{$0.service==service && $0.enabled && $0.available}) else{return}
            if !service {OrderService.change(&m,vendor,listing.id,1)}
            guard var o=OrderService.checkout(m,seller:vendor,service:service ? listing.id:nil) else{return}
            elapsed-=100
            let t=now-elapsed
            o.sample=true;o.delivery=delivery;o.payment.method=method
            o.address="Kinama · Avenue du Marché, 12"
            if service {o.slot=OrderService.slots(m,vendor,now:t).first}
            if delivery == .seller {o.fee=m.members[vendor].profile.deliveryFee ?? 0}
            if delivery == .rider {o.rider=ids[rider];o.fee=m.members[ids[rider]].profile.rideFee ?? 0}
            guard OrderService.submit(&m,o,approved:true,now:t)==nil else{return}
            for (i,step) in steps.enumerated() {
                if ["job","pickup"].contains(step) {m.current=ids[rider]}
                else if ["cancel","return","confirm","dispute"].contains(step) {m.current=customer}
                else if step=="advance" && delivery == .rider && m.trades[0].stage == .transit {m.current=ids[rider]}
                else {m.current=vendor}
                _=OrderService.act(&m,o.id,step,reason:"Item arrived damaged",now:t+Double(i+1)*8)
            }
        }
        let first=["accept"],prep=first+["advance"],moving=prep+["advance"],finish=moving+["advance"]
        seed(&self,0,11,false,.cash,.pickup,[])
        seed(&self,0,10,false,.lumi,.seller,first)
        seed(&self,0,1,false,.card,.pickup,prep)
        seed(&self,0,11,false,.cash,.pickup,moving)
        seed(&self,0,10,false,.eco,.rider,prep+["job","pickup"])
        seed(&self,0,2,true,.lumi,.visit,first)
        seed(&self,0,7,true,.card,.visit,moving)
        seed(&self,0,2,true,.eco,.visit,finish+["confirm"])
        seed(&self,0,11,false,.lumi,.seller,finish+["confirm"])
        seed(&self,0,11,false,.cash,.seller,["cancel"])
        seed(&self,0,10,false,.card,.pickup,finish+["return","approve"])
        seed(&self,0,10,false,.eco,.seller,finish+["return"])
        seed(&self,0,3,true,.lumi,.visit,finish+["dispute"])
        seed(&self,0,7,true,.card,.visit,finish)
        seed(&self,0,10,false,.eco,.rider,prep+["job","pickup","advance"])
        seed(&self,0,1,true,.lumi,.visit,[])
        seed(&self,5,0,false,.lumi,.seller,finish+["return"])
        seed(&self,6,0,true,.card,.visit,finish+["confirm"])
        seed(&self,4,0,false,.cash,.pickup,moving)
        seed(&self,5,0,true,.eco,.visit,prep)
        seed(&self,3,0,false,.cash,.seller,[])
        seed(&self,2,0,true,.lumi,.visit,[])
        seed(&self,4,11,false,.eco,.rider,prep,rider:0)
        seed(&self,3,10,false,.card,.rider,prep+["job","pickup"],rider:0)
    }
}

extension Market {
    mutating func installDurationSamples(){
        guard seedVersion==6 else{return}
        let ids=[0]+members.indices.filter{members[$0].identity.isEmpty}
        guard ids.count>=13 else{return}
        let vat=TaxConfig.defaultVAT
        func electrician(_ rate:Int)->[ServiceRate] {
            [ServiceRate(unit:.hour,price:rate,tax:vat,minimum:2,note:"Parts billed separately"),
             ServiceRate(unit:.day,price:rate*6,tax:vat,note:"One full day on site"),
             ServiceRate(unit:.week,price:rate*30,tax:vat,enabled:false)]
        }
        if let i=members[0].profile.listings.firstIndex(where:{$0.name=="Socket installation" && $0.rates==nil}){
            members[0].profile.listings[i].rates=electrician(10000)
        }
        for index in [2,4] {
            let id=ids[index]
            if let i=members[id].profile.listings.firstIndex(where:{$0.name.contains("Electrician") && $0.rates==nil}) {
                members[id].profile.listings[i].rates=electrician(index==2 ? 12000:10000)
            }
        }
        func add(_ shop:String,_ owner:String,_ area:String,_ name:String,_ description:String,_ rates:[ServiceRate]){
            let item=Listing(name:name,summary:description,details:description, rates:rates,price:rates[0].price,rate:rates[0].tax)
            var p=Provider(name:shop,area:area,days:Array(0...6),listings:[item],stars:4.7,km:2.4)
            p.billing=BillingProfile(phone:"+257 00 00 00 "+String(members.count),address:area+", Bujumbura",tin:"DEMO-R"+String(members.count),vat:true)
            members.append(Member(identity:"",verifier:"",first:owner,middle:"",last:"",profile:p))
        }
        add("Auto Mugisha","Léon Mugisha","Rohero","Car rental","Compact car with pickup in Rohero.",[
            ServiceRate(unit:.day,price:50000,tax:vat,note:"Fuel not included"),
            ServiceRate(unit:.week,price:300000,tax:vat,note:"Fuel not included"),
            ServiceRate(unit:.month,price:35000,tax:vat,automatic:true,note:"Fuel not included")])
        add("Bâtir Kinama","Agnès Ndayizeye","Kinama","Equipment rental","Rent a concrete mixer for a building site.",[
            ServiceRate(unit:.day,price:30000,tax:vat),
            ServiceRate(unit:.day,days:3,price:25000,tax:vat,automatic:true,note:"Includes pickup"),
            ServiceRate(unit:.week,price:145000,tax:vat)])
        add("Isuku Services","Aline Iradukunda","Ngagara","Cleaner","Regular cleaning for a home or office.",[
            ServiceRate(unit:.month,price:180000,tax:vat,note:"Supplies included"),
            ServiceRate(unit:.year,price:1920000,tax:vat)])
        seedVersion=7
    }
}

extension Market {
    // Historical demo transactions use the same posting, invoicing and payout
    // rules as new sales. Existing stores get the fixtures only once.
    private mutating func installWalletSamples(_ now:Double){
        guard seedVersion==7,members.first?.identity==Self.email,
              let buyer=members.indices.first(where:{$0 != 0 && members[$0].identity.isEmpty}) else{return}
        WalletService.migrate(&self)
        let old=current
        current=0
        defer{current=old;seedVersion=8}
        let branch=WalletService.Shop(id:"gihosha",name:"Atelier Gihosha")
        me.branches=[branch]
        if let i=shop.listings.firstIndex(where:{$0.name=="Socket installation"}) {
            shop.listings[i].walletShop=branch.id
        }
        let prior=Double(Days.start(OrderService.day(now),-1)*86400)
        let phone=BillingParty(me).phone
        func sample(_ m:inout Market,_ code:String,_ title:String,_ total:Int,_ tender:Tender,
                    _ time:Double,primary:Bool=false,refund:Bool=false){
            let tax=TaxConfig.includedTax(total,TaxConfig.defaultVAT)
            let lines=BillLine.agreed(title,1,total-tax,tax,nil)
            var o=Trade(buyer:buyer,seller:0,service:false,products:lines,listingIDs:[])
            o.sample=true;o.number="HF-"+code;o.walletShop=primary ? nil:branch.id
            o.category=AIService.category(title);o.pickup=primary ? "Kinama":"Gihosha"
            o.payment.method=tender;o.payment.commissionRate=WalletService.rate(o)
            o.placed=time-600;o.accepted=time-480;o.delivered=time-60;o.completed=time
            o.stage = .completed;o.payment.state=tender == .cash ? .received:.released
            o.events=[OrderEvent(stage:.placed,time:time-600,title:"Placed"),
                      OrderEvent(stage:.accepted,time:time-480,title:"Accepted"),
                      OrderEvent(stage:.paid,time:time-120,title:"Paid"),
                      OrderEvent(stage:.delivered,time:time-60,title:"Delivered"),
                      OrderEvent(stage:.completed,time:time,title:"Completed")]
            o.bill=InvoiceService.paidOrder(&m,o,day:OrderService.day(time))
            OrderService.link(&m,o)
            WalletService.record(&m,o,time)
            if refund {
                WalletService.reverse(&m,o,time+120)
                o.stage = .refunded;PaymentService.reverse(&o)
                o.events.append(OrderEvent(stage:.refunded,time:time+120,title:"Refunded"))
                if let bill=o.bill {o.credit=InvoiceService.credit(&m,bill,today:OrderService.day(time+120))}
            }
            m.trades.append(o)
        }
        sample(&self,"GH-101","Copper fittings",40000,.cash,prior+3600)
        _=WalletService.transfer(&self,shop:branch.id,action:.settle,network:.lumi,phone:phone,
            expected:WalletService.balance(self,shop:branch.id).owed,time:prior+7200)
        sample(&self,"GH-102","Extension cable",30000,.cash,prior+86400)
        sample(&self,"GH-103","Water pump",120000,.card,prior+172800)
        _=WalletService.transfer(&self,shop:branch.id,action:.withdraw,network:.eco,phone:phone,
            expected:WalletService.balance(self,shop:branch.id).net,time:prior+180000)
        sample(&self,"GH-104","Tap set",35000,.lumi,prior+250000,refund:true)
        sample(&self,"GH-105","Solar lamp kit",85000,.eco,now-2400)
        sample(&self,"KN-201","Bathroom fittings",170000,.cash,now-1,primary:true)
    }
}

extension Market {
    // Fictional demo coordinates. Only upgrade the former shared placeholder on seeded shops.
    private mutating func installDemoPins() {
        guard seedVersion == 9 else { return }
        let pins = [
            "Aline Niyonkuru": "-3.324,29.375", "Jean Ndayishimiye": "-3.341,29.381",
            "Bella Irakoze": "-3.373,29.362", "Chantal Ntahombaye": "-3.322,29.371",
            "Eric Manirakiza": "-3.345,29.360", "Diane Nizigiyimana": "-3.319,29.374",
            "Garage Hakizimana": "-3.338,29.383", "Claude Nduwayo": "-3.350,29.365",
            "Divine Uwimana": "-3.322,29.368", "Quincaillerie Mugisha": "-3.339,29.380",
            "Odette Niyonzima": "-3.318,29.372", "Salon Keza": "-3.365,29.383",
            "Auto Mugisha": "-3.382,29.370", "Bâtir Kinama": "-3.327,29.373",
            "Isuku Services": "-3.349,29.364",
        ]
        for i in members.indices where members[i].identity.isEmpty {
            guard let pin = pins[members[i].profile.name],
                members[i].shops?[WalletService.primary]?["pin"] == "-3.382, 29.364"
            else { continue }
            members[i].shops?[WalletService.primary]?["pin"] = pin
        }
        seedVersion = 10
    }

    // One fictional demo listing whose stock has not been checked for over a week.
    private mutating func installStockCheck(_ now: Double) {
        guard seedVersion == 10 else { return }
        defer { seedVersion = 11 }
        guard members.first?.identity == Self.email,
            let j = members[0].profile.listings.firstIndex(where: { $0.name == "PVC elbow 25 mm" && !$0.service })
        else { return }
        members[0].profile.listings[j].stockChecked = now - OrderConfig.staleStock - 3600
    }

    // One fictional seller whose mangoes sold out after a completed sale, for the past-seller fallback.
    // Built directly so the fictional owner gets no restock notice.
    private mutating func installPastSale(_ now: Double) {
        guard seedVersion == 11 else { return }
        defer { seedVersion = 12 }
        func fictional(_ name: String) -> Int? {
            members.indices.first { members[$0].identity.isEmpty && members[$0].profile.name == name }
        }
        guard members.first?.identity == Self.email, let seller = fictional("Odette Niyonzima"),
            let buyer = fictional("Chantal Ntahombaye"),
            !members[seller].profile.listings.contains(where: { $0.name == "Mangoes" })
        else { return }
        let time = now - 2 * 86400
        var mango = Listing(
            name: "Mangoes", summary: "Ripe local mangoes",
            details: "Ripe local mangoes. Price per unit for collection at the shop.", price: 500, service: false)
        mango.stock = 0
        mango.stockChecked = time
        members[seller].profile.listings.append(mango)
        var o = Trade(
            buyer: buyer, seller: seller, service: false, products: [BillLine(mango, quantity: 6)],
            listingIDs: [mango.id])
        o.sample = true
        o.number = "HF-PS-301"
        o.category = AIService.category(mango.name)
        o.pickup = members[seller].profile.area
        o.payment.method = .cash
        o.payment.state = .received
        o.placed = time - 600
        o.accepted = time - 480
        o.delivered = time - 60
        o.completed = time
        o.stage = .completed
        o.stockTaken = true
        o.events = [
            OrderEvent(stage: .placed, time: time - 600, title: "Placed"),
            OrderEvent(stage: .accepted, time: time - 480, title: "Accepted"),
            OrderEvent(stage: .delivered, time: time - 60, title: "Delivered"),
            OrderEvent(stage: .completed, time: time, title: "Completed"),
        ]
        o.itemKeys = OrderService.itemKeys(self, o)
        trades.append(o)
        let owner = members[seller].profile
        records.insert(
            Record(
                id: o.id, buyer: buyer, seller: seller, provider: owner.name, area: owner.area, item: o.title,
                date: OrderService.day(time), amount: o.total - o.tax, tax: o.tax, issued: true, sample: true,
                category: o.category, billingLines: o.lines, listingID: mango.id), at: 0)
    }

    // Two fictional, unrated dairy shops in Kinama with the same milk, and one unrated completed
    // purchase from the second by the demo buyer. Rating it moves that shop ahead in the same Ask.
    private mutating func installRatingExample(_ now: Double) {
        guard seedVersion == 12 else { return }
        defer { seedVersion = 13 }
        let key = WalletService.primary
        guard members.first?.identity == Self.email,
            let template = members.firstIndex(where: { $0.identity.isEmpty && $0.profile.name == "Bâtir Kinama" }),
            let base = members[template].shops?[key],
            !members.contains(where: { $0.profile.name == "Laiterie Amahoro" })
        else { return }
        var sellers = [Int]()
        for (shop, first, last, pin) in [
            ("Laiterie Amahoro", "Josiane", "Ndikumana", "-3.326,29.372"),
            ("Ferme Ubuntu", "Pacifique", "Nimbona", "-3.326,29.374"),
        ] {
            let id = members.count
            let milk = Listing(
                name: "Fresh milk", summary: "Fresh cow milk",
                details: "Fresh cow milk. Price per litre for collection at the shop.", stock: 40,
                stockChecked: now, unit: "litre", price: 1500, service: false)
            var p = Provider(name: shop, area: "Kinama", days: Array(0...6), listings: [milk], km: 1.2)
            p.billing = BillingProfile(
                phone: "+257 00 00 00 " + String(id), address: "Kinama, Bujumbura", tin: "DEMO-R" + String(id))
            p.avatar = Attachment(file: "seed-portrait", hint: "")
            var member = Member(identity: "", verifier: "", first: first, middle: "", last: last, profile: p)
            var d = base
            d["name"] = shop
            d["short"] = String(shop.prefix(14))
            d["category"] = AIService.category(milk.name)
            d["sub"] = milk.name
            d["summary"] = "Local dairy in Kinama"
            d["serviceArea"] = "5 km around Kinama"
            d["registration"] = "DEMO-" + String(id + 1)
            d["pin"] = pin
            d.billing = p.billing
            d["whatsapp"] = p.billing.phone
            d.holder = first + " " + last
            d.lastFour = String(format: "%04d", 1000 + id)
            member.shops = [key: d]
            members.append(member)
            sellers.append(id)
        }
        let seller = sellers[1]
        let time = now - 86400
        let listing = members[seller].profile.listings[0]
        var o = Trade(
            buyer: 0, seller: seller, service: false, products: [BillLine(listing, quantity: 2)],
            listingIDs: [listing.id])
        o.sample = true
        o.number = "HF-RT-401"
        o.category = AIService.category(listing.name)
        o.pickup = "Kinama"
        o.payment.method = .cash
        o.payment.state = .received
        o.placed = time - 600
        o.accepted = time - 480
        o.delivered = time - 60
        o.completed = time
        o.stage = .completed
        o.stockTaken = true
        o.events = [
            OrderEvent(stage: .placed, time: time - 600, title: "Placed"),
            OrderEvent(stage: .accepted, time: time - 480, title: "Accepted"),
            OrderEvent(stage: .delivered, time: time - 60, title: "Delivered"),
            OrderEvent(stage: .completed, time: time, title: "Completed"),
        ]
        o.itemKeys = OrderService.itemKeys(self, o)
        members[seller].profile.listings[0].stock = 38
        trades.append(o)
        let owner = members[seller].profile
        records.insert(
            Record(
                id: o.id, buyer: 0, seller: seller, provider: owner.name, area: owner.area, item: o.title,
                date: OrderService.day(time), amount: o.total - o.tax, tax: o.tax, issued: false, sample: true,
                category: o.category, billingLines: o.lines, listingID: listing.id), at: 0)
    }

    private mutating func installProfiles(){
        guard seedVersion==8 else{return}
        let user=current
        defer{current=user;seedVersion=9}
        for id in members.indices where id==0 || members[id].identity.isEmpty {
            current=id
            if id==0 {me.branches?.append(WalletService.Shop(id:"studio",name:"Kinama Studio"))}
            var a=me.account
            a.phone=Market.identity(shop.billing.phone);a.verified=Market.phoneOK(a.phone)
            a.joined=Days.start(Days.today,-18)
            a.banner=Attachment(file:"seed-user-landscape",hint:"")
            me.details=a
            if shop.avatar==nil {shop.avatar=Attachment(file:"seed-portrait",hint:"")}
            me.shops=[:]
            for branch in WalletService.shops(self) {
                var d=ShopService.get(self,id,branch.id)
                d["name"]=branch.name;d["short"]=String(branch.name.prefix(14))
                d["category"]=AIService.category(shop.listings.first?.name ?? "Goods")
                d["sub"]=shop.listings.first?.name ?? "Local supply"
                d["summary"]="Local service in "+shop.area
                d["description"]="Visit our workshop or request a quote for delivery in Bujumbura."
                d.languages=[1,3];d["year"]="2023"
                d.billing=shop.billing;d["whatsapp"]=d.billing.phone
                d["email"]="office@example.invalid";d["serviceArea"]="5 km around "+shop.area
                d["pin"]="-3.382, 29.364";d["response"]="20 minutes";d["lead"]="1 day"
                d["fee"]=String(shop.deliveryFee ?? 0);d["minimum"]="0"
                d.business=true;d["registration"]="DEMO-"+String(id+1);d.holder=me.fullName
                d.logo=Attachment(file:"seed-store",hint:"");d.banner=Attachment(file:"seed-shop-landscape",hint:"")
                d.lastFour=String(format:"%04d",1000+id);d.status=0
                if branch.id=="studio"{d.logo=nil;d.lastFour="";d.holder="";d.status=1}
                me.shops?[branch.id]=d
            }
        }
    }
}
