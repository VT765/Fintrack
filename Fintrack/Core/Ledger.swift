import Foundation

// MARK: - Domain enums (shared by Core and the SwiftData layer)

enum EntryKind: String, Codable, CaseIterable, Sendable {
    case debit, credit, transfer
    /// Closes money someone owed you without any money moving: the rest of a
    /// claim becomes your spending, or a loan becomes "spent on others".
    case writeOff

    /// The kinds a person picks on the Add screen.
    static let userKinds: [EntryKind] = [.debit, .credit, .transfer]
}

/// Whose money one part (share) of an expense was.
enum ShareMode: String, Codable, CaseIterable, Sendable {
    /// My own spending.
    case mine
    /// Paid for someone who will pay me back (company claims, loans, splits).
    case paysBack
    /// Paid for someone as a treat or gift: not coming back, not my spending.
    case treat
}

/// The old single "For" choice. Only used to upgrade data saved before shares existed.
enum ForWhom: String, Codable, CaseIterable, Sendable {
    case me, person, company, lent, split
}

enum CreditType: String, Codable, CaseIterable, Sendable {
    /// Real income (salary, freelance…).
    case income
    /// Money coming back from a person or company. Not income.
    case repayment
}

enum PersonKind: String, Codable, CaseIterable, Sendable {
    case person, company
}

// MARK: - Plain values the ledger works on

struct LedgerShare: Equatable, Hashable, Sendable {
    /// nil = me
    var personId: UUID?
    var amount: Paise
    var mode: ShareMode

    nonisolated init(personId: UUID?, amount: Paise, mode: ShareMode? = nil) {
        self.personId = personId
        self.amount = amount
        self.mode = mode ?? (personId == nil ? .mine : .paysBack)
    }
}

struct LedgerEntry: Equatable, Sendable, Identifiable {
    var id: UUID
    var kind: EntryKind
    var amount: Paise
    var date: Date
    var accountId: UUID
    var toAccountId: UUID?
    var categoryId: UUID?
    var creditType: CreditType?
    /// Credit · repayment: who paid back. Write-off: whose balance it closes.
    var personId: UUID?
    /// Debit and write-off: whose money each part was. Always adds up to `amount`.
    var shares: [LedgerShare] = []
    var tagIds: [UUID] = []
    var isDeleted: Bool = false

    private nonisolated func sum(_ mode: ShareMode) -> Paise {
        shares.filter { $0.mode == mode }.reduce(0) { $0 + $1.amount }
    }

    private nonisolated var spends: Bool { (kind == .debit || kind == .writeOff) && !isDeleted }

    /// The part of this entry that counts as my own spending.
    nonisolated var mySpending: Paise {
        guard spends else { return 0 }
        return shares.isEmpty && kind == .debit ? amount : sum(.mine)
    }

    /// Paid for others as a treat or gift (not coming back).
    nonisolated var onOthers: Paise { spends ? sum(.treat) : 0 }

    /// Paid for others who will pay me back.
    nonisolated var toGetBack: Paise { kind == .debit && !isDeleted ? sum(.paysBack) : 0 }
}

// MARK: - Ledger: every number in the app comes from here

enum Ledger {
    /// Write-offs move no money, so they have no real account.
    nonisolated static let noAccount = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!

    nonisolated static func live(_ entries: [LedgerEntry]) -> [LedgerEntry] {
        entries.filter { !$0.isDeleted }
    }

    nonisolated static func inRange(_ entries: [LedgerEntry], _ interval: DateInterval?) -> [LedgerEntry] {
        guard let interval else { return live(entries) }
        return live(entries).filter { $0.date >= interval.start && $0.date < interval.end }
    }

    /// opening + Σcredit − Σdebit − Σtransfer out + Σtransfer in. Write-offs move no money.
    nonisolated static func balance(account: UUID, opening: Paise, entries: [LedgerEntry]) -> Paise {
        var total = opening
        for e in live(entries) {
            switch e.kind {
            case .credit where e.accountId == account: total += e.amount
            case .debit where e.accountId == account: total -= e.amount
            case .transfer:
                if e.accountId == account { total -= e.amount }
                if e.toAccountId == account { total += e.amount }
            default: break
            }
        }
        return total
    }

    /// Only my own shares.
    nonisolated static func mySpending(_ entries: [LedgerEntry]) -> Paise {
        live(entries).reduce(0) { $0 + $1.mySpending }
    }

