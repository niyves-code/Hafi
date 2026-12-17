import Foundation
import HafiKernel

struct AccountInfo:Codable,Equatable {
    var phone="",email="",area="",joined=Days.today
    var verified=false,language=0,theme=0,alerts=[true,true,true,true,false]
    var banner:Attachment?
    var deleteOn:Int?,reason="",sessionGeneration=0
    var reports=[String]()
}
extension Member {
    var account:AccountInfo {
        get {
            if let details {return details}
            var a=AccountInfo()
            a.area=profile.area;a.joined=profile.opened ?? Days.today
            if identity.contains("@"){a.email=identity}
            else if Market.phoneOK(identity){a.phone=identity;a.verified=true}
            a.language=desk.english ? 0:1
            return a
        }
        set {details=newValue}
    }
    var active:Bool {account.deleteOn==nil && erased != true}
}

// Only platform-derived verifiers cross this boundary. OTP and session revocation
// are local simulations and must be replaced by server challenges before launch.
enum AccountService {
    static func lookup(_ m:Market,_ login:String)->Int? {
        let key=Market.identity(login)
        guard !key.isEmpty else{return nil}
        return m.members.firstIndex{u in
            u.erased != true && !u.verifier.isEmpty && (u.account.phone==key || u.account.email==key)
        }
    }
    static func login(_ m:inout Market,_ id:String,_ proof:String)->Bool {
        guard !proof.isEmpty,let i=lookup(m,id),m.members[i].verifier==proof,
              (m.members[i].account.deleteOn ?? Int.max)>Days.today else{return false}
        m.current=i;m.desk.page="ask";m.desk.warning=""
        return true
    }
    static func setPhone(_ m:inout Market,_ raw:String,otp:String)->String? {
        let number=Market.identity(raw)
        guard Market.phoneOK(number) else{return "Enter a valid phone number."}
        guard otp==Market.otp else{return "Incorrect verification code."}
        if let id=lookup(m,number),id != m.current{return "Number already registered."}
        m.me.account.phone=number;m.me.account.verified=true
        return nil
    }
    static func setEmail(_ m:inout Market,_ raw:String)->String? {
        let email=raw.trimmingCharacters(in:.whitespacesAndNewlines).lowercased()
        guard !email.isEmpty || m.me.account.verified else{return "Verify your phone before removing your only sign-in method."}
        if !email.isEmpty {
            let parts=email.split(separator:"@",omittingEmptySubsequences:false)
            guard parts.count==2,!parts[0].isEmpty,parts[1].contains("."),!email.contains(" ") else{return "Enter a valid email."}
            if let id=lookup(m,email),id != m.current{return "Email already registered."}
        }
        m.me.account.email=email
        return nil
    }
    static func rules(_ value:String,old:String)->[Bool] {
        [value.count>=ProfileConfig.minimumPassword,
         value.filter{$0.isLetter}.count>=ProfileConfig.minimumLetters,
         value.filter{$0.isNumber}.count>=ProfileConfig.minimumNumbers,
         !ProfileConfig.requireDifferentPassword || (!value.isEmpty && value != old)]
    }
    static func change(_ m:inout Market,current:String,new:String,confirm:String,valid:Bool,resetOTP:String?=nil)->String? {
        if let resetOTP {
            guard m.me.account.verified,resetOTP==Market.otp else{return "Verify your registered phone with the correct code."}
        }else if current.isEmpty || current != m.me.verifier{return "Current password is incorrect."}
        guard valid,!new.isEmpty else{return "Meet all the password rules."}
        guard new==confirm else{return "New passwords don't match."}
        guard !ProfileConfig.requireDifferentPassword || m.me.verifier != new else{return "Choose a different password."}
        m.me.verifier=new;m.me.account.sessionGeneration+=1
        return nil
    }
    static func blockers(_ m:Market)->[(String,String)] {
        let user=m.current
        let orders=m.trades.filter{($0.buyer==user || $0.seller==user || $0.rider==user) && !$0.closed}
        var result=[(String,String)]()
        for role in ["buyer","seller","rider"] {
            let related=orders.filter{role=="buyer" ? $0.buyer==user:role=="seller" ? $0.seller==user:$0.rider==user}
            let suffix=" · "+role.capitalized
            if related.contains(where:{$0.completed==nil && !$0.problem}){result.append(("Active orders"+suffix,role))}
            if related.contains(where:{[.held,.disputed].contains($0.payment.state)}){result.append(("Payment in escrow"+suffix,role))}
            if related.contains(where:{$0.problem}){result.append(("Return or dispute"+suffix,role))}
        }
        for shop in WalletService.shops(m){
            let b=WalletService.balance(m,shop:shop.id)
            if b.available != 0{result.append((shop.name+" · Balance "+WalletService.money(b.available),"wallet"))}
            if b.owed>0{result.append((shop.name+" · Commission owed "+WalletService.money(b.owed),"wallet"))}
        }
        return result
    }
    static func deactivate(_ m:inout Market,word:String,proof:String,otp:String,reason:String,today:Int=Days.today)->String? {
        guard m.me.active,blockers(m).isEmpty else{return "Resolve your outstanding activity first."}
        guard word=="DELETE" else{return "Type DELETE exactly."}
        guard (!proof.isEmpty && proof==m.me.verifier) || (m.me.account.verified && otp==Market.otp) else{return "Check your password or phone verification code."}
        m.me.account.deleteOn=today+ProfileConfig.graceDays
        m.me.account.reason=reason;m.me.account.sessionGeneration+=1
        return nil
    }
    static func restore(_ m:inout Market,today:Int=Days.today)->Bool {
        guard let deadline=m.me.account.deleteOn,today<deadline else{return false}
        m.me.account.deleteOn=nil;m.me.account.reason=""
        return true
    }
    // Keep stable indices for financial references. A tombstone has no credentials.
    @discardableResult static func purge(_ m:inout Market,today:Int=Days.today)->[String] {
        let expired=m.members.indices.filter{(m.members[$0].details?.deleteOn ?? Int.max)<=today}
        guard !expired.isEmpty else{return []}
        let media=MediaService.files(m)
        for id in expired {
            let deleted=Member(identity:"",verifier:"",first:"Deleted",middle:"",last:"account",profile:Provider(name:"Closed shop",area:"",days:[]),erased:true)
            let party=BillingParty(deleted)
            m.members[id]=deleted
            for i in m.members.indices {
                m.members[i].blocked?.remove(id);m.members[i].reported?.remove(id)
                m.members[i].favorites?.remove(id);m.members[i].bookmarks?.remove(id)
                m.members[i].desk.orders.removeAll{$0.direct==id}
                for j in m.members[i].desk.orders.indices {
                    var ask=m.members[i].desk.orders[j]
                    let kept=ask.quotes.indices.filter{ask.quotes[$0].seller != id}
                    if let chosen=ask.chosen {
                        ask.chosen=kept.firstIndex(of:chosen)
                        if ask.chosen==nil {ask.collected=false}
                    }
                    ask.quotes=kept.map{ask.quotes[$0]};m.members[i].desk.orders[j]=ask
                }
                if m.members[i].desk.savedDraft?.target==id {m.members[i].desk.savedDraft=nil}
            }
            m.basket.removeAll{$0.seller==id || $0.buyer==id}
            m.documents.removeAll{($0.seller==id || $0.buyer==id) && $0.issued==nil}
            for i in m.documents.indices {
                if m.documents[i].buyer==id {m.documents[i].customer=party}
                if m.documents[i].seller==id {m.documents[i].vendor=party;m.documents[i].terms=""}
            }
            for i in m.records.indices where m.records[i].buyer==id || m.records[i].seller==id {
                m.records[i].review=nil
                if m.records[i].seller==id {m.records[i].provider=party.shop;m.records[i].area=""}
            }
            for i in m.trades.indices where m.trades[i].party(id) {
                m.trades[i].address="";m.trades[i].pickup="";m.trades[i].photos=[]
                m.trades[i].reason="";m.trades[i].decision=""
            }
            m.orderNotices.removeAll{$0.user==id}
        }
        return Array(media.subtracting(MediaService.files(m)))
    }
}

