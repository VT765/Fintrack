import Foundation
import SwiftData

/// Version 1 of the store, frozen exactly as it shipped (before shares had modes,
/// people had groups, and tags existed). SwiftData compares this shape with the
/// store on disk to know it must migrate. Never edit these models.
enum FintrackSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [Account.self, Category.self, Person.self, Entry.self, Share.self]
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

        init(id: UUID, name: String, kindRaw: String, openingBalance: Int, sortOrder: Int, createdAt: Date) {
            self.id = id
            self.name = name
            self.kindRaw = kindRaw
            self.openingBalance = openingBalance
            self.sortOrder = sortOrder
            self.createdAt = createdAt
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

        init(id: UUID, name: String, sideRaw: String, icon: String, colorHex: Int, sortOrder: Int) {
            self.id = id
            self.name = name
            self.sideRaw = sideRaw
            self.icon = icon
            self.colorHex = colorHex
            self.sortOrder = sortOrder
            self.pinned = false
            self.usageCount = 0
        }
    }

    @Model
    final class Person {
        @Attribute(.unique) var id: UUID
        var name: String
        var kindRaw: String
        var archivedAt: Date?
        var createdAt: Date

        init(id: UUID, name: String, kindRaw: String, createdAt: Date) {
            self.id = id
            self.name = name
            self.kindRaw = kindRaw
            self.createdAt = createdAt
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
        var billId: UUID?
        var createdAt: Date
        var updatedAt: Date
        var deletedAt: Date?
        @Relationship(deleteRule: .cascade, inverse: \Share.entry) var shares: [Share] = []

        init(id: UUID, kindRaw: String, amount: Int, date: Date, accountId: UUID) {
            self.id = id
            self.kindRaw = kindRaw
            self.amount = amount
            self.date = date
            self.accountId = accountId
            self.note = ""
            self.createdAt = .now
            self.updatedAt = .now
        }
    }

    @Model
    final class Share {
        @Attribute(.unique) var id: UUID
        var personId: UUID?
        var amount: Int
        var entry: Entry?

        init(id: UUID, personId: UUID?, amount: Int) {
            self.id = id
            self.personId = personId
            self.amount = amount
        }
    }
}
