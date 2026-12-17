import Foundation

// Store civil days as integer day numbers on the Bujumbura calendar (UTC+2).
public enum Days {
    public static let names = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]
    public static let months = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    public static let filters = ["Weekly", "Monthly", "3 Months", "6 Months", "Yearly"]
    public static var today: Int { Int((Clock.now + 7200) / 86400) }
    public static var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(secondsFromGMT: 0)!
        return c
    }
    public static func date(_ d: Int) -> Date { Date(timeIntervalSince1970: Double(d) * 86400) }
    public static func day(_ y: Int, _ m: Int, _ d: Int) -> Int {
        Int(calendar.date(from: DateComponents(year: y, month: m, day: d))!.timeIntervalSince1970 / 86400)
    }
    public static func parts(_ d: Int) -> (year: Int, month: Int, day: Int) {
        let c = calendar.dateComponents([.year, .month, .day], from: date(d))
        return (c.year!, c.month!, c.day!)
    }
    public static func start(_ d: Int, _ offset: Int = 0) -> Int {
        let c = parts(d)
        return day(c.year, c.month + offset, 1)
    }
    public static func weekday(_ d: Int) -> Int { ((d + 3) % 7 + 7) % 7 }
    public static func text(_ d: Int, monthOnly: Bool = false) -> String {
        let c = parts(d)
        return (monthOnly ? "" : "\(c.day) ") + months[c.month - 1] + " \(c.year)"
    }
    public static func period(_ index: Int, until d: Int) -> ClosedRange<Int> {
        let first: Int
        switch index {
        case 0: first = d - weekday(d)
        case 1: first = start(d)
        case 2: first = start(d, -2)
        case 3: first = start(d, -5)
        default: first = day(parts(d).year, 1, 1)
        }
        return first...d
    }
}
