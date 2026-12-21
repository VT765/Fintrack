import AppIntents
import SwiftData

// MARK: - Category as something Siri can name

nonisolated struct CategoryEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Category"
    static let defaultQuery = CategoryQuery()

    let id: UUID
    let name: String
    let icon: String

    var displayRepresentation: DisplayRepresentation {
        // Icons are SF Symbol names now; an old emoji icon stays in the title.
        icon.unicodeScalars.allSatisfy(\.isASCII)
            ? DisplayRepresentation(title: "\(name)", image: .init(systemName: icon))
            : DisplayRepresentation(title: "\(icon) \(name)")
    }
}

nonisolated struct CategoryQuery: EntityStringQuery {
    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [CategoryEntity] {
        all().filter { identifiers.contains($0.id) }
    }

    @MainActor
    func suggestedEntities() async throws -> [CategoryEntity] {
        all()
    }

    @MainActor
    func entities(matching string: String) async throws -> [CategoryEntity] {
        let q = string.lowercased()
        return all().filter { $0.name.lowercased().contains(q) }
    }

    /// Every live expense category, most used first.
    @MainActor
    private func all() -> [CategoryEntity] {
        let ctx = Store.container.mainContext
        let debit = CategorySide.debit.rawValue
        let descriptor = FetchDescriptor<Category>(predicate: #Predicate { $0.sideRaw == debit && $0.archivedAt == nil })
        let list = (try? ctx.fetch(descriptor)) ?? []
        return list
            .sorted { $0.usageCount != $1.usageCount ? $0.usageCount > $1.usageCount : $0.sortOrder < $1.sortOrder }
            .map { CategoryEntity(id: $0.id, name: $0.name, icon: $0.icon) }
    }
}

// MARK: - "Hey Siri, add expense in Fintrack"

/// Saves a debit for me straight from Siri or Shortcuts, without opening the app.
/// Account, and category when none is said, are the last ones used; pinned tags apply.
struct AddExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Expense"
    static let description = IntentDescription("Save an expense in Fintrack without opening the app.")

    @Parameter(title: "Amount", description: "Amount in rupees", requestValueDialog: "How much?")
    var amount: Double

    @Parameter(title: "Category")
    var category: CategoryEntity?

    @Parameter(title: "Note")
    var note: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Add ₹\(\.$amount) for \(\.$category)") {
            \.$note
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let paise = Paise((amount * 100).rounded())
        guard paise > 0, paise < 1_000_000_000 else {
            throw $amount.needsValueError("How much did you spend?")
        }
        let ctx = Store.container.mainContext
        let defaults = UserDefaults.standard

        let accounts = (try? ctx.fetch(FetchDescriptor<Account>(sortBy: [SortDescriptor(\.sortOrder)])))?
            .filter { $0.archivedAt == nil } ?? []
        let lastAccount = defaults.string(forKey: "lastAccountId").flatMap(UUID.init(uuidString:))
        guard let account = accounts.first(where: { $0.id == lastAccount }) ?? accounts.first else {
            return .result(dialog: "Add an account in Fintrack first.")
        }

        let categories = (try? ctx.fetch(FetchDescriptor<Category>())) ?? []
        let lastCategory = defaults.string(forKey: "lastDebitCategoryId").flatMap(UUID.init(uuidString:))
        let chosen = categories.first { $0.id == category?.id }
            ?? categories.first { $0.id == lastCategory && $0.archivedAt == nil }
            ?? categories.first { $0.side == .debit && $0.parentId == nil && $0.archivedAt == nil }

        let entry = Entry(kind: .debit, amount: paise, date: .now, accountId: account.id)
        entry.categoryId = chosen?.id
        entry.note = note?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        entry.tagIds = ActiveTags.ids
        guard Validation.validate(entry.ledgerWithShares([LedgerShare(personId: nil, amount: paise, mode: .mine)])) == nil else {
            return .result(dialog: "That couldn't be saved.")
        }
        ctx.insert(entry)
        let share = Share(personId: nil, amount: paise, mode: .mine)
        ctx.insert(share)
        share.entry = entry
        chosen?.usageCount += 1
        try ctx.save()

        let what = chosen.map { " for \($0.name)" } ?? ""
        return .result(dialog: "Saved \(Money.format(paise))\(what).")
    }
}

