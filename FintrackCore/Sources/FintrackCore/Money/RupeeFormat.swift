/// Indian-style rupee text: ₹1,88,195.53 (lakh/crore grouping).
///
/// Written by hand rather than with a locale formatter so the output is the
/// same on every device, OS version and region setting.
public enum RupeeFormat: Sendable {
    /// How the paise part is shown.
    public enum Decimals: Sendable {
        /// Show paise only when non-zero: ₹150, ₹150.50.
        case auto
        /// Always show two digits: ₹150.00.
        case always
        /// Never show paise (rounded half away from zero): ₹151.
        case never
    }

    public static func string(
        _ amount: Paise,
        decimals: Decimals = .auto,
        symbol: Bool = true,
        plusSign: Bool = false
    ) -> String {
        var value = amount.value
        if decimals == .never {
            // Round to whole rupees, half away from zero.
            let rounded = (abs(value) + 50) / 100 * 100
            value = value < 0 ? -rounded : rounded
        }

        let negative = value < 0
        let magnitude = abs(value)
        let rupees = magnitude / 100
        let paise = magnitude % 100

        var text = grouped(rupees)
        switch decimals {
        case .always:
            text += "." + twoDigits(paise)
        case .auto where paise != 0:
            text += "." + twoDigits(paise)
        case .auto, .never:
            break
        }

        if symbol { text = "₹" + text }
        if negative {
            text = "-" + text
        } else if plusSign && magnitude != 0 {
            text = "+" + text
        }
        return text
    }

    /// 18819553 → "1,88,19,553": last three digits, then pairs.
    static func grouped(_ number: Int) -> String {
        let digits = String(number)
        guard digits.count > 3 else { return digits }

        let lastThree = digits.suffix(3)
        var head = Array(digits.dropLast(3))
        var groups: [String] = []
        while head.count > 2 {
            groups.insert(String(head.suffix(2)), at: 0)
            head.removeLast(2)
        }
        if !head.isEmpty { groups.insert(String(head), at: 0) }
        return (groups + [String(lastThree)]).joined(separator: ",")
    }

    private static func twoDigits(_ n: Int) -> String {
        n < 10 ? "0\(n)" : "\(n)"
    }
}

extension Paise {
    /// Shorthand for `RupeeFormat.string(self, decimals:)`.
    public func formatted(_ decimals: RupeeFormat.Decimals = .auto) -> String {
        RupeeFormat.string(self, decimals: decimals)
    }
}
