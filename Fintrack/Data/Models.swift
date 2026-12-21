import Foundation
import SwiftData

enum AccountKind: String, Codable, CaseIterable, Sendable {
    case cash, bank, upi

    var title: String {
        switch self {
        case .cash: "Cash"
        case .bank: "Bank"
        case .upi: "UPI Wallet"
        }
    }

    var symbol: String {
        switch self {
        case .cash: "wallet.bifold"
        case .bank: "building.columns"
        case .upi: "iphone.gen3"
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
    var kindRaw: String
    var archivedAt: Date?
    var createdAt: Date

    init(name: String, kind: PersonKind) {
        self.id = UUID()
        self.name = name
        self.kindRaw = kind.rawValue
        self.createdAt = .now
    }

    var kind: PersonKind {
        get { PersonKind(rawValue: kindRaw) ?? .person }
        set { kindRaw = newValue.rawValue }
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
    var forRaw: String?
    var creditTypeRaw: String?
    var personId: UUID?
    /// Reserved for splitting one bill across categories later.
    var billId: UUID?
    var createdAt: Date
    var updatedAt: Date
    var deletedAt: Date?
    @Relationship(deleteRule: .cascade, inverse: \Share.entry) var shares: [Share] = []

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

    var ledger: LedgerEntry {
        LedgerEntry(id: id, kind: kind, amount: amount, date: date, accountId: accountId,
                    toAccountId: toAccountId, categoryId: categoryId, forWhom: forWhom,
                    creditType: creditType, personId: personId,
                    shares: shares.map { LedgerShare(personId: $0.personId, amount: $0.amount) },
                    isDeleted: deletedAt != nil)
    }

    var myShare: Paise? {
        forWhom == .split ? shares.first(where: { $0.personId == nil })?.amount : nil
    }
}

@Model
final class Share {
    @Attribute(.unique) var id: UUID
    /// nil = me
    var personId: UUID?
    var amount: Int
    var entry: Entry?

    init(personId: UUID?, amount: Paise) {
        self.id = UUID()
        self.personId = personId
        self.amount = amount
    }
}

enum FintrackSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [Account.self, Category.self, Person.self, Entry.self, Share.self]
    }
}

enum FintrackMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] { [FintrackSchemaV1.self] }
    static var stages: [MigrationStage] { [] }
}

extension [Entry] {
    var ledger: [LedgerEntry] { map(\.ledger) }
}
