import Foundation

// MARK: - Domain enums (shared by Core and the SwiftData layer)

enum EntryKind: String, Codable, CaseIterable, Sendable {
    case debit, credit, transfer
}

/// Who a debit was for. One clear enum instead of loose flags.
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

struct LedgerShare: Equatable, Sendable {
    /// nil = me
    var personId: UUID?
    var amount: Paise
}

struct LedgerEntry: Equatable, Sendable, Identifiable {
    var id: UUID
    var kind: EntryKind
    var amount: Paise
    var date: Date
    var accountId: UUID
    var toAccountId: UUID?
    var categoryId: UUID?
    var forWhom: ForWhom?
    var creditType: CreditType?
    var personId: UUID?
    var shares: [LedgerShare] = []
    var isDeleted: Bool = false

    /// The part of this entry that counts as my own spending.
    nonisolated var mySpending: Paise {
        guard kind == .debit, !isDeleted else { return 0 }
        switch forWhom {
        case .me: return amount
        case .split: return shares.first(where: { $0.personId == nil })?.amount ?? 0
        default: return 0
        }
    }
}

// MARK: - Ledger: every number in the app comes from here

enum Ledger {
    nonisolated static func live(_ entries: [LedgerEntry]) -> [LedgerEntry] {
        entries.filter { !$0.isDeleted }
    }

    nonisolated static func inRange(_ entries: [LedgerEntry], _ interval: DateInterval?) -> [LedgerEntry] {
        guard let interval else { return live(entries) }
        return live(entries).filter { $0.date >= interval.start && $0.date < interval.end }
    }

    /// opening + Σcredit − Σdebit − Σtransfer out + Σtransfer in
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

    nonisolated static func mySpending(_ entries: [LedgerEntry]) -> Paise {
        live(entries).reduce(0) { $0 + $1.mySpending }
    }

    /// Σdebit(person) + Σdebit(company)
    nonisolated static func nonPersonal(_ entries: [LedgerEntry]) -> Paise {
        live(entries).filter { $0.kind == .debit && ($0.forWhom == .person || $0.forWhom == .company) }
            .reduce(0) { $0 + $1.amount }
    }

    nonisolated static func income(_ entries: [LedgerEntry]) -> Paise {
        live(entries).filter { $0.kind == .credit && $0.creditType == .income }.reduce(0) { $0 + $1.amount }
    }

    nonisolated static func receivedBack(_ entries: [LedgerEntry]) -> Paise {
        live(entries).filter { $0.kind == .credit && $0.creditType == .repayment }.reduce(0) { $0 + $1.amount }
    }

    /// Every rupee that left my accounts as a debit (for "Income vs Expense").
    nonisolated static func totalOut(_ entries: [LedgerEntry]) -> Paise {
        live(entries).filter { $0.kind == .debit }.reduce(0) { $0 + $1.amount }
    }

    /// What a person or company owes me (positive) or I owe them (negative).
    /// Σcompany(X) + Σlent(X) + Σsplit shares(X) − Σrepayment(X)
    nonisolated static func due(person: UUID, entries: [LedgerEntry]) -> Paise {
        var total: Paise = 0
        for e in live(entries) {
            switch (e.kind, e.forWhom) {
            case (.debit, .company?), (.debit, .lent?):
                if e.personId == person { total += e.amount }
            case (.debit, .split?):
                total += e.shares.filter { $0.personId == person }.reduce(0) { $0 + $1.amount }
            case (.credit, _):
                if e.creditType == .repayment, e.personId == person { total -= e.amount }
            default: break
            }
        }
        return total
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

    /// Splits `total` into `count` equal shares; leftover paise go to the first shares.
    nonisolated static func equalShares(total: Paise, count: Int) -> [Paise] {
        guard count > 0 else { return [] }
        let base = total / count
        let remainder = total % count
        return (0..<count).map { $0 < remainder ? base + 1 : base }
    }
}

// MARK: - Validation: an invalid entry can never be saved

enum ValidationError: Error, Equatable, Sendable {
    case amountNotPositive
    case missingFor
    case missingPerson
    case personKindMismatch
    case missingCreditType
    case missingTransferTarget
    case sameAccountTransfer
    case transferHasExtras
    case sharesInvalid

    var message: String {
        switch self {
        case .amountNotPositive: "Enter an amount above ₹0"
        case .missingFor: "Choose who this was for"
        case .missingPerson: "Pick a person"
        case .personKindMismatch: "Pick a company for company spends"
        case .missingCreditType: "Choose Income or Received back"
        case .missingTransferTarget: "Choose the account to move money to"
        case .sameAccountTransfer: "From and To must be different accounts"
        case .transferHasExtras: "Transfers can't have a category"
        case .sharesInvalid: "Split shares must add up to the total"
        }
    }
}

enum Validation {
    nonisolated static func validate(_ e: LedgerEntry, personKind: (UUID) -> PersonKind?) -> ValidationError? {
        guard e.amount > 0 else { return .amountNotPositive }
        switch e.kind {
        case .debit:
            guard let f = e.forWhom else { return .missingFor }
            switch f {
            case .me:
                break
            case .person, .lent:
                guard let p = e.personId else { return .missingPerson }
                if personKind(p) != .person { return .personKindMismatch }
            case .company:
                guard let p = e.personId else { return .missingPerson }
                if personKind(p) != .company { return .personKindMismatch }
            case .split:
                let mine = e.shares.filter { $0.personId == nil }
                let others = e.shares.filter { $0.personId != nil }
                guard mine.count == 1, !others.isEmpty,
                      e.shares.allSatisfy({ $0.amount >= 0 }),
                      e.shares.reduce(0, { $0 + $1.amount }) == e.amount,
                      Set(others.compactMap(\.personId)).count == others.count
                else { return .sharesInvalid }
            }
        case .credit:
            guard let c = e.creditType else { return .missingCreditType }
            if c == .repayment, e.personId == nil { return .missingPerson }
        case .transfer:
            guard let to = e.toAccountId else { return .missingTransferTarget }
            if to == e.accountId { return .sameAccountTransfer }
            if e.forWhom != nil || e.creditType != nil || e.categoryId != nil { return .transferHasExtras }
        }
        return nil
    }
}
