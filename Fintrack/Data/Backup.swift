import Foundation
import SwiftData

/// Versioned JSON backup: fintrack-backup-v2.json. Version 1 files still restore:
/// their old "For" values are turned into shares by `DataUpgrade` afterwards.
enum Backup {
    static let currentVersion = 2

    struct File: Codable {
        var version = Backup.currentVersion
        var exportedAt = Date.now
        var accounts: [AccountDTO]
        var categories: [CategoryDTO]
        var people: [PersonDTO]
        var peopleGroups: [PeopleGroupDTO]?
        var tagGroups: [TagGroupDTO]?
        var tags: [TagDTO]?
        var entries: [EntryDTO]
    }

    struct AccountDTO: Codable {
        var id: UUID, name: String, kind: String, bankCode: String?, openingBalance: Int, sortOrder: Int, archivedAt: Date?, createdAt: Date
    }
    struct CategoryDTO: Codable {
        var id: UUID, name: String, side: String, icon: String, colorHex: Int, parentId: UUID?, sortOrder: Int, pinned: Bool, usageCount: Int, archivedAt: Date?
    }
    struct PersonDTO: Codable {
        var id: UUID, name: String, kind: String, archivedAt: Date?, createdAt: Date
        var groupId: UUID?, paysBackOverride: Bool?
    }
    struct PeopleGroupDTO: Codable {
        var id: UUID, name: String, symbol: String, paysBackByDefault: Bool, isCompany: Bool, sortOrder: Int, archivedAt: Date?, createdAt: Date
    }
    struct TagGroupDTO: Codable {
        var id: UUID, name: String, symbol: String, sortOrder: Int, archivedAt: Date?, createdAt: Date
    }
    struct TagDTO: Codable {
        var id: UUID, name: String, groupId: UUID?, archivedAt: Date?, createdAt: Date
    }
    struct ShareDTO: Codable { var id: UUID, personId: UUID?, amount: Int, mode: String? }
    struct EntryDTO: Codable {
        var id: UUID, kind: String, amount: Int, date: Date, accountId: UUID, toAccountId: UUID?, categoryId: UUID?
        var note: String, forWhom: String?, creditType: String?, personId: UUID?, billId: UUID?
        var createdAt: Date, updatedAt: Date, deletedAt: Date?, shares: [ShareDTO]
        var tagIds: [UUID]?, importBatchId: UUID?
    }

    static func make(_ ctx: ModelContext) throws -> File {
        File(
            accounts: try ctx.fetch(FetchDescriptor<Account>()).map {
                AccountDTO(id: $0.id, name: $0.name, kind: $0.kindRaw, bankCode: $0.bankCode, openingBalance: $0.openingBalance,
                           sortOrder: $0.sortOrder, archivedAt: $0.archivedAt, createdAt: $0.createdAt)
            },
            categories: try ctx.fetch(FetchDescriptor<Category>()).map {
                CategoryDTO(id: $0.id, name: $0.name, side: $0.sideRaw, icon: $0.icon, colorHex: $0.colorHex, parentId: $0.parentId,
                            sortOrder: $0.sortOrder, pinned: $0.pinned, usageCount: $0.usageCount, archivedAt: $0.archivedAt)
            },
            people: try ctx.fetch(FetchDescriptor<Person>()).map {
                PersonDTO(id: $0.id, name: $0.name, kind: $0.kindRaw, archivedAt: $0.archivedAt, createdAt: $0.createdAt,
                          groupId: $0.groupId, paysBackOverride: $0.paysBackOverride)
            },
            peopleGroups: try ctx.fetch(FetchDescriptor<PeopleGroup>()).map {
                PeopleGroupDTO(id: $0.id, name: $0.name, symbol: $0.symbol, paysBackByDefault: $0.paysBackByDefault,
                               isCompany: $0.isCompany, sortOrder: $0.sortOrder, archivedAt: $0.archivedAt, createdAt: $0.createdAt)
            },
            tagGroups: try ctx.fetch(FetchDescriptor<TagGroup>()).map {
                TagGroupDTO(id: $0.id, name: $0.name, symbol: $0.symbol, sortOrder: $0.sortOrder,
                            archivedAt: $0.archivedAt, createdAt: $0.createdAt)
            },
            tags: try ctx.fetch(FetchDescriptor<Tag>()).map {
                TagDTO(id: $0.id, name: $0.name, groupId: $0.groupId, archivedAt: $0.archivedAt, createdAt: $0.createdAt)
            },
            entries: try ctx.fetch(FetchDescriptor<Entry>()).map { e in
                EntryDTO(id: e.id, kind: e.kindRaw, amount: e.amount, date: e.date, accountId: e.accountId, toAccountId: e.toAccountId,
                         categoryId: e.categoryId, note: e.note, forWhom: e.forRaw, creditType: e.creditTypeRaw, personId: e.personId,
                         billId: e.billId, createdAt: e.createdAt, updatedAt: e.updatedAt, deletedAt: e.deletedAt,
                         shares: e.shares.map { ShareDTO(id: $0.id, personId: $0.personId, amount: $0.amount, mode: $0.modeRaw) },
                         tagIds: e.tagIds, importBatchId: e.importBatchId)
            }
        )
    }

