// Rates are integer basis points. Unknown country defaults remain unset.
enum TaxConfig {
    struct Country {
        let currency:String, symbol:String, vat:Int?, system:String
    }
    static let countries=[
        "BI":Country(currency:"BIF",symbol:"FBu",vat:1800,system:"OBR EBMS"),
        "RW":Country(currency:"RWF",symbol:"RWF",vat:nil,system:"EBM"),
        "UG":Country(currency:"UGX",symbol:"UGX",vat:nil,system:"EFRIS"),
        "KE":Country(currency:"KES",symbol:"KES",vat:nil,system:"eTIMS"),
        "TZ":Country(currency:"TZS",symbol:"TZS",vat:nil,system:"VFD")
    ]
    static let active="BI"
    static var country:Country { countries[active]! }
    static var defaultVAT:Int {country.vat ?? 0}
    static func tax(_ amount:Int,_ rate:Int)->Int {(amount*rate+5000)/10000}
    static func includedTax(_ total:Int,_ rate:Int)->Int {
        let denominator=10000+rate
        return (total*rate+denominator/2)/denominator
    }
    static func rateLabel(_ rate:Int)->String {
        (rate%100==0 ? String(rate/100):String(Double(rate)/100))+"%"
    }
}
