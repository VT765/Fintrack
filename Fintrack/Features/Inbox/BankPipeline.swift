import Foundation
import SwiftData
import UserNotifications

/// What Fintrack would do with a bank message: its best guess at the
/// account and category, and whether it looks already saved.
struct BankSuggestion {
    var accountId: UUID?
    var categoryId: UUID?
    var possibleDuplicate: Bool
}

/// From bank message to entry. Used by the Shortcuts action (in the
/// background) and by the review cards, so both decide the same way.
enum BankPipeline {
    enum Outcome {
        case logged(Entry, accountName: String)
        case waiting(BankMessage, duplicate: Bool)
        case alreadyIn
        case ignored(String)
    }

    /// A message arrives from Shortcuts: ignore it, log it, or keep it for review.
    static func receive(_ text: String, in context: ModelContext, inbox: BankInbox = .shared) -> Outcome {
        inbox.reload()
        let m: BankMessage
        switch BankMessageParser.read(text) {
        case .ignored(let why):
            inbox.record(text, "Ignored: \(why)", skip: true)
            return .ignored(why)
        case .payment(let read):
            m = read
        }
        if inbox.hasSeen(m) {
            inbox.record(text, "Skipped: already in Fintrack", skip: true)
            return .alreadyIn
        }
        inbox.markSeen(m)

        let s = suggest(for: m, in: context)
        if BankInbox.autoLog, let accountId = s.accountId, !s.possibleDuplicate,
           let entry = save(m, accountId: accountId, categoryId: s.categoryId, in: context) {
            let name = account(accountId, in: context)?.name ?? "account"
            inbox.record(text, "Logged \(Money.format(m.amount)) to \(name)")
            return .logged(entry, accountName: name)
        }
        inbox.add(m)
        let why = s.possibleDuplicate ? " · possible duplicate" : (s.accountId == nil ? " · account not known" : "")
        inbox.record(text, "Waiting for review\(why)")
        notify(m)
        return .waiting(m, duplicate: s.possibleDuplicate)
    }

    // MARK: Guesses

    static func suggest(for m: BankMessage, in context: ModelContext) -> BankSuggestion {
        BankSuggestion(accountId: matchAccount(m, in: context),
                       categoryId: guessCategory(m, in: context),
                       possibleDuplicate: isPossibleDuplicate(m, in: context))
    }

    /// 1. the account last confirmed for these digits, 2. a bank account named
    /// after the bank, 3. the only bank account when the message names no bank.
    /// Nil when none fits.
    static func matchAccount(_ m: BankMessage, in context: ModelContext) -> UUID? {
        let live = ((try? context.fetch(FetchDescriptor<Account>(sortBy: [SortDescriptor(\.sortOrder)]))) ?? [])
            .filter { $0.archivedAt == nil && $0.kind != .unassigned }
        if let digits = m.accountDigits, let id = BankInbox.digitsToAccount[digits].flatMap(UUID.init(uuidString:)),
           live.contains(where: { $0.id == id }) {
            return id
        }
        if let bank = m.bank?.lowercased() {
            // A bank you have no account for isn't guessed: it waits under "No account".
            return live.first { $0.bankCode?.lowercased() == bank || $0.name.lowercased().contains(bank) }?.id
        }
        let banks = live.filter { $0.kind == .bank }
        return banks.count == 1 ? banks[0].id : nil
    }

    /// The category used most for the same payee before ("Swiggy" → Food),
    /// else a keyword guess, else the last one used.
    static func guessCategory(_ m: BankMessage, in context: ModelContext) -> UUID? {
        let categories = ((try? context.fetch(FetchDescriptor<Category>())) ?? []).filter { $0.archivedAt == nil }
        let live = Set(categories.map(\.id))
        let kindRaw = (m.isCredit ? EntryKind.credit : .debit).rawValue

        if let party = m.party?.lowercased(), !party.isEmpty {
            var d = FetchDescriptor<Entry>(predicate: #Predicate { $0.kindRaw == kindRaw && $0.deletedAt == nil },
                                           sortBy: [SortDescriptor(\.date, order: .reverse)])
            d.fetchLimit = 1500
            let past = (try? context.fetch(d)) ?? []
            var counts: [UUID: Int] = [:]
            for e in past {
                let note = e.note.lowercased()
                guard !note.isEmpty, note.contains(party) || party.contains(note),
                      let c = e.categoryId, live.contains(c) else { continue }
                counts[c, default: 0] += 1
            }
            if let best = counts.max(by: { $0.value < $1.value })?.key { return best }
        }

        let names = categories.map { ImportName(id: $0.id, name: $0.name, side: $0.side, parentId: $0.parentId) }
        if let id = ImportMapper.category(named: "", description: m.party ?? m.text,
                                          kind: m.isCredit ? .credit : .debit, categories: names) {
            return id
        }
        let side: CategorySide = m.isCredit ? .credit : .debit
        let roots = categories.filter { $0.side == side && $0.parentId == nil }.sorted { $0.sortOrder < $1.sortOrder }
        let key = m.isCredit ? "lastCreditCategoryId" : "lastDebitCategoryId"
        let last = UserDefaults.standard.string(forKey: key).flatMap(UUID.init(uuidString:))
        return roots.first { $0.id == last }?.id ?? roots.first { $0.name.hasPrefix("Other") }?.id ?? roots.first?.id
    }