    /// Treats and gifts: paid for others, not coming back.
    nonisolated static func spentOnOthers(_ entries: [LedgerEntry]) -> Paise {
        live(entries).reduce(0) { $0 + $1.onOthers }
    }

    /// Paid for others who will pay me back (in this period, before any repayment).
    nonisolated static func paidToGetBack(_ entries: [LedgerEntry]) -> Paise {
        live(entries).reduce(0) { $0 + $1.toGetBack }
    }

    /// Everything that is not my own spending: treats + paid to get back.
    nonisolated static func forOthers(_ entries: [LedgerEntry]) -> Paise {
        spentOnOthers(entries) + paidToGetBack(entries)
    }

    nonisolated static func income(_ entries: [LedgerEntry]) -> Paise {
        live(entries).filter { $0.kind == .credit && $0.creditType == .income }.reduce(0) { $0 + $1.amount }
    }

    nonisolated static func receivedBack(_ entries: [LedgerEntry]) -> Paise {
        live(entries).filter { $0.kind == .credit && $0.creditType == .repayment }.reduce(0) { $0 + $1.amount }
    }

    /// Money out: every rupee that left my accounts as a debit.
    /// Always equals mySpending + spentOnOthers + paidToGetBack for debits.
    nonisolated static func totalOut(_ entries: [LedgerEntry]) -> Paise {
        live(entries).filter { $0.kind == .debit }.reduce(0) { $0 + $1.amount }
    }

    /// What a person or company owes me (positive) or I owe them (negative).
    /// Σ pays-back shares − Σ repayments − Σ write-offs
    nonisolated static func due(person: UUID, entries: [LedgerEntry]) -> Paise {
        var total: Paise = 0
        for e in live(entries) {
            switch e.kind {
            case .debit:
                total += e.shares.filter { $0.personId == person && $0.mode == .paysBack }.reduce(0) { $0 + $1.amount }
            case .credit where e.creditType == .repayment && e.personId == person:
                total -= e.amount
            case .writeOff where e.personId == person:
                total -= e.amount
            default:
                break
            }
        }
        return total
    }

    /// Everything I paid for one person or company (pays back + treats).
    nonisolated static func paidFor(person: UUID, entries: [LedgerEntry]) -> Paise {
        live(entries).filter { $0.kind == .debit }.reduce(0) { total, e in
            total + e.shares.filter { $0.personId == person && $0.mode != .mine }.reduce(0) { $0 + $1.amount }
        }
    }

    /// My spending grouped by a key (category, parent category…).
    nonisolated static func spending<K: Hashable>(_ entries: [LedgerEntry], by key: (LedgerEntry) -> K?) -> [K: Paise] {
        var out: [K: Paise] = [:]
        for e in live(entries) where e.mySpending > 0 {
            guard let k = key(e) else { continue }
            out[k, default: 0] += e.mySpending
        }
        return out
    }

    /// Money out (whole debit amounts) grouped by a key.
    nonisolated static func moneyOut<K: Hashable>(_ entries: [LedgerEntry], by key: (LedgerEntry) -> K?) -> [K: Paise] {
        var out: [K: Paise] = [:]
        for e in live(entries) where e.kind == .debit {
            guard let k = key(e) else { continue }
            out[k, default: 0] += e.amount
        }
        return out
    }

    /// Totals for one tag: the whole amount paid, my share of it, and income.
    struct TagTotals: Equatable, Sendable {
        var moneyOut: Paise = 0
        var mine: Paise = 0
        var income: Paise = 0
        var count = 0
    }

    nonisolated static func byTag(_ entries: [LedgerEntry]) -> [UUID: TagTotals] {
        var out: [UUID: TagTotals] = [:]
        for e in live(entries) {
            for t in Set(e.tagIds) {
                var totals = out[t] ?? TagTotals()
                switch e.kind {
                case .debit:
                    totals.moneyOut += e.amount
                    totals.mine += e.mySpending
                case .credit where e.creditType == .income:
                    totals.income += e.amount
                default:
                    break
                }
                totals.count += 1
                out[t] = totals
            }
        }
        return out
    }

    /// Splits `total` into `count` equal shares; leftover paise go to the first shares.
    nonisolated static func equalShares(total: Paise, count: Int) -> [Paise] {
        guard count > 0 else { return [] }
        let base = total / count
        let remainder = total % count
        return (0..<count).map { $0 < remainder ? base + 1 : base }
    }

