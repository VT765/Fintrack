import Foundation
import SwiftData

/// All state of one Quick Add form. The view never does money math itself:
/// totals and shares come from `Ledger`, rules from `Validation`.
@Observable
final class QuickAddModel {
    var calc = Calculator()
    var kind: EntryKind = .debit
    var debitCategoryId: UUID?
    var creditCategoryId: UUID?
    var date: Date = .now
    var accountId: UUID?
    var toAccountId: UUID?
    var note = ""

    // Debit: who it was for. Always resets to Me after save.
    var forWhom: ForWhom = .me
    var personId: UUID?
    var splitPeople: [UUID] = []
    var splitCustom = false
    var customShares: [UUID: Paise] = [:]

    // Credit
    var creditType: CreditType = .income
    var repaymentPersonId: UUID?

    private(set) var editing: Entry?

    private let defaults = UserDefaults.standard

    init(editing: Entry? = nil) {
        if let e = editing { load(e) } else { restoreLastUsed() }
    }

    var isEditing: Bool { editing != nil }
    var amount: Paise { calc.paise ?? 0 }

    var categoryId: UUID? {
        get {
            switch kind {
            case .debit: debitCategoryId
            case .credit: creditType == .income ? creditCategoryId : nil
            case .transfer: nil
            }
        }
        set {
            switch kind {
            case .debit: debitCategoryId = newValue
            case .credit: creditCategoryId = newValue
            case .transfer: break
            }
        }
    }

    // MARK: Split shares

    /// Shares for a split: me first, then each person.
    var shares: [LedgerShare] {
        guard forWhom == .split, !splitPeople.isEmpty else { return [] }
        if splitCustom {
            let others = splitPeople.map { LedgerShare(personId: $0, amount: customShares[$0] ?? 0) }
            let mine = amount - others.reduce(0) { $0 + $1.amount }
            return [LedgerShare(personId: nil, amount: mine)] + others
        }
        let parts = Ledger.equalShares(total: amount, count: splitPeople.count + 1)
        return [LedgerShare(personId: nil, amount: parts[0])]
            + zip(splitPeople, parts.dropFirst()).map { LedgerShare(personId: $0, amount: $1) }
    }

    // MARK: Building + validating

    func ledgerEntry() -> LedgerEntry? {
        guard let accountId else { return nil }
        var e = LedgerEntry(id: editing?.id ?? UUID(), kind: kind, amount: amount, date: date, accountId: accountId)
        switch kind {
        case .debit:
            e.categoryId = debitCategoryId
            e.forWhom = forWhom
            switch forWhom {
            case .me: break
            case .person, .company, .lent: e.personId = personId
            case .split: e.shares = shares
            }
        case .credit:
            e.creditType = creditType
            if creditType == .income { e.categoryId = creditCategoryId }
            else { e.personId = repaymentPersonId }
        case .transfer:
            e.toAccountId = toAccountId
        }
        return e
    }

    func validate(personKind: (UUID) -> PersonKind?) -> ValidationError? {
        guard let e = ledgerEntry() else { return .missingTransferTarget }
        return Validation.validate(e, personKind: personKind)
    }

    /// Inserts or updates the entry. Returns the saved entry.
    @discardableResult
    func save(in context: ModelContext, categories: [UUID: Category]) -> Entry? {
        guard let e = ledgerEntry() else { return nil }
        let entry: Entry
        if let editing {
            entry = editing
            entry.kind = e.kind
            entry.amount = e.amount
            entry.date = e.date
            entry.accountId = e.accountId
            for s in entry.shares { context.delete(s) }
            entry.shares = []
        } else {
            entry = Entry(kind: e.kind, amount: e.amount, date: e.date, accountId: e.accountId)
            context.insert(entry)
        }
        entry.toAccountId = e.toAccountId
        entry.categoryId = e.categoryId
        entry.forWhom = e.forWhom
        entry.creditType = e.creditType
        entry.personId = e.personId
        entry.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.updatedAt = .now
        for s in e.shares {
            let share = Share(personId: s.personId, amount: s.amount)
            context.insert(share)
            share.entry = entry
        }

        if !isEditing, let id = e.categoryId, let c = categories[id] {
            c.usageCount += 1
            if let p = c.parentId, let parent = categories[p] { parent.usageCount += 1 }
        }
        try? context.save()
        rememberLastUsed()
        return entry
    }

    /// After Save: amount and note clear, date → today, For → Me.
    /// Category and account stay last-used.
    func resetAfterSave() {
        calc = Calculator()
        note = ""
        date = .now
        forWhom = .me
        personId = nil
        splitPeople = []
        splitCustom = false
        customShares = [:]
        creditType = .income
        repaymentPersonId = nil
    }

    // MARK: Last used

    private func rememberLastUsed() {
        if let accountId { defaults.set(accountId.uuidString, forKey: "lastAccountId") }
        if let debitCategoryId { defaults.set(debitCategoryId.uuidString, forKey: "lastDebitCategoryId") }
        if let creditCategoryId { defaults.set(creditCategoryId.uuidString, forKey: "lastCreditCategoryId") }
    }

    private func restoreLastUsed() {
        accountId = defaults.string(forKey: "lastAccountId").flatMap(UUID.init(uuidString:))
        debitCategoryId = defaults.string(forKey: "lastDebitCategoryId").flatMap(UUID.init(uuidString:))
        creditCategoryId = defaults.string(forKey: "lastCreditCategoryId").flatMap(UUID.init(uuidString:))
    }

    /// Fill gaps (first launch, archived account) with sensible defaults.
    func ensureDefaults(accounts: [Account]) {
        if accountId == nil || !accounts.contains(where: { $0.id == accountId }) {
            accountId = accounts.first?.id
        }
        if toAccountId == nil || toAccountId == accountId {
            toAccountId = accounts.first(where: { $0.id != accountId })?.id
        }
    }

    private func load(_ e: Entry) {
        editing = e
        calc = Calculator(paise: e.amount)
        kind = e.kind
        date = e.date
        accountId = e.accountId
        toAccountId = e.toAccountId
        note = e.note
        switch e.kind {
        case .debit:
            debitCategoryId = e.categoryId
            forWhom = e.forWhom ?? .me
            personId = e.personId
            if forWhom == .split {
                let others = e.shares.filter { $0.personId != nil }
                splitPeople = others.compactMap(\.personId)
                customShares = Dictionary(others.compactMap { s in s.personId.map { ($0, s.amount) } },
                                          uniquingKeysWith: { a, _ in a })
                let equal = Ledger.equalShares(total: e.amount, count: others.count + 1)
                splitCustom = Array(equal.dropFirst()) != others.map(\.amount)
            }
        case .credit:
            creditType = e.creditType ?? .income
            creditCategoryId = e.categoryId
            repaymentPersonId = e.personId
        case .transfer:
            break
        }
    }
}
