import Foundation

// Wall-clock seconds since 1970. Tests fix it by interposing the system clock.
public enum Clock {
    public static var now: Double { Date().timeIntervalSince1970 }
}

// Whole Burundian francs, grouped by thousands with spaces: 7000 -> "7 000 BIF".
public enum BIF {
    public static func format(_ total: Int) -> String {
        let digits = String(total)
        return digits.enumerated().map { i, c in
            (i > 0 && (digits.count - i) % 3 == 0 ? " " : "") + String(c)
        }.joined() + " BIF"
    }
}

// A member account number. It encodes as a plain number, so stored JSON keeps its shape.
public struct MemberID: Hashable, Comparable, Codable, Sendable, CustomStringConvertible,
    ExpressibleByIntegerLiteral
{
    public let rawValue: Int
    public init(_ rawValue: Int) { self.rawValue = rawValue }
    public init(integerLiteral value: Int) { rawValue = value }
    public init(from decoder: Decoder) throws { rawValue = try decoder.singleValueContainer().decode(Int.self) }
    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
    public var description: String { String(rawValue) }
    public static func < (a: MemberID, b: MemberID) -> Bool { a.rawValue < b.rawValue }
}

// A stored picture, recording or document, with a text hint and an optional catalogue item key.
public struct Attachment: Codable, Equatable {
    public var file: String, hint: String
    public var itemKey: String?
    public init(file: String, hint: String, itemKey: String? = nil) {
        self.file = file
        self.hint = hint
        self.itemKey = itemKey
    }
}