enum MediaService {
    static let ratio=3.0
    // Only locally generated file names qualify for cleanup. Never interpret user text as paths.
    static func files(_ m:Market)->Set<String> {
        var found=Set<String>()
        func collect(_ file:String?){
            guard let file,file.hasSuffix(".jpg") || file.hasSuffix(".m4a"),
                  UUID(uuidString:String(file.dropLast(4))) != nil else{return}
            found.insert(file)
        }
        for u in m.members {
            collect(u.profile.avatar?.file);collect(u.account.banner?.file)
            for (_,shop) in u.shops ?? [:]{collect(shop.logo?.file);collect(shop.banner?.file)}
            for item in u.profile.listings {collect(item.photo?.file)}
            for photo in u.desk.draft.photos{collect(photo.file)}
            for r in u.desk.orders {
                for photo in r.photos ?? []{collect(photo.file)}
                for q in r.quotes {
                    for message in q.messages ?? []{collect(message.photo?.file);collect(message.audio)}
                }
            }
        }
        for record in m.records{collect(record.review?.photo?.file)}
        for order in m.trades{for photo in order.photos{collect(photo.file)}}
        return found
    }
    static func image(_ m:Market,_ kind:String)->Attachment? {
        kind=="picture" ? m.shop.avatar:m.me.account.banner
    }
    static func set(_ m:inout Market,_ kind:String,_ value:Attachment?){
        if kind=="picture"{m.shop.avatar=value}
        if kind=="banner"{m.me.account.banner=value}
    }
}
