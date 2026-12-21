import Foundation

/// What a spreadsheet column holds.
nonisolated enum ImportColumn: String, CaseIterable, Sendable, Identifiable {
    case ignore, date, amount, debit, credit, description, category, account, type

    nonisolated var id: Self { self }

    var title: String {
        switch self {
        case .ignore: "Skip"
        case .date: "Date"
        case .amount: "Amount"
        case .debit: "Money out"
        case .credit: "Money in"
        case .description: "Note"
        case .category: "Category"
        case .account: "Account"
        case .type: "Dr / Cr"
        }
    }
}

/// A plain category or account the mapper can match names against.
nonisolated struct ImportName: Sendable {
    var id: UUID
    var name: String
    var side: CategorySide = .debit
    var parentId: UUID? = nil
}

/// An existing entry, used to flag rows that look already saved.
nonisolated struct ImportExisting: Sendable {
    var kind: EntryKind
    var amount: Paise
    var date: Date
    var note: String
}

/// One row turned into an entry, ready to preview and save.
nonisolated struct ImportDraft: Identifiable, Sendable {
    var id: Int { row }
    var row: Int
    var date: Date
    var kind: EntryKind
    var amount: Paise
    var note: String
    var categoryId: UUID?
    var accountId: UUID?
    var isDuplicate = false
    var include = true
}

/// A row that couldn't be read, with why.
nonisolated struct ImportSkip: Sendable, Identifiable {
    var id: Int { row }
    var row: Int
    var reason: String
}

nonisolated struct ImportOptions: Sendable {
    var headerRow: Int
    var columns: [ImportColumn]
    /// With a single Amount column and no Dr/Cr, positive numbers are expenses (bank
    /// statements export withdrawals this way) unless this is set.
    var positiveIsIncome = false
    var defaultAccountId: UUID?
    var defaultDebitCategoryId: UUID?
    var defaultCreditCategoryId: UUID?
}