    /// An equal split. Me first (when included), then each person with their mode.
    nonisolated static func equalSplit(total: Paise, people: [UUID], includeMe: Bool,
                                       mode: (UUID) -> ShareMode) -> [LedgerShare] {
        let parts = equalShares(total: total, count: people.count + (includeMe ? 1 : 0))
        var out: [LedgerShare] = []
        var i = 0
        if includeMe, !parts.isEmpty {
            out.append(LedgerShare(personId: nil, amount: parts[0], mode: .mine))
            i = 1
        }
        for p in people where i < parts.count {
            out.append(LedgerShare(personId: p, amount: parts[i], mode: mode(p)))
            i += 1
        }
        return out
    }
}

// MARK: - Upgrading entries saved before shares existed

enum LegacyUpgrade {
    /// The shares an old debit gets. `existing` are its old split rows (if any).
    /// Numbers stay identical: Me → mine, Person → treat, Company and Lent → pays back,
    /// Split → my share mine and the rest pays back.
    nonisolated static func shares(for f: ForWhom?, amount: Paise, personId: UUID?,
                                   existing: [LedgerShare]) -> [LedgerShare] {
        switch f {
        case .me?, nil:
            return [LedgerShare(personId: nil, amount: amount, mode: .mine)]
        case .person?:
            guard let personId else { return [LedgerShare(personId: nil, amount: amount, mode: .mine)] }
            return [LedgerShare(personId: personId, amount: amount, mode: .treat)]
        case .company?, .lent?:
            guard let personId else { return [LedgerShare(personId: nil, amount: amount, mode: .mine)] }
            return [LedgerShare(personId: personId, amount: amount, mode: .paysBack)]
        case .split?:
            let rows = existing.map { LedgerShare(personId: $0.personId, amount: $0.amount,
                                                  mode: $0.personId == nil ? .mine : .paysBack) }
            return rows.isEmpty ? [LedgerShare(personId: nil, amount: amount, mode: .mine)] : rows
        }
    }
}

// MARK: - Validation: an invalid entry can never be saved

enum ValidationError: Error, Equatable, Sendable {
    case amountNotPositive
    case missingPerson
    case missingCreditType
    case missingTransferTarget
    case sameAccountTransfer
    case transferHasExtras
    case sharesInvalid
    case splitNeedsPeople

    var message: String {
        switch self {
        case .amountNotPositive: "Enter an amount above ₹0"
        case .missingPerson: "Pick a person"
        case .missingCreditType: "Choose Income or Received back"
        case .missingTransferTarget: "Choose the account to move money to"
        case .sameAccountTransfer: "From and To must be different accounts"
        case .transferHasExtras: "Transfers can't have a category"
        case .sharesInvalid: "Shares must add up to the total"
        case .splitNeedsPeople: "Pick at least one person to split with"
        }
    }
}

enum Validation {
    nonisolated static func validate(_ e: LedgerEntry) -> ValidationError? {
        guard e.amount > 0 else { return .amountNotPositive }
        switch e.kind {
        case .debit:
            if let error = validShares(e.shares, total: e.amount) { return error }
        case .credit:
            guard let c = e.creditType else { return .missingCreditType }
            if c == .repayment, e.personId == nil { return .missingPerson }
            if !e.shares.isEmpty { return .sharesInvalid }
        case .transfer:
            guard let to = e.toAccountId else { return .missingTransferTarget }
            if to == e.accountId { return .sameAccountTransfer }
            if e.creditType != nil || e.categoryId != nil || !e.shares.isEmpty { return .transferHasExtras }
        case .writeOff:
            guard let p = e.personId else { return .missingPerson }
            guard e.shares.count == 1, let s = e.shares.first, s.amount == e.amount else { return .sharesInvalid }
            let ok = (s.personId == nil && s.mode == .mine) || (s.personId == p && s.mode == .treat)
            if !ok { return .sharesInvalid }
        }
        return nil
    }

    /// Shares are valid when they add up to the total, none is negative, I appear
    /// at most once (as mine), and each other person appears once (never as mine).
    nonisolated static func validShares(_ shares: [LedgerShare], total: Paise) -> ValidationError? {
        guard !shares.isEmpty else { return .sharesInvalid }
        let mine = shares.filter { $0.personId == nil }
        let others = shares.filter { $0.personId != nil }
        guard mine.count <= 1,
              mine.allSatisfy({ $0.mode == .mine }),
              others.allSatisfy({ $0.mode != .mine }),
              shares.allSatisfy({ $0.amount >= 0 }),
              shares.reduce(0, { $0 + $1.amount }) == total,
              Set(others.compactMap(\.personId)).count == others.count
        else { return .sharesInvalid }
        return nil
    }
}
