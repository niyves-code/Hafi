import Foundation
import HafiKernel

enum RateUnit:String,CaseIterable,Codable {
    case hour,day,week,month,year
    var filter:String {self == .day ? "Daily":rawValue.capitalized+"ly"}
    static func requested(_ text:String)->RateUnit? {
        // An urgency such as "this week" does not request a week-long hire.
        var query=" "+AIService.clean(text)+" "
        for phrase in ["this week","next week","cette semaine","wiki hii","iyi ndwi","ino ndwi"] {
            query=query.replacingOccurrences(of:" "+phrase+" ",with:" ")
        }
        let words=Set(query.split(separator:" "))
        let names:[RateUnit:String]=[
            .hour:"hour hours hourly heure heures saa isaha amasaha",
            .day:"day days daily jour jours siku umusi imisi",
            .week:"week weeks weekly semaine semaines wiki indwi",
            .month:"month months monthly mois mwezi miezi ukwezi amezi",
            .year:"year years yearly an ans annee annees mwaka miaka umwaka imyaka"]
        return allCases.first{!words.isDisjoint(with:names[$0]!.split(separator:" "))}
    }
}

struct ServiceRate:Codable,Equatable,Identifiable {
    var id=UUID().uuidString
    var unit:RateUnit
    var days=1
    var price:Int, tax:Int
    var automatic=false, enabled=true, minimum=1, note=""
    var length:Int {unit == .day ? days:1}
    var package:String {unit == .day && days>1 ? "\(days) days":unit.rawValue}
    var title:String {length>1 ? package:"Per "+unit.rawValue}
    var canMultiply:Bool {unit != .hour && !(unit == .day && days==1)}
    var valid:Bool {
        (1...OrderConfig.maxQuantity).contains(minimum) && (1...OrderConfig.lastDay).contains(length)
        && (0...999999999).contains(price) && (0...10000).contains(tax) && (!automatic || canMultiply)
        && note.count<=140 && line("",start:Days.today*24,count:minimum) != nil
    }
    func label(_ count:Int)->String {
        let n=length*count
        return "\(n) "+unit.rawValue+(n==1 ? "":"s")
    }
    // Slots are local whole hours in the same Bujumbura civil calendar as Orders.
    // End is exclusive, so an adjacent appointment may begin exactly at the end.
    func end(_ start:Int,_ count:Int)->Int? {
        guard start>=0,start<OrderConfig.lastDay*24,(1...OrderConfig.maxQuantity).contains(count),
              (1...OrderConfig.lastDay).contains(length) else{return nil}
        let value:Int
        switch unit {
        case .hour:value=start+count
        case .day:value=start+days*24*count
        case .week:value=start+7*24*count
        case .month,.year:
            guard let date=Days.calendar.date(byAdding:unit == .month ? .month:.year,value:count,to:Days.date(start/24)) else{return nil}
            value=Int(date.timeIntervalSince1970/86400)*24+start%24
        }
        return value>start && value<=OrderConfig.lastDay*24 ? value:nil
    }
    func line(_ name:String,start:Int,count:Int)->BillLine? {
        guard count>=minimum,let end=end(start,count) else{return nil}
        let quantity=automatic ? (end-start)/24:count
        guard quantity>0,price>=0,price<=OrderConfig.maxLine/quantity else{return nil}
        return BillLine(name:name,quantity:quantity,unit:automatic ? "day":package,price:price,discount:0,rate:tax)
    }
    static func money(_ value:Int)->String {Desk().money(value).replacingOccurrences(of:" BIF",with:" FBu")}
    func amount(day:Int=Days.today)->Int {line("",start:day*24,count:minimum)?.total ?? Int.max}
    func display(day:Int=Days.today)->String {
        let amount=amount(day:day)
        guard amount<Int.max else{return "Unavailable"}
        let suffix=minimum==1 ? package:label(minimum)
        return Self.money(amount)+" / "+suffix
    }
    var detail:String {
        var parts=["VAT "+TaxConfig.rateLabel(tax)+" included"]
        if automatic {parts.append(Self.money(price)+" per day before VAT")}
        if minimum>1 {parts.append("Minimum "+label(minimum))}
        if !note.isEmpty {parts.append(note)}
        return parts.joined(separator:" · ")
    }
}

struct RateFilter:Codable {
    var type=0,low="",high=""
    static let names=["All pricing"]+RateUnit.allCases.map{$0.filter}
    var active:Bool {type != 0 || !low.isEmpty || !high.isEmpty}
    var valid:Bool {
        let lo=low.isEmpty ? 0:Int(low) ?? -1,hi=high.isEmpty ? Int.max:Int(high) ?? -1
        return lo>=0 && lo<=hi
    }
    func includes(_ price:Int)->Bool {valid && price >= (Int(low) ?? 0) && price <= (Int(high) ?? Int.max)}
    func matches(_ r:ServiceRate)->Bool {
        (type==0 || RateUnit.allCases.firstIndex(of:r.unit)==type-1) && includes(r.amount())
    }
    func accepts(_ item:Listing)->Bool {
        if !active{return true}
        guard item.service else{return false}
        return item.timed ? item.activeRates.contains(where:matches):type==0 && includes(item.total)
    }
}
extension Listing {
    var timed:Bool {service && !(rates ?? []).isEmpty}
    var activeRates:[ServiceRate] {timed ? (rates ?? []).filter{$0.enabled}:[]}
    var validRates:Bool {
        guard timed else{return true}
        let items=rates ?? []
        return items.allSatisfy{$0.valid} && Set(items.map{$0.package}).count==items.count
    }
    var bookable:Bool {available && (!timed || !activeRates.isEmpty)}
    func cheapest(_ filter:RateFilter=RateFilter())->ServiceRate? {
        activeRates.filter{filter.matches($0)}.min{$0.amount()<$1.amount()}
    }
    func priceLabel(_ filter:RateFilter=RateFilter())->String {
        guard timed else{return ServiceRate.money(total)}
        return cheapest(filter).map{"From "+$0.display()} ?? "No active pricing"
    }
    func suggestedRate(_ text:String,count:Int)->(ServiceRate,Int)? {
        let unit=RateUnit.requested(text)
        let candidates=activeRates.compactMap{r -> (ServiceRate,Int)? in
            if let unit,unit != r.unit{return nil}
            let n=unit==nil ? r.minimum:max(r.minimum,count/r.length)
            if unit != nil && count%r.length != 0{return nil}
            return (r,n)
        }
        return candidates.min{lhs,rhs in
            let x=lhs.0.line(name,start:Days.today*24,count:lhs.1)?.total ?? Int.max
            let y=rhs.0.line(name,start:Days.today*24,count:rhs.1)?.total ?? Int.max
            return x<y
        }
    }
}

