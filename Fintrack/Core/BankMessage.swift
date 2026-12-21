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
    /// The bank's reference ("UPI Ref 512345678901"), used to spot repeats.
    var reference: String?

    /// What identifies this payment: its reference, else its text.
    var key: String { reference.map { "ref:" + $0 } ?? "text:" + text }
}

/// What the reader made of a message: a payment, or why it was ignored.
nonisolated enum BankRead: Sendable {
    case payment(BankMessage)
    case ignored(String)
}

/// Reads Indian bank messages: "Rs.500.00 debited from A/c XX1234 … to VPA
/// swiggy@icici", "INR 1,200 spent on HDFC Bank Card XX5678 at AMAZON",
/// "Your a/c XX1234 is credited with Rs 25,000 … from PAPA".
nonisolated enum BankMessageParser {
    static func parse(_ raw: String, receivedAt: Date = .now) -> BankMessage? {
        if case .payment(let m) = read(raw, receivedAt: receivedAt) { return m }
        return nil
    }

    /// Reads a bank SMS or email. Only money that already moved counts.
    static func read(_ raw: String, receivedAt: Date = .now) -> BankRead {
        let text = clean(raw)
        let lower = text.lowercased()
        guard !text.isEmpty else { return .ignored("Empty message") }
        if let reason = notAPayment(lower) { return .ignored(reason) }
        guard let isCredit = direction(lower) else {
            return .ignored(isBalanceAlert(lower) ? "Balance alert" : "No debit or credit in it")
        }
        guard let amount = amount(in: text), amount > 0, amount < 1_000_000_000 else {
            return .ignored("No amount in it")
        }
        let digits = digits(in: text)
        let reference = reference(in: text)
        // A real bank alert names the account or card, or carries a reference.
        guard digits != nil || reference != nil else {
            return .ignored("No account digits or reference, so it may not be a bank alert")
        }
        return .payment(BankMessage(receivedAt: receivedAt, text: text, amount: amount, isCredit: isCredit,
                                    party: party(in: text, isCredit: isCredit), bank: bank(in: lower),
                                    accountDigits: digits, reference: reference))
    }

    /// One line of plain text: HTML tags, entities and extra spaces removed (emails).
    static func clean(_ raw: String) -> String {
        var t = raw.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
        for (entity, char) in [("&nbsp;", " "), ("&amp;", "&"), ("&#8377;", "₹"), ("&lt;", "<"), ("&gt;", ">")] {
            t = t.replacingOccurrences(of: entity, with: char)
        }
        t = t.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        return t.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Messages that mention money but aren't a payment that happened, with why.
    private static func notAPayment(_ lower: String) -> String? {
        let rules: [(String, [String])] = [
            ("OTP or verification code", ["otp", "one time password", "verification code"]),
            ("Payment request", ["has requested", "requested money", "requesting", "collect request"]),
            ("Failed or declined payment", ["failed", "declined", "unsuccessful", "could not be processed",
                                            "not processed", "was not completed", "insufficient"]),
            ("Upcoming mandate or bill reminder", ["will be debited", "will be deducted", "is due", "due on", "due date",
                                                   "minimum amount", "reminder", "upcoming", "mandate created",
                                                   "mandate registered", "mandate set", "scheduled for", "emi of"]),
            ("Offer", ["offer", "pre-approved", "eligible", "cashback up to"]),
        ]
        return rules.first { _, words in words.contains { lower.contains($0) } }?.0
    }

    private static func isBalanceAlert(_ lower: String) -> Bool {
        ["balance", "bal is", "avl bal", "avbl bal"].contains { lower.contains($0) }
    }

    /// The first rupee amount that isn't a balance or limit: "Rs.500", "INR 1,200.50", "₹ 99".
    static func amount(in text: String) -> Int? {
        let pattern = #"(?:rs\.?|inr|₹)\s*([0-9][0-9,]*(?:\.[0-9]{1,2})?)"#
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        for m in re.matches(in: text, range: NSRange(text.startIndex..., in: text)) {
            guard let whole = Range(m.range, in: text), let r = Range(m.range(at: 1), in: text) else { continue }
            let back = min(22, text.distance(from: text.startIndex, to: whole.lowerBound))
            let before = text[text.index(whole.lowerBound, offsetBy: -back)..<whole.lowerBound].lowercased()
            if ["bal", "lmt", "limit"].contains(where: { before.contains($0) }) { continue }
            let digits = text[r].replacingOccurrences(of: ",", with: "")
            guard let d = Decimal(string: digits) else { continue }
            return NSDecimalNumber(decimal: d * 100).rounding(accordingToBehavior: nil).intValue
        }
        return nil
    }

    /// "UPI Ref No 512345678901", "Ref 4345…", "UTR: HDFCN52…", "Txn ID 98…".
    static func reference(in text: String) -> String? {
        let pattern = #"\b(?:ref(?:erence)?\.?\s*(?:no|number|id)?|rrn|utr|txn\s*(?:id|no)|transaction\s*(?:id|no|number))[\s.:#-]*(?:no\.?)?[\s.:#-]*(?:is\s+)?([A-Z0-9]{6,24})"#
        return allMatches(pattern, in: text).first { $0.contains(where: \.isNumber) }?.uppercased()
    }

    /// Debit or credit, by whichever word comes first ("debited … credited to
    /// beneficiary" is a debit). Nil when the message says neither.
    static func direction(_ message: String) -> Bool? {
        // "Credit Card" names a card, not money coming in.
        let lower = message.replacingOccurrences(of: "credit card", with: "card")
            .replacingOccurrences(of: "credit limit", with: "limit")
        let debit = ["debited", "debit", "spent", "sent", "paid", "withdrawn", "withdrawal", "purchase", "used for", "txn of", "transferred to"]
        let credit = ["credited", "credit", "received", "deposited", "refund", "reversed", "added to"]
        func first(_ words: [String], short: String) -> String.Index? {
            // Short forms some banks use: "Rs.170 Dr. from A/C … Cr. to …" (BOB).
            let abbreviation = lower.range(of: #"\b"# + short + #"\b\.?"#, options: .regularExpression)?.lowerBound
            return (words.compactMap { w in lower.range(of: w).map(\.lowerBound) } + [abbreviation].compactMap { $0 }).min()
        }
        switch (first(debit, short: "dr"), first(credit, short: "cr")) {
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
        // A bare UPI ID: "Cr. to meetnepali922@okicici", "from rahul.s@ybl".
        if let handle = firstMatch(#"\b(?:"# + words + #")\s+([a-z0-9._-]+)@[a-z]+"#, in: text) {
            return tidy(handle)
        }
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
