enum OrderConfig {
    static let releaseHours=48, acceptanceHours=2, returnDays=3
    static let platformBasisPoints=0
    static let initialStock=20, maxQuantity=9999
    static let lastDay=Days.day(9999,12,31)
    static let maxLine=9999999999999
    static let bookingDays=14, hours=Array(8...18)
    static let reminderSteps:[OrderStage]=[.paid,.transit,.delivered]
    static var acceptance:Double {Double(acceptanceHours)*3600}
    static var release:Double {Double(releaseHours)*3600}
    static var returns:Double {Double(returnDays)*86400}
}