// MARK: - Open the keypad (for Back Tap, Action button, widgets)

nonisolated struct OpenQuickAddIntent: AppIntent {
    static let title: LocalizedStringResource = "Open Fintrack Keypad"
    static let description = IntentDescription("Opens Fintrack straight on the Add keypad. Use it with Back Tap.")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        AppRouter.shared.openKeypad()
        return .result()
    }
}

// MARK: - Tag as something Shortcuts can ask for

nonisolated struct TagEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Tag"
    static let defaultQuery = TagQuery()
    /// The "No tag" choice, so the question can always be answered.
    static let none = TagEntity(id: UUID(uuidString: "00000000-0000-0000-0000-0000000000AA")!, name: "No tag")

    let id: UUID
    let name: String

    var displayRepresentation: DisplayRepresentation {
        id == Self.none.id
            ? DisplayRepresentation(title: "No tag", image: .init(systemName: "minus.circle"))
            : DisplayRepresentation(title: "#\(name)", image: .init(systemName: "number"))
    }
}

nonisolated struct TagQuery: EntityStringQuery {
    @MainActor
    func entities(for identifiers: [UUID]) async throws -> [TagEntity] {
        all().filter { identifiers.contains($0.id) }
    }

    @MainActor
    func suggestedEntities() async throws -> [TagEntity] { all() }

    @MainActor
    func entities(matching string: String) async throws -> [TagEntity] {
        let q = string.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "# "))
        return all().filter { $0.name.lowercased().contains(q) }
    }

    /// "No tag" first, then pinned tags, then the rest by name.
    @MainActor
    func all() -> [TagEntity] {
        let ctx = Store.container.mainContext
        let tags = ((try? ctx.fetch(FetchDescriptor<Tag>(sortBy: [SortDescriptor(\.name)]))) ?? [])
            .filter { $0.archivedAt == nil }
        let pinned = Set(ActiveTags.ids)
        let ordered = tags.filter { pinned.contains($0.id) } + tags.filter { !pinned.contains($0.id) }
        return [TagEntity.none] + ordered.map { TagEntity(id: $0.id, name: $0.name) }
    }
}

// MARK: - Back Tap: a personal expense, step by step

/// For Back Tap: asks Amount → Category → Tag → Note, then saves a personal
/// expense ("for me") without opening the app. Account is the last one used.
struct AddPersonalExpenseIntent: AppIntent {
    static let title: LocalizedStringResource = "Add Personal Expense"
    static let description = IntentDescription("Asks the amount, category, tag and note, then saves an expense for you. Made for Back Tap.")

    @Parameter(title: "Amount", description: "Amount in rupees", requestValueDialog: "How much?")
    var amount: Double

    @Parameter(title: "Category", requestValueDialog: "Which category?")
    var category: CategoryEntity

    @Parameter(title: "Tag", requestValueDialog: "Which tag?")
    var tag: TagEntity

    @Parameter(title: "Note", requestValueDialog: "Any note? Say “no” to skip.")
    var note: String

