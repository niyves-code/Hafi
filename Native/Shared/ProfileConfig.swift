import HafiKernel

enum ProfileConfig {
    static let graceDays=30
    static let minimumPassword=8,minimumLetters=1,minimumNumbers=1
    static let requireDifferentPassword=true
    static let required=["Name","Category","Logo","Phone","Location","Working day","Payout"]
    static let languages=["English","Français","Kiswahili","Kirundi"]
    static let themes=["System","Light","Dark"]
    static let notifications=["Orders","Chat messages","Requests / Asks","Payments and payouts","Promotions"]
    static let reasons=["Prefer not to say","No longer using Hafi","Privacy","Service issue","Other"]
    static let permissions=["Location","Microphone","Camera","Photos"]
    static let deletionPrompt="This will deactivate your account now and permanently delete it after \(graceDays) days. Continue?"
}
