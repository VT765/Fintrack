import Foundation

/// What the report is made from: plain values, so it can be built and tested without the database.
nonisolated struct ExportSource: Sendable {
    struct Item: Sendable { var entry: LedgerEntry, note: String, createdAt: Date }
    /// `isReal` is false for "No account", which holds entries whose account isn't known yet.
    struct Account: Sendable { var id: UUID, name: String, kind: String, opening: Paise, isArchived: Bool, isReal: Bool }
    struct Category: Sendable { var name: String, parentId: UUID? }
    struct Person: Sendable { var name: String, group: String }

    var items: [Item]
    var accounts: [Account]
    var categories: [UUID: Category]
    var people: [UUID: Person]
    var tags: [UUID: String]
}

/// What the user wants in the file. The entries are always in.
nonisolated struct ExportOptions: Equatable, Sendable {
    var summary = true
    /// Names of people, what I paid for them and what they owe.
    var people = true
    /// Income entries, account balances and opening balances.
    var income = true
}

/// Everything an exported file says, worked out once by `Ledger`. The Excel file, the PDF and the
/// CSV only lay it out, so they can't disagree with each other or with the app.
nonisolated struct ExportReport: Sendable {
    struct Row: Sendable, Equatable {
        var date: Date
        var kind: EntryKind
        var category: String, sub: String, note: String, account: String, toAccount: String, people: String
        var tags: [String]
        var amount: Paise
        // Every rupee of a debit is in one of the first three, every rupee of a credit in one of the last two.
        var mine: Paise, treat: Paise, back: Paise, income: Paise, received: Paise

        var type: String {
            switch kind {
            case .debit: "Debit"
            case .credit: "Credit"
            case .transfer: "Transfer"
            case .writeOff: "Write-off"
            }
        }
    }
    /// One person's part of a bill I paid.
    struct Part: Sendable, Equatable { var date: Date, note: String, category: String, person: String, group: String, how: String, amount: Paise, bill: Paise }
    struct Slice: Sendable, Equatable { var name: String, amount: Paise, count: Int }
    struct Step: Sendable, Equatable { var name: String, amount: Paise }
    struct TagLine: Sendable, Equatable { var name: String, mine: Paise, all: Paise, count: Int }
    struct Due: Sendable, Equatable { var name: String, group: String, before: Paise, paid: Paise, returned: Paise, closed: Paise, now: Paise }
    struct AccountLine: Sendable, Equatable { var name: String, kind: String, opening: Paise, cameIn: Paise, wentOut: Paise, movedIn: Paise, movedOut: Paise, closing: Paise }

    var span: ExportSpan
    var exported: Date
    var options: ExportOptions

    var moneyOut: Paise = 0, mine: Paise = 0, treat: Paise = 0, back: Paise = 0, income: Paise = 0, received: Paise = 0
    var rows: [Row] = []
    var parts: [Part] = []
    var categories: [Slice] = []
    var stepsTitle = "Week by week"
    var steps: [Step] = []
    var tags: [TagLine] = []
    var dues: [Due] = []
    var accounts: [AccountLine] = []
    /// Said under the accounts when some entries have none.
    var accountsNote: String?

    /// "weeks", "months" or "years"
    var stepsName: String { stepsTitle.prefix { $0 != " " }.lowercased() + "s" }
    var countText: String { rows.count == 1 ? "1 entry" : "\(rows.count) entries" }
    /// Whether amounts need their paise written out.
    var hasPaise: Bool {
        rows.contains { $0.amount % 100 != 0 || $0.mine % 100 != 0 || $0.treat % 100 != 0 || $0.back % 100 != 0 }
            || accounts.contains { $0.opening % 100 != 0 || $0.closing % 100 != 0 } || dues.contains { $0.before % 100 != 0 || $0.now % 100 != 0 }
    }
    /// "Fintrack November 2026"
    var fileName: String { "Fintrack " + span.title.replacingOccurrences(of: "–", with: "-") }

    nonisolated init(_ s: ExportSource, span: ExportSpan, options: ExportOptions, now: Date = .now, calendar: Calendar = .current) {
        self.span = span
        self.options = options
        exported = now

        let ledger = s.items.map(\.entry)
        let wanted = s.items
            .filter { !$0.entry.isDeleted && $0.entry.date >= span.interval.start && $0.entry.date < span.interval.end }
            .filter { options.income || $0.entry.creditType != .income }
            .sorted { ($0.entry.date, $0.createdAt) < ($1.entry.date, $1.createdAt) }
        let inside = wanted.map(\.entry)

        let accountNames = Dictionary(s.accounts.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        func person(_ id: UUID?) -> String { id.flatMap { s.people[$0]?.name } ?? "Someone" }
        /// (category, sub-category)
        func names(_ e: LedgerEntry) -> (String, String) {
            switch e.kind {
            case .transfer: return ("", "")
            case .writeOff: return ("Written off", "")
            case .credit where e.creditType == .repayment: return ("Received back", "")
            default:
                guard let c = e.categoryId.flatMap({ s.categories[$0] }) else { return ("Uncategorised", "") }
                guard let parent = c.parentId.flatMap({ s.categories[$0] }) else { return (c.name, "") }
                return (parent.name, c.name)
            }
        }
        /// Me first, then the others by name.
        func shares(_ e: LedgerEntry) -> [(name: String, share: LedgerShare)] {
            e.shares.map { ($0.personId == nil ? "Me" : person($0.personId), $0) }
                .sorted { a, b in a.1.personId == nil ? b.1.personId != nil : b.1.personId != nil && a.0 < b.0 }
        }
        func people(_ e: LedgerEntry) -> String {
            switch e.kind {
            case .transfer: return ""
            case .writeOff: return person(e.personId)
            case .credit: return e.creditType == .repayment ? person(e.personId) : ""
            case .debit: return e.shares.isEmpty ? "Me" : shares(e).map(\.name).joined(separator: ", ")
            }
        }

        rows = wanted.map { item in
            let e = item.entry, (category, sub) = names(e), credit = e.kind == .credit
            return Row(date: e.date, kind: e.kind, category: category, sub: sub, note: item.note,
                       account: e.kind == .writeOff ? "" : accountNames[e.accountId] ?? "", toAccount: e.toAccountId.flatMap { accountNames[$0] } ?? "",
                       people: options.people ? people(e) : "", tags: e.tagIds.compactMap { s.tags[$0] }, amount: e.amount,
                       mine: e.mySpending, treat: e.onOthers, back: e.toGetBack,
                       income: credit && e.creditType != .repayment ? e.amount : 0, received: credit && e.creditType == .repayment ? e.amount : 0)
        }

        // MARK: Totals
        moneyOut = Ledger.totalOut(inside)
        mine = Ledger.mySpending(inside)
        treat = Ledger.spentOnOthers(inside)
        back = Ledger.paidToGetBack(inside)
        income = Ledger.income(inside)
        received = Ledger.receivedBack(inside)

        let counts = Dictionary(grouping: inside.filter { $0.mySpending > 0 }) { names($0).0 }.mapValues(\.count)
        categories = Ledger.spending(inside) { names($0).0 }
            .map { Slice(name: $0.key, amount: $0.value, count: counts[$0.key] ?? 0) }
            .sorted { ($1.amount, $0.name) < ($0.amount, $1.name) }
        (stepsTitle, steps) = Self.steps(span, entries: inside, now: now, calendar: calendar)
        tags = Ledger.byTag(inside).compactMap { id, t in
            s.tags[id].map { TagLine(name: "#" + $0, mine: t.mine, all: t.moneyOut, count: t.count) }
        }
        .filter { $0.all > 0 }
        .sorted { ($1.all, $0.name) < ($0.all, $1.name) }

        // MARK: People
        let live = Ledger.live(ledger)
        let earlier = live.filter { $0.date < span.interval.start }, upToEnd = live.filter { $0.date < span.interval.end }
        if options.people {
            parts = wanted.filter { $0.entry.kind == .debit && $0.entry.shares.contains { $0.personId != nil } }.flatMap { item in
                shares(item.entry).map { name, share in
                    Part(date: item.entry.date, note: item.note, category: names(item.entry).0, person: name,
                         group: share.personId.flatMap { s.people[$0]?.group } ?? "",
                         how: share.mode == .mine ? "Mine" : share.mode == .treat ? "My treat" : "Pays back",
                         amount: share.amount, bill: item.entry.amount)
                }
            }
            dues = s.people.compactMap { id, p in
                let before = Ledger.due(person: id, entries: earlier), after = Ledger.due(person: id, entries: upToEnd)
                let paid = inside.filter { $0.kind == .debit }.flatMap(\.shares).filter { $0.personId == id && $0.mode == .paysBack }.reduce(0) { $0 + $1.amount }
                let returned = Ledger.receivedBack(inside.filter { $0.personId == id })
                let closed = inside.filter { $0.kind == .writeOff && $0.personId == id }.reduce(0) { $0 + $1.amount }
                guard before != 0 || paid != 0 || returned != 0 || closed != 0 || after != 0 else { return nil }
                return Due(name: p.name, group: p.group, before: before, paid: paid, returned: returned, closed: closed, now: after)
            }
            .sorted { ($1.now, $0.name) < ($0.now, $1.name) }
        }

        // MARK: Accounts
        if options.income {
            func sum(_ list: [LedgerEntry], _ keep: (LedgerEntry) -> Bool) -> Paise { list.filter(keep).reduce(0) { $0 + $1.amount } }
            func line(_ a: ExportSource.Account) -> AccountLine {
                AccountLine(name: a.name, kind: a.kind,
                            opening: Ledger.balance(account: a.id, opening: a.opening, entries: earlier),
                            cameIn: sum(inside) { $0.kind == .credit && $0.accountId == a.id },
                            wentOut: sum(inside) { $0.kind == .debit && $0.accountId == a.id },
                            movedIn: sum(inside) { $0.kind == .transfer && $0.toAccountId == a.id },
                            movedOut: sum(inside) { $0.kind == .transfer && $0.accountId == a.id },
                            closing: Ledger.balance(account: a.id, opening: a.opening, entries: upToEnd))
            }
            func isUsed(_ l: AccountLine) -> Bool { [l.opening, l.cameIn, l.wentOut, l.movedIn, l.movedOut, l.closing].contains { $0 != 0 } }
            // Like the total balance in Profile: "No account" isn't counted.
            accounts = s.accounts.filter(\.isReal).compactMap { a in
                let l = line(a)
                return a.isArchived && !isUsed(l) ? nil : l
            }
            let loose = s.accounts.filter { !$0.isReal }.map(line)
            let cameIn = loose.reduce(0) { $0 + $1.cameIn + $1.movedIn }, wentOut = loose.reduce(0) { $0 + $1.wentOut + $1.movedOut }
            if cameIn + wentOut > 0 {
                let sides = [wentOut > 0 ? "\(Money.format(wentOut)) out" : nil, cameIn > 0 ? "\(Money.format(cameIn)) in" : nil]
                accountsNote = "Entries without an account aren't counted here: " + sides.compactMap(\.self).joined(separator: ", ") + "."
            }
        }
    }

    /// My spending over time: by week for about a month, by month for about a year, else by year.
    private nonisolated static func steps(_ span: ExportSpan, entries: [LedgerEntry], now: Date, calendar: Calendar) -> (String, [Step]) {
        let start = span.interval.start
        let end = min(span.interval.end, max(calendar.date(byAdding: .day, value: 1, to: calendar.startOfDay(for: now)) ?? now, start.addingTimeInterval(1)))
        let days = calendar.dateComponents([.day], from: start, to: end).day ?? 0
        func spent(_ a: Date, _ b: Date) -> Paise { Ledger.mySpending(entries.filter { $0.date >= a && $0.date < b }) }

        if days <= 45 {
            let wholeMonth = calendar.dateInterval(of: .month, for: start) == span.interval
            var out: [Step] = [], from = start
            while from < end {
                var to = min(calendar.date(byAdding: .day, value: 7, to: from) ?? end, end)
                // A month is four weeks; its last few days belong to the fourth.
                if wholeMonth, out.count == 3 { to = end }
                out.append(Step(name: ExportText.range(from, to.addingTimeInterval(-1), short: true, calendar: calendar).droppingYear, amount: spent(from, to)))
                from = to
            }
            return ("Week by week", out)
        }
        let byMonth = days <= 430
        var out: [Step] = [], from = start
        while from < end {
            guard let whole = calendar.dateInterval(of: byMonth ? .month : .year, for: from) else { break }
            let name = byMonth ? ExportText.month(from) : String(calendar.component(.year, from: from))
            out.append(Step(name: name, amount: spent(from, min(whole.end, end))))
            from = whole.end
        }
        return (byMonth ? "Month by month" : "Year by year", out)
    }
}

private extension String {
    /// "1 – 7 Nov 2026" → "1 – 7 Nov"
    nonisolated var droppingYear: String {
        replacingOccurrences(of: #" \d{4}"#, with: "", options: .regularExpression)
    }
}