    static var parameterSummary: some ParameterSummary {
        Summary("Add ₹\(\.$amount) for me in \(\.$category) with \(\.$tag)") {
            \.$note
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let paise = Paise((amount * 100).rounded())
        guard paise > 0, paise < 1_000_000_000 else {
            throw $amount.needsValueError("How much did you spend?")
        }
        let ctx = Store.container.mainContext
        let accounts = (try? ctx.fetch(FetchDescriptor<Account>(sortBy: [SortDescriptor(\.sortOrder)])))?
            .filter { $0.archivedAt == nil } ?? []
        let lastAccount = UserDefaults.standard.string(forKey: "lastAccountId").flatMap(UUID.init(uuidString:))
        guard let account = accounts.first(where: { $0.id == lastAccount }) ?? accounts.first else {
            return .result(dialog: "Add an account in Fintrack first.")
        }
        let categories = (try? ctx.fetch(FetchDescriptor<Category>())) ?? []
        let chosen = categories.first { $0.id == category.id }

        let text = note.trimmingCharacters(in: .whitespacesAndNewlines)
        let skip = ["no", "none", "skip", "nothing", "no note", "nahi", "-", "."]
        let entry = Entry(kind: .debit, amount: paise, date: .now, accountId: account.id)
        entry.categoryId = chosen?.id
        entry.note = skip.contains(text.lowercased()) ? "" : text
        var tags = ActiveTags.ids
        if tag.id != TagEntity.none.id, !tags.contains(tag.id) { tags.append(tag.id) }
        entry.tagIds = tags
        var check = entry.ledger
        check.shares = [LedgerShare(personId: nil, amount: paise, mode: .mine)]
        guard Validation.validate(check) == nil else {
            return .result(dialog: "That couldn't be saved.")
        }
        ctx.insert(entry)
        let share = Share(personId: nil, amount: paise, mode: .mine)
        ctx.insert(share)
        share.entry = entry
        chosen?.usageCount += 1
        UserDefaults.standard.set(chosen?.id.uuidString, forKey: "lastDebitCategoryId")
        try ctx.save()

        let what = chosen.map { " for \($0.name)" } ?? ""
        return .result(dialog: "Saved \(Money.format(paise))\(what).")
    }
}

// MARK: - Bank messages (Shortcuts automation)

/// Takes the text of a bank SMS and keeps it for review on the Add screen.
/// Set up once in Shortcuts → Automation → Message, with the message as input.
struct ReviewBankMessageIntent: AppIntent {
    static let title: LocalizedStringResource = "Add from Bank Message"
    static let description = IntentDescription("Reads a bank SMS or email. With auto-log on and the account known it goes straight to History; otherwise it waits under the bell on the Add screen and you get a “Review in Fintrack” notification.")

    /// Linked to the automation's input (the SMS or email) automatically, so
    /// the user doesn't have to pick "Shortcut Input" by hand.
    @Parameter(title: "Message", description: "The text of the bank SMS or email",
               inputOptions: String.IntentInputOptions(multiline: true),
               inputConnectionBehavior: .connectToPreviousIntentResult)
    /// Optional so Shortcuts never stops to ask for it: an automation that runs
    /// by itself can't answer. When it's missing, Fintrack says how to link it.
    var message: String?

    static var parameterSummary: some ParameterSummary {
        Summary("Add \(\.$message) to Fintrack")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let message, !message.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            BankPipeline.notLinked()
            return .result(dialog: "No message reached Fintrack. Edit the automation and set Message to Shortcut Input.")
        }
        switch BankPipeline.receive(message, in: Store.container.mainContext) {
        case .logged(let e, let account):
            return .result(dialog: "Logged \(Money.format(e.amount)) to \(account).")
        case .waiting(let m, _):
            return .result(dialog: "\(Money.format(m.amount)) is waiting in Fintrack for review.")
        case .alreadyIn:
            return .result(dialog: "Already in Fintrack.")
        case .ignored(let why):
            return .result(dialog: "Not a payment: \(why.lowercased()).")
        }
    }
}

// MARK: - Phrases Siri knows without any setup

nonisolated struct FintrackShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: AddExpenseIntent(),
            phrases: [
                "Add expense in \(.applicationName)",
                "Add an expense to \(.applicationName)",
                "Log spending in \(.applicationName)",
                "Add \(\.$category) expense in \(.applicationName)",
            ],
            shortTitle: "Add Expense",
            systemImageName: "indianrupeesign.circle"
        )
        AppShortcut(
            intent: AddPersonalExpenseIntent(),
            phrases: ["Add personal expense in \(.applicationName)", "Add my expense in \(.applicationName)"],
            shortTitle: "Add Personal Expense",
            systemImageName: "person.crop.circle.badge.plus"
        )
        AppShortcut(
            intent: OpenQuickAddIntent(),
            phrases: [
                "Open \(.applicationName) keypad",
                "Quick add in \(.applicationName)",
            ],
            shortTitle: "Open Keypad",
            systemImageName: "plus.circle"
        )
        AppShortcut(
            intent: ReviewBankMessageIntent(),
            phrases: ["Add from bank message in \(.applicationName)"],
            shortTitle: "Add from Bank Message",
            systemImageName: "bell.badge"
        )
    }

    static let shortcutTileColor: ShortcutTileColor = .grayBlue
}

private extension Entry {
    /// The ledger form of a new entry, with the shares it is about to get.
    func ledgerWithShares(_ shares: [LedgerShare]) -> LedgerEntry {
        var l = ledger
        l.shares = shares
        return l
    }
}
