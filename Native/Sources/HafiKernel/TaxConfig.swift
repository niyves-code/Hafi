// Rates are integer basis points. Unknown country defaults remain unset.
public enum TaxConfig {
    public struct Country {
        public let currency: String, symbol: String, vat: Int?, system: String
    }
    public static let countries = [
        "BI": Country(currency: "BIF", symbol: "FBu", vat: 1800, system: "OBR EBMS"),
        "RW": Country(currency: "RWF", symbol: "RWF", vat: nil, system: "EBM"),
        "UG": Country(currency: "UGX", symbol: "UGX", vat: nil, system: "EFRIS"),
        "KE": Country(currency: "KES", symbol: "KES", vat: nil, system: "eTIMS"),
        "TZ": Country(currency: "TZS", symbol: "TZS", vat: nil, system: "VFD"),
    ]
    public static let active = "BI"
    public static var country: Country { countries[active]! }
    public static var defaultVAT: Int { country.vat ?? 0 }
    public static func tax(_ amount: Int, _ rate: Int) -> Int { (amount * rate + 5000) / 10000 }
    public static func includedTax(_ total: Int, _ rate: Int) -> Int {
        let denominator = 10000 + rate
        return (total * rate + denominator / 2) / denominator
    }
    public static func rateLabel(_ rate: Int) -> String {
        (rate % 100 == 0 ? String(rate / 100) : String(Double(rate) / 100)) + "%"
    }
}