    /// An entry with the same day, amount and type already exists.
    static func isPossibleDuplicate(_ m: BankMessage, in context: ModelContext) -> Bool {
        let kindRaw = (m.isCredit ? EntryKind.credit : .debit).rawValue
        let amount = m.amount
        let start = Calendar.current.startOfDay(for: m.receivedAt)
        let end = Calendar.current.date(byAdding: .day, value: 1, to: start) ?? m.receivedAt
        let d = FetchDescriptor<Entry>(predicate: #Predicate {
            $0.kindRaw == kindRaw && $0.amount == amount && $0.deletedAt == nil && $0.date >= start && $0.date < end
        })
        return ((try? context.fetchCount(d)) ?? 0) > 0
    }

    static func account(_ id: UUID, in context: ModelContext) -> Account? {
        try? context.fetch(FetchDescriptor<Account>(predicate: #Predicate { $0.id == id })).first
    }

    // MARK: Save

    /// Saves the message as it is: an expense for me, or income. Remembers
    /// the card digits → account for next time.
    @discardableResult
    static func save(_ m: BankMessage, accountId: UUID, categoryId: UUID?, in context: ModelContext) -> Entry? {
        let entry = Entry(kind: m.isCredit ? .credit : .debit, amount: m.amount, date: m.receivedAt, accountId: accountId)
        entry.categoryId = categoryId
        entry.note = m.party ?? ""
        var shares: [LedgerShare] = []
        if m.isCredit {
            entry.creditType = .income
        } else {
            shares = [LedgerShare(personId: nil, amount: m.amount, mode: .mine)]
            entry.tagIds = ActiveTags.ids
        }
        var check = entry.ledger
        check.shares = shares
        guard Validation.validate(check) == nil else { return nil }
        context.insert(entry)
        for s in shares {
            let share = Share(personId: s.personId, amount: s.amount, mode: s.mode)
            context.insert(share)
            share.entry = entry
        }
        if let categoryId,
           let c = try? context.fetch(FetchDescriptor<Category>(predicate: #Predicate { $0.id == categoryId })).first {
            c.usageCount += 1
        }
        try? context.save()
        confirmed(m, accountId: accountId)
        return entry
    }

    /// The user (or auto-log) settled on this account for the message.
    static func confirmed(_ m: BankMessage, accountId: UUID) {
        BankInbox.shared.markSeen(m)
        BankInbox.remember(digits: m.accountDigits, account: accountId)
    }

    // MARK: Notification

    static func notify(_ m: BankMessage) {
        guard BankInbox.notify else { return }
        let content = UNMutableNotificationContent()
        content.title = "Review in Fintrack"
        let who = m.party.map { m.isCredit ? " from \($0)" : " to \($0)" } ?? ""
        let source = [m.bank, m.accountDigits.map { "··\($0)" }].compactMap { $0 }.joined(separator: " ")
        content.body = "\(Money.format(m.amount)) \(m.isCredit ? "received" : "paid")\(who)" + (source.isEmpty ? "" : " · \(source)")
        content.sound = .default
        content.userInfo = ["open": "bankInbox"]
        let request = UNNotificationRequest(identifier: m.id.uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }

    /// The automation ran without the message: its Message field isn't
    /// linked to Shortcut Input. Logged, and said in a notification.
    static func notLinked() {
        BankInbox.shared.reload()
        BankInbox.shared.record("(no message)", "Not linked: set Message to Shortcut Input", skip: true)
        let content = UNMutableNotificationContent()
        content.title = "Fintrack didn't get the message"
        content.body = "Open Shortcuts → Automation, tap the Fintrack action's Message and choose Shortcut Input."
        content.sound = .default
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "bank-not-linked", content: content, trigger: nil))
    }

    /// Asks once for permission to show "Review in Fintrack".
    static func askForNotifications() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }
}

/// Opens the bell list when a "Review in Fintrack" notification is tapped.
final class NotificationRouter: NSObject, UNUserNotificationCenterDelegate {
    static let shared = NotificationRouter()

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            didReceive response: UNNotificationResponse) async {
        let open = response.notification.request.content.userInfo["open"] as? String
        guard open == "bankInbox" else { return }
        await MainActor.run { AppRouter.shared.openBankInbox() }
    }

    nonisolated func userNotificationCenter(_ center: UNUserNotificationCenter,
                                            willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }
}
