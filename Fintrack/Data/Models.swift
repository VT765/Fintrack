import Foundation
import SwiftData

enum AccountKind: String, Codable, CaseIterable, Sendable {
    case cash, bank, upi
    /// "No account": a holding place for entries whose account isn't known yet
    /// (a mis-entry, a bank message without a bank). Left out of the total
    /// balance; move each entry to its real account later.
    case unassigned

    /// The kinds a user can pick when making an account.
    static let pickable: [AccountKind] = [.cash, .bank, .upi]

    var title: String {
        switch self {
        case .cash: "Cash"
        case .bank: "Bank"
        case .upi: "UPI Wallet"
        case .unassigned: "No account"
        }
    }

    var symbol: String {
        switch self {
        case .cash: "wallet.bifold"
        case .bank: "building.columns"
        case .upi: "iphone.gen3"
        case .unassigned: "tray"
        }
    }
}

enum CategorySide: String, Codable, CaseIterable, Sendable {
    case debit, credit
}

@Model
final class Account {
    @Attribute(.unique) var id: UUID
    var name: String
    var kindRaw: String
    var bankCode: String?
    var openingBalance: Int
    var sortOrder: Int
    var archivedAt: Date?
    var createdAt: Date

    init(name: String, kind: AccountKind, bankCode: String? = nil, openingBalance: Paise = 0, sortOrder: Int = 0) {
        self.id = UUID()
        self.name = name
        self.kindRaw = kind.rawValue
        self.bankCode = bankCode
        self.openingBalance = openingBalance
        self.sortOrder = sortOrder
        self.createdAt = .now
    }

    var kind: AccountKind {
        get { AccountKind(rawValue: kindRaw) ?? .cash }
        set { kindRaw = newValue.rawValue }
    }
}

@Model
final class Category {
    @Attribute(.unique) var id: UUID
    var name: String
    var sideRaw: String
    var icon: String
    var colorHex: Int
    var parentId: UUID?
    var sortOrder: Int
    var pinned: Bool
    var usageCount: Int
    var archivedAt: Date?

    init(name: String, side: CategorySide, icon: String, colorHex: Int, parentId: UUID? = nil, sortOrder: Int = 0) {
        self.id = UUID()
        self.name = name
        self.sideRaw = side.rawValue
        self.icon = icon
        self.colorHex = colorHex
        self.parentId = parentId
        self.sortOrder = sortOrder
        self.pinned = false
        self.usageCount = 0
    }

    var side: CategorySide {
        get { CategorySide(rawValue: sideRaw) ?? .debit }
        set { sideRaw = newValue.rawValue }
    }
}

@Model
final class Person {
    @Attribute(.unique) var id: UUID
    var name: String
    /// person or company: only changes the avatar.
    var kindRaw: String
    var archivedAt: Date?
    var createdAt: Date
    var groupId: UUID?
    /// nil = use the group's default.
    var paysBackOverride: Bool?

    init(name: String, kind: PersonKind, groupId: UUID? = nil) {
        self.id = UUID()
        self.name = name
        self.kindRaw = kind.rawValue
        self.createdAt = .now
        self.groupId = groupId
    }

    var kind: PersonKind {
        get { PersonKind(rawValue: kindRaw) ?? .person }
        set { kindRaw = newValue.rawValue }
    }
}

/// A user-named group of people or companies (Company, Friends, Family…).
/// Its default decides whether paying for someone in it is "pays me back" or "my treat".
@Model
final class PeopleGroup {
    @Attribute(.unique) var id: UUID
    var name: String
    var symbol: String
    var paysBackByDefault: Bool
    /// People added to this group are companies (briefcase avatar).
    var isCompany: Bool
    var sortOrder: Int
    var archivedAt: Date?
    var createdAt: Date

    init(name: String, symbol: String, paysBackByDefault: Bool, isCompany: Bool = false, sortOrder: Int = 0) {
        self.id = UUID()
        self.name = name
        self.symbol = symbol
        self.paysBackByDefault = paysBackByDefault
        self.isCompany = isCompany
        self.sortOrder = sortOrder
        self.createdAt = .now
    }
}

/// A user-named group of labels (Trips, Events, Projects…).
@Model
final class TagGroup {
    @Attribute(.unique) var id: UUID
    var name: String
    var symbol: String
    var sortOrder: Int
    var archivedAt: Date?
    var createdAt: Date

    init(name: String, symbol: String, sortOrder: Int = 0) {
        self.id = UUID()
        self.name = name
        self.symbol = symbol
        self.sortOrder = sortOrder
        self.createdAt = .now
    }
}

