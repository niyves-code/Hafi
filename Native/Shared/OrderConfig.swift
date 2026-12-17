import HafiKernel

enum OrderConfig {
    static let releaseHours=48, acceptanceHours=2, returnDays=3
    // Preview values only. Monetary values are whole BIF. Rates are basis points.
    static let commissionBasisPoints=500
    static let categoryCommission:[String:Int]=[:]
    static let cashDebtLimit=10000,minimumWithdrawal=2000,debtReminderPercent=80
    static let initialStock=20, maxQuantity=9999
    // Days without a stock movement or confirmation before asking a seller to check a stocked listing.
    static let staleStockDays = 7
    static let lastDay=Days.day(9999,12,31)
    static let maxLine=9999999999999
    static let bookingDays=14, hours=Array(8...18)
    static let reminderSteps:[OrderStage]=[.paid,.transit,.delivered]
    static var acceptance:Double {Double(acceptanceHours)*3600}
    static var release:Double {Double(releaseHours)*3600}
    static var returns:Double {Double(returnDays)*86400}
    static var staleStock: Double { Double(staleStockDays) * 86400 }
}
