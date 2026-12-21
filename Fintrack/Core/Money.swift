import Foundation

/// Money is always whole paise (₹150.50 == 15050). Never `Double`.
typealias Paise = Int

enum Money {
    /// Indian grouping: 12345650 → "₹1,23,456.50". Whole rupees drop the decimals.
    nonisolated static func format(_ paise: Paise, sign: SignStyle = .none, symbol: Bool = true,
                                   alwaysDecimals: Bool = false) -> String {
        let negative = paise < 0
        let value = paise.magnitude
        let rupees = value / 100
        let fraction = value % 100

        var body = group(rupees)
        if fraction != 0 || alwaysDecimals {
            body += "." + (fraction < 10 ? "0" : "") + String(fraction)
        }
        if symbol { body = "₹" + body }

        switch sign {
        case .none: return negative ? "−" + body : body
        case .always: return (negative ? "−" : "+") + body
        case .negative: return "−" + body
        }
    }

    /// Short form for charts and chips: ₹1.2L, ₹45.3K, ₹950.
    nonisolated static func compact(_ paise: Paise) -> String {
        let rupees = Double(paise) / 100
        let magnitude = abs(rupees)
        let sign = rupees < 0 ? "−" : ""
        func trim(_ v: Double) -> String {
            let s = String(format: "%.1f", v)
            return s.hasSuffix(".0") ? String(s.dropLast(2)) : s
        }
        if magnitude >= 1_00_00_000 { return "\(sign)₹\(trim(magnitude / 1_00_00_000))Cr" }
        if magnitude >= 1_00_000 { return "\(sign)₹\(trim(magnitude / 1_00_000))L" }
        if magnitude >= 1_000 { return "\(sign)₹\(trim(magnitude / 1_000))K" }
        return "\(sign)₹\(Int(magnitude.rounded()))"
    }

    enum SignStyle: Sendable { case none, always, negative }

    /// 1234567 → "12,34,567"
    nonisolated static func group(_ n: UInt) -> String {
        let digits = String(n)
        guard digits.count > 3 else { return digits }
        let last3 = digits.suffix(3)
        var head = String(digits.dropLast(3))
        var parts: [String] = []
        while head.count > 2 {
            parts.insert(String(head.suffix(2)), at: 0)
            head = String(head.dropLast(2))
        }
        if !head.isEmpty { parts.insert(head, at: 0) }
        return parts.joined(separator: ",") + "," + last3
    }
}