    static func encode(_ file: File) throws -> Data {
        let enc = JSONEncoder()
        enc.dateEncodingStrategy = .iso8601
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return try enc.encode(file)
    }

    static func decode(_ data: Data) throws -> File {
        let dec = JSONDecoder()
        dec.dateDecodingStrategy = .iso8601
        let file = try dec.decode(File.self, from: data)
        guard (1...currentVersion).contains(file.version) else { throw CocoaError(.fileReadCorruptFile) }
        return file
    }

    static func writeTemp(_ file: File) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("fintrack-backup-v\(currentVersion).json")
        try encode(file).write(to: url, options: .atomic)
        return url
    }

    static func writeSafetyCopy(_ file: File) throws -> URL {
        let docs = try FileManager.default.url(for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
        let stamp = Date.now.formatted(.iso8601.year().month().day().time(includingFractionalSeconds: false))
            .replacingOccurrences(of: ":", with: "-")
        let url = docs.appendingPathComponent("fintrack-safety-\(stamp).json")
        try encode(file).write(to: url, options: .atomic)
        return url
    }

    static func summary(_ f: File) -> String {
        let live = f.entries.filter { $0.deletedAt == nil }
        let last = live.map(\.date).max().map { " · last entry \($0.formatted(.dateTime.day().month(.abbreviated)))" } ?? ""
        return "\(live.count) entries, \(f.accounts.count) accounts, \(f.people.count) people\(last)"
    }

    static func replace(_ ctx: ModelContext, with f: File) throws {
        try ctx.delete(model: Share.self)
        try ctx.delete(model: Entry.self)
        try ctx.delete(model: Account.self)
        try ctx.delete(model: Category.self)
        try ctx.delete(model: Person.self)
        try ctx.delete(model: PeopleGroup.self)
        try ctx.delete(model: Tag.self)
        try ctx.delete(model: TagGroup.self)
        try ctx.save()

        for a in f.accounts {
            let m = Account(name: a.name, kind: AccountKind(rawValue: a.kind) ?? .cash, bankCode: a.bankCode,
                            openingBalance: a.openingBalance, sortOrder: a.sortOrder)
            m.id = a.id; m.archivedAt = a.archivedAt; m.createdAt = a.createdAt
            ctx.insert(m)
        }
        for c in f.categories {
            let m = Category(name: c.name, side: CategorySide(rawValue: c.side) ?? .debit, icon: c.icon, colorHex: c.colorHex,
                             parentId: c.parentId, sortOrder: c.sortOrder)
            m.id = c.id; m.pinned = c.pinned; m.usageCount = c.usageCount; m.archivedAt = c.archivedAt
            ctx.insert(m)
        }
        for g in f.peopleGroups ?? [] {
            let m = PeopleGroup(name: g.name, symbol: g.symbol, paysBackByDefault: g.paysBackByDefault,
                                isCompany: g.isCompany, sortOrder: g.sortOrder)
            m.id = g.id; m.archivedAt = g.archivedAt; m.createdAt = g.createdAt
            ctx.insert(m)
        }
        for p in f.people {
            let m = Person(name: p.name, kind: PersonKind(rawValue: p.kind) ?? .person, groupId: p.groupId)
            m.id = p.id; m.archivedAt = p.archivedAt; m.createdAt = p.createdAt; m.paysBackOverride = p.paysBackOverride
            ctx.insert(m)
        }
        for g in f.tagGroups ?? [] {
            let m = TagGroup(name: g.name, symbol: g.symbol, sortOrder: g.sortOrder)
            m.id = g.id; m.archivedAt = g.archivedAt; m.createdAt = g.createdAt
            ctx.insert(m)
        }
        for t in f.tags ?? [] {
            let m = Tag(name: t.name, groupId: t.groupId)
            m.id = t.id; m.archivedAt = t.archivedAt; m.createdAt = t.createdAt
            ctx.insert(m)
        }
        for e in f.entries {
            let m = Entry(kind: EntryKind(rawValue: e.kind) ?? .debit, amount: e.amount, date: e.date, accountId: e.accountId)
            m.id = e.id; m.toAccountId = e.toAccountId; m.categoryId = e.categoryId; m.note = e.note
            m.forRaw = e.forWhom; m.creditTypeRaw = e.creditType; m.personId = e.personId; m.billId = e.billId
            m.createdAt = e.createdAt; m.updatedAt = e.updatedAt; m.deletedAt = e.deletedAt
            m.tagIds = e.tagIds ?? []; m.importBatchId = e.importBatchId
            ctx.insert(m)
            for s in e.shares {
                let sm = Share(personId: s.personId, amount: s.amount, mode: .mine)
                sm.id = s.id
                sm.modeRaw = s.mode
                ctx.insert(sm)
                sm.entry = m
            }
        }
        try ctx.save()
        // v1 files: turn old "For" values into shares and fill in groups.
        DataUpgrade.run(ctx)
    }
}