extension Trade {
    var units:Int {periods ?? 1}
    var endSlot:Int? {
        guard let slot,service else{return nil}
        if let duration {return duration.end(slot,units)}
        return slot+1
    }
    var interval:Range<Int>? {
        guard let slot,let endSlot,placed != nil,!closed else{return nil}
        return slot..<endSlot
    }
    var periodLabel:String? {duration?.label(units)}
    mutating func reprice() {
        guard ask==nil,let duration,let line=duration.line(title,start:slot ?? Days.today*24,count:units) else{return}
        products=[line]
    }
}
extension Market {
    func blockedHours(_ seller:Int)->[Range<Int>] {
        trades.compactMap{$0.seller==seller ? $0.interval:nil}
    }
}
enum BookingCalendar {
    static func free(_ interval:Range<Int>,provider:Provider,busy:[Range<Int>])->Bool {
        let first=interval.lowerBound/24,last=(interval.upperBound-1)/24
        // Regular hours repeat weekly, even for multi-year bookings.
        guard (first...min(first+6,last)).allSatisfy(provider.open) else{return false}
        return !busy.contains{$0.overlaps(interval)}
    }
    static func slots(_ m:Market,_ o:Trade,offset:Int=0,now:Double=OrderService.now)->[Int] {
        let first=OrderService.day(now)+offset
        let profile=ShopService.provider(m,o.seller,o.shopKey),blocked=m.blockedHours(o.seller)
        let info=ShopService.get(m,o.seller,o.shopKey)
        var available=[Int]()
        for day in first..<(first+OrderConfig.bookingDays) {
            for hour in (Int(info["start"]) ?? 8)..<(Int(info["end"]) ?? 19) {
                let start=day*24+hour
                guard Double(start*3600-7200)>now else{continue}
                var end=start+1
                if let r=o.duration {
                    guard o.units>=r.minimum,let until=r.end(start,o.units),
                          r.line("",start:start,count:o.units) != nil else{continue}
                    end=until
                }
                if o.duration?.unit == .hour && hour+end-start>(Int(info["end"]) ?? 19){continue}
                if free(start..<end,provider:profile,busy:blocked){available.append(start)}
            }
        }
        return available
    }
    static func dayState(_ day:Int,_ intervals:[Range<Int>])->Int {
        let range=day*24..<(day+1)*24
        guard intervals.contains(where:{$0.overlaps(range)}) else{return 0}
        return OrderConfig.hours.allSatisfy{h in intervals.contains{$0.contains(day*24+h)}} ? 2:1
    }
}

struct RateDraft:Codable,Identifiable {
    let id:String
    var unit:RateUnit,days:String,price:String,percent:String,minimum:String,note:String
    var enabled:Bool,automatic:Bool
    init(_ r:ServiceRate) {
        id=r.id;unit=r.unit;days=String(r.days);price=r.price==0 ? "":String(r.price)
        percent=String(TaxConfig.rateLabel(r.tax).dropLast())
        minimum=r.minimum==1 ? "":String(r.minimum);note=r.note
        enabled=r.enabled;automatic=r.automatic
    }
    var supportsAuto:Bool {unit != .hour && (unit != .day || (Int(days) ?? 0)>1)}
    var value:ServiceRate? {
        let length=unit == .day ? Int(days) ?? 0:1
        guard let p=Int(price),let rate=Listing.parseRate(percent) else{return nil}
        let r=ServiceRate(id:id,unit:unit,days:length,price:p,tax:rate,automatic:automatic && supportsAuto,enabled:enabled,minimum:minimum.isEmpty ? 1:Int(minimum) ?? 0,note:note)
        return r.valid ? r:nil
    }
    func problem(_ listing:Listing)->String? {
        guard let r=value else{return "Check the duration, whole FBu price, VAT (0–100%), minimum and note (140 characters)."}
        if (listing.rates ?? []).contains(where:{$0.id != id && $0.package==r.package}) {return "This duration already exists. Edit the existing price."}
        return nil
    }
}
extension Listing {
    mutating func put(_ r:ServiceRate) {
        var options=rates ?? []
        if let index=options.firstIndex(where:{$0.id==r.id}) {options[index]=r}
        else{options.append(r)}
        rates=options
    }
    mutating func syncBasePrice(){
        guard timed,let option=cheapest() ?? rates?.first else{return}
        price=option.price;rate=option.tax;unit=option.package;discount=0
    }
}
