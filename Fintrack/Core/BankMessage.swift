import Foundation

/// A payment read from a bank SMS or notification, waiting for the user to
/// review it on the Add screen (bell). iOS doesn't let apps read messages, so
/// the text arrives through a Shortcuts automation ("When I get a message…
/// → Review Bank Message in Fintrack") or by pasting it.
nonisolated struct BankMessage: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var receivedAt: Date
    /// The whole message, kept so the card can show it.
    var text: String
    var amount: Int            // paise
    var isCredit: Bool
    /// Who was paid, or who paid you ("Swiggy", "Rahul"), when the message says.
    var party: String?
    /// The bank the message names ("HDFC", "Bank of Baroda").
    var bank: String?
    /// Last digits of the account or card ("1234").
    var accountDigits: String?
}

/// Reads Indian bank messages: "Rs.500.00 debited from A/c XX1234 … to VPA
/// swiggy@icici", "INR 1,200 spent on HDFC Bank Card XX5678 at AMAZON",
/// "Your a/c XX1234 is credited with Rs 25,000 … from PAPA".
nonisolated enum BankMessageParser {
    static func parse(_ raw: String, receivedAt: Date = .now) -> BankMessage? {
        let text = raw.replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        let lower = text.lowercased()
        guard !text.isEmpty, !isNotAPayment(lower) else { return nil }
        guard let amount = amount(in: text), amount > 0, amount < 1_000_000_000 else { return nil }
        guard let isCredit = direction(lower) else { return nil }
        return BankMessage(receivedAt: receivedAt, text: text, amount: amount, isCredit: isCredit,
                           party: party(in: text, isCredit: isCredit), bank: bank(in: lower),
                           accountDigits: digits(in: text))
    }

    /// OTPs, payment requests, reminders and offers mention amounts but aren't payments.
    private static func isNotAPayment(_ lower: String) -> Bool {
        let skip = ["otp", "one time password", "verification code", "has requested", "requested money",
                    "will be debited", "is due", "due on", "due date", "minimum amount", "pre-approved",
                    "offer", "eligible", "emi of", "reminder"]
        return skip.contains { lower.contains($0) }
    }

    /// The first rupee amount: "Rs.500", "Rs 1,200.50", "INR 75", "₹ 99".
    static func amount(in text: String) -> Int? {
        let pattern = #"(?:rs\.?|inr|₹)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)"#
        guard let m = firstMatch(pattern, in: text) else { return nil }
        let digits = m.replacingOccurrences(of: ",", with: "")
        guard let d = Decimal(string: digits) else { return nil }
        return NSDecimalNumber(decimal: d * 100).rounding(accordingToBehavior: nil).intValue
    }

    /// Debit or credit, by whichever word comes first ("debited … credited to
    /// beneficiary" is a debit). Nil when the message says neither.
    static func direction(_ message: String) -> Bool? {
        // "Credit Card" names a card, not money coming in.
        let lower = message.replacingOccurrences(of: "credit card", with: "card")
        let debit = ["debited", "debit", "spent", "sent", "paid", "withdrawn", "withdrawal", "purchase", "used for", "txn of", "transferred to"]
        let credit = ["credited", "credit", "received", "deposited", "refund", "reversed", "added to"]
        func first(_ words: [String]) -> String.Index? {
            words.compactMap { w in lower.range(of: w).map(\.lowerBound) }.min()
        }
        switch (first(debit), first(credit)) {
        case let (d?, c?): return c < d
        case (_?, nil): return false
        case (nil, _?): return true
        default: return nil
        }
    }

    /// The other side: a VPA name, "to X", "at X" for payments; "from X", "by X" for credits.
    static func party(in text: String, isCredit: Bool) -> String? {
        if let vpa = firstMatch(#"(?:vpa|upi id|upi)[:\s]+([a-z0-9._-]+)@[a-z]+"#, in: text) {
            return tidy(vpa)
        }
        let words = isCredit ? "from|by" : "to|at|towards|for"
        let stop = #"(?=\s+on\b|\s+ref\b|\s+upi\b|\s+avl\b|\s+avbl\b|\s+not you|\s+info\b|\s+via\b|\s+using\b|\s+txn\b|\s*\(|\s*[.,;:]\s|\s*-\s|$)"#
        // "by NEFT from VISHAL", "used for Rs 799 at NETFLIX": skip words that
        // aren't a name and take the first one that is.
        let notAName = ["a/c", "ac ", "acct", "account", "your", "you", "card", "the ", "neft", "imps", "rtgs",
                        "upi", "beneficiary", "bank", "rs", "inr", "transaction", "txn", "payment"]
        // A lookahead, so every keyword gets its own (overlapping) try.
        let pattern = #"\b(?=(?:"# + words + #")\s+([A-Za-z][A-Za-z0-9&'. ]{1,40}?)"# + stop + ")"
        for name in allMatches(pattern, in: text) {
            let low = name.lowercased()
            if notAName.contains(where: { low.hasPrefix($0) }) { continue }
            return tidy(name)
        }
        return nil
    }

    /// The bank the message names, as Fintrack's bank list writes it.
    static func bank(in lower: String) -> String? {
        let banks: [(String, String)] = [
            ("bank of baroda", "Bank of Baroda"), ("bob", "Bank of Baroda"), ("hdfc", "HDFC"), ("icici", "ICICI"),
            ("sbi", "SBI"), ("state bank", "SBI"), ("axis", "Axis"), ("kotak", "Kotak"), ("pnb", "PNB"),
            ("punjab national", "PNB"), ("yes bank", "Yes Bank"), ("idfc", "IDFC First"), ("indusind", "IndusInd"),
            ("canara", "Canara"), ("union bank", "Union Bank"),
        ]
        return banks.first { key, _ in
            lower.range(of: #"\b"# + NSRegularExpression.escapedPattern(for: key) + #"\b"#, options: .regularExpression) != nil
        }?.1
    }

    /// "A/c XX1234", "Card XX5678", "a/c *1234" → "1234".
    static func digits(in text: String) -> String? {
        firstMatch(#"(?:a/c|acct|account|card|a/c no\.?)[^0-9]{0,14}([0-9]{2,6})\b"#, in: text)
    }

    private static func tidy(_ s: String) -> String {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: ".-")))
        // "SWIGGY" → "Swiggy", "swiggy.order" → "Swiggy Order"; keep mixed case as written.
        let spaced = t.replacingOccurrences(of: ".", with: " ").replacingOccurrences(of: "_", with: " ")
        return spaced == spaced.uppercased() || spaced == spaced.lowercased() ? spaced.capitalized : spaced
    }

    private static func allMatches(_ pattern: String, in text: String) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return [] }
        return re.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { m in
            m.numberOfRanges > 1 ? Range(m.range(at: 1), in: text).map { String(text[$0]) } : nil
        }
    }

    private static func firstMatch(_ pattern: String, in text: String) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              m.numberOfRanges > 1, let r = Range(m.range(at: 1), in: text) else { return nil }
        return String(text[r])
    }
}
