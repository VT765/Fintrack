/// An exact amount of Indian money, stored as whole paise (₹1 = 100 paise).
///
/// All arithmetic is integer arithmetic, so totals never drift the way
/// floating-point rupees do. Convert to text only at the edge, with
/// `formatted(_:)`.
public struct Paise: Hashable, Comparable, Sendable, Codable {
    public var value: Int

    public init(_ value: Int) {
        self.value = value
    }

    /// Whole rupees, e.g. `Paise(rupees: 150)` is ₹150.00.
    public init(rupees: Int) {
        self.value = rupees * 100
    }

    public static let zero = Paise(0)

    public var isZero: Bool { value == 0 }
    public var isNegative: Bool { value < 0 }
    public var magnitude: Paise { Paise(abs(value)) }

    /// Whole-rupee part, rounded toward zero.
    public var rupeePart: Int { value / 100 }
    /// Paise part (0...99), always non-negative.
    public var paisePart: Int { abs(value % 100) }

    public static func < (lhs: Paise, rhs: Paise) -> Bool { lhs.value < rhs.value }
    public static func + (lhs: Paise, rhs: Paise) -> Paise { Paise(lhs.value + rhs.value) }
    public static func - (lhs: Paise, rhs: Paise) -> Paise { Paise(lhs.value - rhs.value) }
    public static prefix func - (amount: Paise) -> Paise { Paise(-amount.value) }
    public static func += (lhs: inout Paise, rhs: Paise) { lhs.value += rhs.value }
    public static func -= (lhs: inout Paise, rhs: Paise) { lhs.value -= rhs.value }
}

extension Paise: ExpressibleByIntegerLiteral {
    /// An integer literal is read as paise: `let fee: Paise = 15050` is ₹150.50.
    public init(integerLiteral value: Int) {
        self.value = value
    }
}

extension Sequence where Element == Paise {
    public func sum() -> Paise { reduce(.zero, +) }
}
