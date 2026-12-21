import Foundation
import SwiftData

/// Who a debit was paid for, as chosen on the Add screen.
enum PaidFor: Equatable {
    /// All mine.
    case me
    /// One person or company: the whole amount, as "pays me back" or "my treat".
    case person(UUID)
    /// Shared between several people (and usually me).
    case split
}

/// All state of one Quick Add form. The view never does money math itself:
/// shares come from `Ledger`, rules from `Validation`.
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
    var tagIds: [UUID] = []

    // Debit: whose money it was. Always resets to Me after save.
    var paidFor: PaidFor = .me
    var personMode: ShareMode = .paysBack
    var splitPeople: [UUID] = []
    var splitIncludeMe = true
    var splitCustom = false
    /// Custom split: the amount typed for each person. My share is the rest.
    var customShares: [UUID: Paise] = [:]
    var splitModes: [UUID: ShareMode] = [:]

    // Credit
    var creditType: CreditType = .income
    var repaymentPersonId: UUID?

    private(set) var editing: Entry?

    private let defaults = UserDefaults.standard

    init(editing: Entry? = nil) {
        if let e = editing {
            load(e)
        } else {
            restoreLastUsed()
            tagIds = ActiveTags.ids
        }
    }

    /// A new entry filled in from a bank message ("Edit first" on a card).
    init(draft: BankDraft) {
        restoreLastUsed()
        let m = draft.message
        kind = m.isCredit ? .credit : .debit
        calc = Calculator(paise: m.amount)
        date = m.receivedAt
        if let a = draft.accountId { accountId = a }
        if m.isCredit {
            creditType = .income
            creditCategoryId = draft.categoryId ?? creditCategoryId
        } else {
            debitCategoryId = draft.categoryId ?? debitCategoryId
            tagIds = ActiveTags.ids
        }
        note = m.party ?? ""
    }

    var isEditing: Bool { editing != nil }
    var amount: Paise { calc.paise ?? 0 }

    var categoryId: UUID? {
        get {
            switch kind {
            case .debit: debitCategoryId
            case .credit: creditType == .income ? creditCategoryId : nil
            case .transfer, .writeOff: nil
            }
        }
        set {
            switch kind {
            case .debit: debitCategoryId = newValue
            case .credit: creditCategoryId = newValue
            case .transfer, .writeOff: break
            }
        }
    }

    // MARK: Paid for

    func chooseMe() {
        paidFor = .me
    }

    func choose(person: UUID, mode: ShareMode) {
        paidFor = .person(person)
        personMode = mode
    }

    func setSplit(people: [UUID], includeMe: Bool, custom: Bool, amounts: [UUID: Paise], modes: [UUID: ShareMode]) {
        paidFor = .split
        splitPeople = people
        splitIncludeMe = includeMe
        splitCustom = custom
        customShares = amounts
        splitModes = modes
    }

    /// Whose money each part was. Always adds up to `amount` when valid.
    var shares: [LedgerShare] {
        switch paidFor {
        case .me:
            return [LedgerShare(personId: nil, amount: amount, mode: .mine)]
        case .person(let id):
            return [LedgerShare(personId: id, amount: amount, mode: personMode)]
        case .split:
            return QuickAddModel.splitShares(total: amount, people: splitPeople, includeMe: splitIncludeMe,
                                             custom: splitCustom, amounts: customShares, modes: splitModes)
        }
    }

    /// Shares for a split. Custom: each person's typed amount, and I get the rest
    /// (when I'm included). Equal: the total divided evenly.
    static func splitShares(total: Paise, people: [UUID], includeMe: Bool, custom: Bool,
                            amounts: [UUID: Paise], modes: [UUID: ShareMode]) -> [LedgerShare] {
        let mode: (UUID) -> ShareMode = { modes[$0] ?? .paysBack }
        guard custom else {
            return Ledger.equalSplit(total: total, people: people, includeMe: includeMe, mode: mode)
        }
        let others = people.map { LedgerShare(personId: $0, amount: amounts[$0] ?? 0, mode: mode($0)) }
        guard includeMe else { return others }
        let mine = total - others.reduce(0) { $0 + $1.amount }
        return [LedgerShare(personId: nil, amount: mine, mode: .mine)] + others
    }

    // MARK: Building + validating

    func ledgerEntry() -> LedgerEntry? {
        guard let accountId else { return nil }
        var e = LedgerEntry(id: editing?.id ?? UUID(), kind: kind, amount: amount, date: date, accountId: accountId)
        e.tagIds = kind == .transfer ? [] : tagIds
        switch kind {
        case .debit:
            e.categoryId = debitCategoryId
            e.shares = shares
        case .credit:
            e.creditType = creditType
            if creditType == .income { e.categoryId = creditCategoryId }
            else { e.personId = repaymentPersonId }
        case .transfer:
            e.toAccountId = toAccountId
        case .writeOff:
            break
        }
        return e
    }

    func validate() -> ValidationError? {
        guard let e = ledgerEntry() else { return .missingTransferTarget }
        if kind == .debit, paidFor == .split, splitPeople.isEmpty { return .splitNeedsPeople }
        return Validation.validate(e)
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
        entry.forRaw = nil
        entry.creditType = e.creditType
        entry.personId = e.personId
        entry.tagIds = e.tagIds
        entry.note = note.trimmingCharacters(in: .whitespacesAndNewlines)
        entry.updatedAt = .now
        for s in e.shares {
            let share = Share(personId: s.personId, amount: s.amount, mode: s.mode)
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

    /// After Save: amount and note clear, date → today, Paid for → Me, tags → the
    /// active tags. Category and account stay last-used.
    func resetAfterSave() {
        calc = Calculator()
        note = ""
        date = .now
        paidFor = .me
        personMode = .paysBack
        splitPeople = []
        splitIncludeMe = true
        splitCustom = false
        customShares = [:]
        splitModes = [:]
        creditType = .income
        repaymentPersonId = nil
        tagIds = ActiveTags.ids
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
        tagIds = e.tagIds
        switch e.kind {
        case .debit:
            debitCategoryId = e.categoryId
            let shares = e.ledgerShares
            let others = shares.filter { $0.personId != nil }
            if others.isEmpty {
                paidFor = .me
            } else if shares.count == 1, let s = others.first, let id = s.personId {
                paidFor = .person(id)
                personMode = s.mode
            } else {
                let people = others.compactMap(\.personId)
                let includeMe = shares.contains { $0.personId == nil }
                let modes = Dictionary(others.compactMap { s in s.personId.map { ($0, s.mode) } }, uniquingKeysWith: { a, _ in a })
                let amounts = Dictionary(others.compactMap { s in s.personId.map { ($0, s.amount) } }, uniquingKeysWith: { a, _ in a })
                let equal = Ledger.equalSplit(total: e.amount, people: people, includeMe: includeMe) { modes[$0] ?? .paysBack }
                setSplit(people: people, includeMe: includeMe, custom: equal != shares,
                         amounts: amounts, modes: modes)
            }
        case .credit:
            creditType = e.creditType ?? .income
            creditCategoryId = e.categoryId
            repaymentPersonId = e.personId
        case .transfer, .writeOff:
            break
        }
    }
}

/// Tags switched on "active" (e.g. #Goa during a trip) are added to every new entry.
enum ActiveTags {
    private static let key = "activeTagIds"

    static var ids: [UUID] {
        get { (UserDefaults.standard.string(forKey: key) ?? "").split(separator: ",").compactMap { UUID(uuidString: String($0)) } }
        set { UserDefaults.standard.set(newValue.map(\.uuidString).joined(separator: ","), forKey: key) }
    }

    static func isActive(_ id: UUID) -> Bool { ids.contains(id) }

    static func toggle(_ id: UUID) {
        var all = ids
        if let i = all.firstIndex(of: id) { all.remove(at: i) } else { all.append(id) }
        ids = all
    }
}
