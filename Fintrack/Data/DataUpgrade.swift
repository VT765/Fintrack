import Foundation
import SwiftData

/// The one place the app's data store is created, shared by the app and by
/// Siri / Shortcuts intents.
enum Store {
    static let container: ModelContainer = {
        do {
            let schema = Schema(versionedSchema: FintrackSchemaV2.self)
            let inMemory = ProcessInfo.processInfo.arguments.contains("-uiTesting")
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
            let container = try ModelContainer(for: schema, migrationPlan: FintrackMigrationPlan.self,
                                               configurations: config)
            Seed.runIfNeeded(container.mainContext)
            DataUpgrade.run(container.mainContext)
            return container
        } catch {
            fatalError("Could not open the Fintrack store: \(error)")
        }
    }()
}

/// Brings data up to the current model. Safe to run on every launch and after a
/// restore: each step only touches what still needs it.
enum DataUpgrade {
    static func run(_ ctx: ModelContext) {
        let groups = ensurePeopleGroups(ctx)
        ensureTagGroups(ctx)
        assignGroups(ctx, groups: groups)
        upgradeEntries(ctx)
        Seed.migrateIcons(ctx)
        ensureNoAccount(ctx)
        try? ctx.save()
    }

    /// Company (pays back), Friends (pays back), Family (my treat) when no group exists yet.
    @discardableResult
    static func ensurePeopleGroups(_ ctx: ModelContext) -> [PeopleGroup] {
        let existing = (try? ctx.fetch(FetchDescriptor<PeopleGroup>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? []
        guard existing.isEmpty else { return existing }
        let defaults = Seed.peopleGroups.enumerated().map { i, g in
            PeopleGroup(name: g.name, symbol: g.symbol, paysBackByDefault: g.paysBack, isCompany: g.isCompany, sortOrder: i)
        }
        defaults.forEach(ctx.insert)
        return defaults
    }

    /// The "No account" account, for entries whose account isn't known yet.
    static func ensureNoAccount(_ ctx: ModelContext) {
        let all = (try? ctx.fetch(FetchDescriptor<Account>())) ?? []
        guard !all.isEmpty, !all.contains(where: { $0.kind == .unassigned }) else { return }
        ctx.insert(Account(name: "No account", kind: .unassigned, sortOrder: 999))
        try? ctx.save()
    }

    /// Trips, Events, Projects when no tag group exists yet.
    static func ensureTagGroups(_ ctx: ModelContext) {
        let count = (try? ctx.fetchCount(FetchDescriptor<TagGroup>())) ?? 0
        guard count == 0 else { return }
        for (i, g) in Seed.tagGroups.enumerated() {
            ctx.insert(TagGroup(name: g.name, symbol: g.symbol, sortOrder: i))
        }
    }

    /// People without a group: companies → Company; people mostly paid for as a
    /// treat → Family; everyone else → Friends.
    static func assignGroups(_ ctx: ModelContext, groups: [PeopleGroup]) {
        let people = (try? ctx.fetch(FetchDescriptor<Person>(predicate: #Predicate { $0.groupId == nil }))) ?? []
        guard !people.isEmpty else { return }
        let company = groups.first { $0.isCompany } ?? groups.first
        let friends = groups.first { !$0.isCompany && $0.paysBackByDefault } ?? groups.first
        let family = groups.first { !$0.paysBackByDefault } ?? friends

        let legacy = (try? ctx.fetch(FetchDescriptor<Entry>(predicate: #Predicate { $0.forRaw != nil }))) ?? []
        var treats: [UUID: Int] = [:]
        var owes: [UUID: Int] = [:]
        for e in legacy {
            switch e.forWhom {
            case .person?: if let p = e.personId { treats[p, default: 0] += 1 }
            case .lent?: if let p = e.personId { owes[p, default: 0] += 1 }
            case .split?: for p in e.otherPeople { owes[p, default: 0] += 1 }
            default: break
            }
        }
        for p in people {
            if p.kind == .company {
                p.groupId = company?.id
            } else if treats[p.id, default: 0] > owes[p.id, default: 0] {
                p.groupId = family?.id
            } else {
                p.groupId = friends?.id
            }
        }
    }

    /// Entries saved with the old "For" choice get shares (same numbers), then the
    /// old fields are cleared.
    static func upgradeEntries(_ ctx: ModelContext) {
        let legacy = (try? ctx.fetch(FetchDescriptor<Entry>(predicate: #Predicate { $0.forRaw != nil }))) ?? []
        for e in legacy {
            if e.kind == .debit {
                let old = e.shares.map { LedgerShare(personId: $0.personId, amount: $0.amount) }
                let new = LegacyUpgrade.shares(for: e.forWhom, amount: e.amount, personId: e.personId, existing: old)
                for s in e.shares { ctx.delete(s) }
                e.shares = []
                for s in new {
                    let row = Share(personId: s.personId, amount: s.amount, mode: s.mode)
                    ctx.insert(row)
                    row.entry = e
                }
                e.personId = nil
            }
            e.forRaw = nil
        }
    }
}