/// Turns spreadsheet rows into entries. Indian formats come first: dd/MM dates,
/// ₹ and lakh-style commas, Dr/Cr markers, (brackets) for negatives.
nonisolated enum ImportMapper {

    // MARK: Header + columns

    /// The first of the top rows that looks like a header (two or more known titles).
    nonisolated static func headerRow(in rows: [[SheetCell]]) -> Int {
        for (i, row) in rows.prefix(15).enumerated() {
            let known = row.filter { guess($0.text) != .ignore }.count
            if known >= 2 { return i }
        }
        return 0
    }

    nonisolated static func guessColumns(_ header: [SheetCell]) -> [ImportColumn] {
        var used = Set<ImportColumn>()
        return header.map { cell in
            let g = guess(cell.text)
            // Only one of each, except Skip; the first match wins.
            if g != .ignore, used.contains(g) { return .ignore }
            used.insert(g)
            return g
        }
    }

    nonisolated static func guess(_ title: String) -> ImportColumn {
        let t = title.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return .ignore }
        let words = Set(t.split { !$0.isLetter && !$0.isNumber && $0 != "₹" }.map(String.init))
        /// Long keys match anywhere; short ones (≤ 3 letters) only as whole words,
        /// so "rs" doesn't fire inside "particulars".
        func has(_ keys: [String]) -> Bool {
            keys.contains { $0.count <= 3 ? words.contains($0) : t.contains($0) }
        }
        if has(["value date", "balance", "closing", "ref", "cheque", "chq", "utr", "sr", "sno", "no"]) && !has(["date"]) || has(["value date", "balance"]) {
            return .ignore
        }
        if has(["date", "dt", "posted", "when", "day"]) { return .date }
        // "Dr/Cr", "Debit/Credit", "Type": one column saying which way the money went.
        if has(["type"]) || (has(["dr", "debit"]) && has(["cr", "credit"])) { return .type }
        if has(["withdrawal", "debit", "paid out", "money out", "spent", "dr", "out"]) { return .debit }
        if has(["deposit", "credit", "paid in", "money in", "received", "cr", "in"]) { return .credit }
        if has(["amount", "amt", "inr", "₹", "rs", "price", "cost", "value", "total"]) { return .amount }
        if has(["category", "head", "group"]) { return .category }
        if has(["account", "mode", "bank", "wallet", "payment method", "paid via", "source"]) { return .account }
        if has(["description", "narration", "particular", "detail", "remark", "note", "merchant", "payee",
                "item", "memo", "name", "purpose", "spent on", "for"]) {
            return .description
        }
        return .ignore
    }

    // MARK: Values

    /// Parses an amount. Returns paise (always positive) and the direction when the
    /// text says so: negative or Dr → out (.debit), Cr → in (.credit).
    nonisolated static func amount(_ cell: SheetCell) -> (paise: Paise, kind: EntryKind?)? {
        switch cell {
        case .number(let n):
            guard n.isFinite, n != 0 else { return nil }
            return (Paise((abs(n) * 100).rounded()), n < 0 ? .debit : nil)
        case .text(let raw):
            var s = raw.trimmingCharacters(in: .whitespaces).lowercased()
            var kind: EntryKind? = nil
            if s.hasSuffix("dr") || s.hasSuffix("dr.") { kind = .debit; s = String(s.dropLast(s.hasSuffix(".") ? 3 : 2)) }
            else if s.hasSuffix("cr") || s.hasSuffix("cr.") { kind = .credit; s = String(s.dropLast(s.hasSuffix(".") ? 3 : 2)) }
            if s.hasPrefix("(") && s.hasSuffix(")") { kind = .debit; s = String(s.dropFirst().dropLast()) }
            for junk in ["₹", "rs.", "rs", "inr", " ", "\u{00A0}"] { s = s.replacingOccurrences(of: junk, with: "") }
            s = normaliseSeparators(s)
            if s.hasPrefix("-") || s.hasPrefix("−") { kind = .debit; s = String(s.dropFirst()) }
            if s.hasPrefix("+") { kind = kind ?? .credit; s = String(s.dropFirst()) }
            guard let n = Double(s), n.isFinite, n > 0 else { return nil }
            return (Paise((n * 100).rounded()), kind)
        case .date, .empty:
            return nil
        }
    }

    /// "1,23,456.50" and "1,234.50" → "123456.50"; a decimal comma ("25000,00",
    /// "1.234,50") → "25000.00". Indian/English grouping never leaves 1–2 digits
    /// after the last comma, so that pattern means a decimal comma.
    nonisolated static func normaliseSeparators(_ raw: String) -> String {
        var s = raw
        if let comma = s.lastIndex(of: ","), let dot = s.lastIndex(of: "."), dot < comma {
            s = s.replacingOccurrences(of: ".", with: "")
        }
        if let comma = s.lastIndex(of: ","), !s.contains(".") {
            let tail = s[s.index(after: comma)...]
            if (1...2).contains(tail.count), tail.allSatisfy(\.isNumber) {
                s.replaceSubrange(comma...comma, with: ".")
            }
        }
        return s.replacingOccurrences(of: ",", with: "")
    }

    fileprivate nonisolated static let dateFormats = [
        "dd/MM/yyyy", "d/M/yyyy", "dd-MM-yyyy", "d-M-yyyy", "dd.MM.yyyy", "dd/MM/yy", "d/M/yy", "dd-MM-yy",
        "dd-MMM-yyyy", "d-MMM-yyyy", "dd MMM yyyy", "d MMM yyyy", "dd-MMM-yy", "dd MMM yy", "d MMM, yyyy",
        "MMM d, yyyy", "MMMM d, yyyy", "d MMMM yyyy",
        "yyyy-MM-dd", "yyyy/MM/dd", "yyyy-MM-dd'T'HH:mm:ss", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd HH:mm",
        "dd/MM/yyyy HH:mm:ss", "dd/MM/yyyy HH:mm", "dd-MM-yyyy HH:mm:ss", "dd-MM-yyyy HH:mm",
        "dd/MM/yyyy hh:mm a", "dd-MMM-yyyy HH:mm",
    ]

    /// Dates: real date cells, Excel serial numbers, then text — day first (Indian style).
    nonisolated static func date(_ cell: SheetCell) -> Date? {
        DateParser().date(cell)
    }

    /// Builds its formatters once and tries the last format that worked first, so a
    /// statement with thousands of rows parses quickly.
    final nonisolated class DateParser {
        private let formatters: [DateFormatter]
        private var lastHit = 0

        init() {
            formatters = ImportMapper.dateFormats.map { format in
                let f = DateFormatter()
                f.locale = Locale(identifier: "en_IN")
                f.timeZone = .current
                f.isLenient = false
                f.dateFormat = format
                return f
            }
        }

        func date(_ cell: SheetCell) -> Date? {
            switch cell {
            case .date(let d):
                return d
            case .number(let n):
                return (20_000...80_000).contains(n) ? XLSX.date(fromSerial: n) : nil
            case .text(let raw):
                let s = raw.trimmingCharacters(in: .whitespaces)
                guard !s.isEmpty else { return nil }
                if let d = formatters[lastHit].date(from: s), ImportMapper.plausible(d) { return d }
                for (i, f) in formatters.enumerated() where i != lastHit {
                    if let d = f.date(from: s), ImportMapper.plausible(d) {
                        lastHit = i
                        return d
                    }
                }
                return nil
            case .empty:
                return nil
            }
        }
    }

    fileprivate nonisolated static func plausible(_ d: Date) -> Bool {
        let year = Calendar.current.component(.year, from: d)
        return (1990...2100).contains(year)
    }

    // MARK: Matching

    /// Description words → a category name from the Indian pack.
    nonisolated static let keywordCategories: [(words: [String], category: String)] = [
        (["swiggy", "zomato", "restaurant", "dominos", "domino's", "pizza", "kfc", "mcdonald", "starbucks", "cafe", "chai", "biryani", "eatsure", "food"], "Food & Dining"),
        (["bigbasket", "blinkit", "zepto", "instamart", "dmart", "grocer", "kirana", "jiomart", "milk", "vegetable"], "Groceries"),
        (["uber", "ola", "rapido", "irctc", "metro", "redbus", "indigo", "air india", "vistara", "makemytrip", "goibibo", "cab", "auto", "train", "flight", "hotel", "oyo"], "Travel"),
        (["petrol", "diesel", "fuel", "hpcl", "bpcl", "iocl", "indian oil", "fastag", "parking", "toll"], "Vehicle"),
        (["amazon", "flipkart", "myntra", "ajio", "meesho", "nykaa", "croma", "reliance digital", "shopping"], "Shopping"),
        (["pharmacy", "apollo", "medplus", "1mg", "netmeds", "pharmeasy", "hospital", "clinic", "doctor", "medical", "gym", "cult"], "Health"),
        (["salon", "spa", "urban company", "haircut", "grooming"], "Personal Care"),
        (["bookmyshow", "pvr", "inox", "movie", "concert", "game"], "Entertainment"),
        (["netflix", "hotstar", "prime video", "spotify", "youtube", "icloud", "google one", "subscription", "jiocinema", "sonyliv"], "Subscriptions"),
        (["electricity", "bescom", "msedcl", "tata power", "adani", "recharge", "airtel", "jio", "vodafone", "vi ", "broadband", "act fibernet", "gas", "water bill", "bill"], "Bills & Utilities"),
        (["rent", "maintenance", "society", "furniture", "maid", "house help"], "Home"),
        (["school", "college", "tuition", "course", "udemy", "coursera", "book"], "Education"),
        (["emi", "loan", "credit card", "card payment"], "EMI & Loans"),
        (["sip", "mutual fund", "zerodha", "groww", "upstox", "stocks", "fd ", "fixed deposit", "ppf", "nps", "gold"], "Investments"),
        (["gift", "donation", "temple", "puja", "charity"], "Gifts & Donations"),
        (["bank charge", "charges", "fee", "penalty", "gst", "tax"], "Fees & Charges"),
    ]

    nonisolated static let keywordIncome: [(words: [String], category: String)] = [
        (["salary", "sal ", "payroll"], "Salary"),
        (["freelance", "upwork", "fiverr"], "Freelance"),
        (["interest", "dividend", "int.pd", "int pd"], "Interest & Dividends"),
        (["refund", "cashback", "reversal"], "Refund & Cashback"),
        (["rent received", "rent income"], "Rent Income"),
    ]

    nonisolated static func category(named text: String, description: String, kind: EntryKind,
                                     categories: [ImportName]) -> UUID? {
        let side: CategorySide = kind == .credit ? .credit : .debit
        let pool = categories.filter { $0.side == side }
        let t = text.trimmingCharacters(in: .whitespaces).lowercased()
        if !t.isEmpty {
            if let exact = pool.first(where: { $0.name.lowercased() == t }) { return exact.id }
            if let partial = pool.first(where: { $0.name.lowercased().contains(t) || t.contains($0.name.lowercased()) }) {
                return partial.id
            }
        }
        let d = " " + description.lowercased() + " "
        let table = kind == .credit ? keywordIncome : keywordCategories
        for (words, name) in table where words.contains(where: { d.contains($0) }) {
            if let c = pool.first(where: { $0.name == name && $0.parentId == nil }) { return c.id }
        }
        return nil
    }

    nonisolated static func account(named text: String, accounts: [ImportName]) -> UUID? {
        let t = text.trimmingCharacters(in: .whitespaces).lowercased()
        guard !t.isEmpty else { return nil }
        return accounts.first { $0.name.lowercased() == t }?.id
            ?? accounts.first { $0.name.lowercased().contains(t) || t.contains($0.name.lowercased()) }?.id
            ?? (["upi", "gpay", "google pay", "phonepe", "paytm"].contains { t.contains($0) }
                ? accounts.first { $0.name.lowercased().contains("upi") }?.id : nil)
    }

    // MARK: Rows → drafts

    nonisolated static func drafts(rows: [[SheetCell]], options o: ImportOptions,
                                   categories: [ImportName], accounts: [ImportName],
                                   existing: [ImportExisting]) -> (drafts: [ImportDraft], skipped: [ImportSkip]) {
        func col(_ c: ImportColumn) -> Int? { o.columns.firstIndex(of: c) }
        let dateCol = col(.date), amountCol = col(.amount), debitCol = col(.debit), creditCol = col(.credit)
        let noteCol = col(.description), catCol = col(.category), acctCol = col(.account), typeCol = col(.type)

        let cal = Calendar.current
        let parser = DateParser()
        let seen = Dictionary(grouping: existing) { DupKey(day: cal.startOfDay(for: $0.date), amount: $0.amount, kind: $0.kind) }
        var drafts: [ImportDraft] = []
        var skipped: [ImportSkip] = []

        for (i, row) in rows.enumerated() where i > o.headerRow {
            func cell(_ c: Int?) -> SheetCell { c.flatMap { row.indices.contains($0) ? row[$0] : nil } ?? .empty }
            if row.allSatisfy(\.isEmpty) { continue }
            let human = i + 1

            guard let date = parser.date(cell(dateCol)) else {
                skipped.append(ImportSkip(row: human, reason: dateCol == nil ? "No date column" : "Date not readable"))
                continue
            }

            var kind: EntryKind
            var paise: Paise
            if let d = amount(cell(debitCol)) {
                kind = .debit; paise = d.paise
            } else if let c = amount(cell(creditCol)) {
                kind = .credit; paise = c.paise
            } else if let a = amount(cell(amountCol)) {
                paise = a.paise
                let typeText = cell(typeCol).text.lowercased()
                if let k = a.kind {
                    kind = k
                } else if ["cr", "credit", "income", "deposit", "in", "received", "c"].contains(where: { typeText == $0 || typeText.hasPrefix($0 + " ") }) {
                    kind = .credit
                } else if ["dr", "debit", "expense", "withdrawal", "out", "paid", "d"].contains(where: { typeText == $0 || typeText.hasPrefix($0 + " ") }) {
                    kind = .debit
                } else {
                    kind = o.positiveIsIncome ? .credit : .debit
                }
            } else {
                skipped.append(ImportSkip(row: human, reason: "No amount"))
                continue
            }
            guard paise > 0, paise < 100_000_000_00 else {
                skipped.append(ImportSkip(row: human, reason: "Amount out of range"))
                continue
            }

            let note = String(cell(noteCol).text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(140))
            let categoryId = category(named: cell(catCol).text, description: note, kind: kind, categories: categories)
                ?? (kind == .credit ? o.defaultCreditCategoryId : o.defaultDebitCategoryId)
            let accountId = account(named: cell(acctCol).text, accounts: accounts) ?? o.defaultAccountId

            var draft = ImportDraft(row: human, date: date, kind: kind, amount: paise, note: note,
                                    categoryId: categoryId, accountId: accountId)
            let key = DupKey(day: cal.startOfDay(for: date), amount: paise, kind: kind)
            if let matches = seen[key], matches.contains(where: { $0.note.isEmpty || note.isEmpty || $0.note.lowercased() == note.lowercased() }) {
                draft.isDuplicate = true
                draft.include = false
            }
            // Identical rows inside the same file are kept: two ₹40 chais on one day are real.
            drafts.append(draft)
        }
        return (drafts, skipped)
    }

    private nonisolated struct DupKey: Hashable {
        var day: Date
        var amount: Paise
        var kind: EntryKind
    }
}