/// A label like #Goa. Tags never change any money numbers.
@Model
final class Tag {
    @Attribute(.unique) var id: UUID
    var name: String
    var groupId: UUID?
    var archivedAt: Date?
    var createdAt: Date

    init(name: String, groupId: UUID?) {
        self.id = UUID()
        self.name = name
        self.groupId = groupId
        self.createdAt = .now
    }
}

@Model
final class Entry {
    @Attribute(.unique) var id: UUID
    var kindRaw: String
    var amount: Int
    var date: Date
    var accountId: UUID
    var toAccountId: UUID?
    var categoryId: UUID?
    var note: String
    /// The old single "For" choice. Only set on data saved before shares existed;
    /// `DataUpgrade` turns it into shares and clears it.
    var forRaw: String?
    var creditTypeRaw: String?
    /// Credit · repayment: who paid back. Write-off: whose balance it closes.
    var personId: UUID?
    /// Reserved for splitting one bill across categories later.
    var billId: UUID?
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?
    @Relationship(deleteRule: .cascade, inverse: \Share.entry) var shares: [Share] = []
    /// Tag ids, comma separated.
    var tagIdsRaw: String = ""
    /// Set on entries created by one spreadsheet import, so it can be undone.
    var importBatchId: UUID?

    init(kind: EntryKind, amount: Paise, date: Date, accountId: UUID) {
        self.id = UUID()
        self.kindRaw = kind.rawValue
        self.amount = amount
        self.date = date
        self.accountId = accountId
        self.note = ""
        self.createdAt = .now
        self.updatedAt = .now
    }

    var kind: EntryKind {
        get { EntryKind(rawValue: kindRaw) ?? .debit }
        set { kindRaw = newValue.rawValue }
    }

    var forWhom: ForWhom? {
        get { forRaw.flatMap(ForWhom.init(rawValue:)) }
        set { forRaw = newValue?.rawValue }
    }

    var creditType: CreditType? {
        get { creditTypeRaw.flatMap(CreditType.init(rawValue:)) }
        set { creditTypeRaw = newValue?.rawValue }
    }

    var tagIds: [UUID] {
        get { tagIdsRaw.split(separator: ",").compactMap { UUID(uuidString: String($0)) } }
        set { tagIdsRaw = newValue.map(\.uuidString).joined(separator: ",") }
    }

    var ledgerShares: [LedgerShare] {
        shares.map { LedgerShare(personId: $0.personId, amount: $0.amount, mode: $0.mode) }
            .sorted { ($0.personId == nil ? 0 : 1) < ($1.personId == nil ? 0 : 1) }
    }

    var ledger: LedgerEntry {
        LedgerEntry(id: id, kind: kind, amount: amount, date: date, accountId: accountId,
                    toAccountId: toAccountId, categoryId: categoryId, creditType: creditType,
                    personId: personId, shares: ledgerShares, tagIds: tagIds,
                    isDeleted: deletedAt != nil)
    }

    /// The people this entry was paid for (not me).
    var otherPeople: [UUID] { shares.compactMap(\.personId) }

    /// My share when it is only part of the amount; nil when the whole amount is mine.
    var partialMyShare: Paise? {
        guard kind == .debit else { return nil }
        let mine = ledger.mySpending
        return mine == amount ? nil : mine
    }
}

@Model
final class Share {
    @Attribute(.unique) var id: UUID
    /// nil = me
    var personId: UUID?
    var amount: Int
    var entry: Entry?
    /// nil on old rows: me → mine, a person → pays back.
    var modeRaw: String?

    init(personId: UUID?, amount: Paise, mode: ShareMode) {
        self.id = UUID()
        self.personId = personId
        self.amount = amount
        self.modeRaw = mode.rawValue
    }

    var mode: ShareMode {
        get { modeRaw.flatMap(ShareMode.init(rawValue:)) ?? (personId == nil ? .mine : .paysBack) }
        set { modeRaw = newValue.rawValue }
    }
}

// MARK: - Schema versions

/// Version 2: shares with modes, people groups, tags.
enum FintrackSchemaV2: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(2, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [Account.self, Category.self, Person.self, PeopleGroup.self, Tag.self, TagGroup.self, Entry.self, Share.self]
    }
}

enum FintrackMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [FintrackSchemaV1.self, FintrackSchemaV2.self] }
    /// Only new models and optional or defaulted fields were added, so the store
    /// migrates in place. `DataUpgrade` then turns old "For" values into shares.
    static var stages: [MigrationStage] {
        [.lightweight(fromVersion: FintrackSchemaV1.self, toVersion: FintrackSchemaV2.self)]
    }
}

extension [Entry] {
    var ledger: [LedgerEntry] { map(\.ledger) }
}
