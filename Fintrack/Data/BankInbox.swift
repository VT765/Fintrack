import Foundation
import Observation

/// One line in Settings → Bank SMS & email: what happened to a message.
nonisolated struct BankLogItem: Codable, Identifiable, Hashable, Sendable {
    var id = UUID()
    var date: Date
    /// The start of the message, so the user can tell which one it was.
    var preview: String
    var outcome: String
    /// Ignored or skipped (shown grey) rather than logged or waiting.
    var isSkip: Bool
}

/// Bank messages waiting for review (the bell on the Add screen), the log of
/// every message received, and what Fintrack has learned (card digits →
/// account). Kept in a small JSON file next to the store, not in SwiftData:
/// messages aren't entries until the user adds them.
@Observable
final class BankInbox {
    static let shared = BankInbox()

    private(set) var items: [BankMessage] = []
    private(set) var log: [BankLogItem] = []
    /// Keys (reference or text) of messages already received, newest last.
    private var seen: [String] = []

    private struct Stored: Codable {
        var items: [BankMessage]
        var log: [BankLogItem]
        var seen: [String]
    }

    private let url: URL = {
        let dir = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "bank-inbox.json")
    }()

    init() { reload() }

    /// Reads the file again (a Shortcuts automation may have run while the
    /// app was in the background).
    func reload() {
        guard let data = try? Data(contentsOf: url) else { return }
        if let stored = try? JSONDecoder().decode(Stored.self, from: data) {
            items = stored.items.sorted { $0.receivedAt > $1.receivedAt }
            log = stored.log
            seen = stored.seen
        } else if let list = try? JSONDecoder().decode([BankMessage].self, from: data) {
            items = list.sorted { $0.receivedAt > $1.receivedAt }   // first version: a plain list
        }
    }

    // MARK: Waiting for review

    func add(_ m: BankMessage) {
        items.insert(m, at: 0)
        items.sort { $0.receivedAt > $1.receivedAt }
        save()
    }

    func remove(_ id: UUID) {
        items.removeAll { $0.id == id }
        save()
    }

    /// Undo of Add or Dismiss: the card comes back.
    func restore(_ m: BankMessage) {
        guard !items.contains(where: { $0.id == m.id }) else { return }
        add(m)
    }

    // MARK: Already received

    func hasSeen(_ m: BankMessage) -> Bool { seen.contains(m.key) }

    func markSeen(_ m: BankMessage) {
        guard !seen.contains(m.key) else { return }
        seen.append(m.key)
        if seen.count > 500 { seen.removeFirst(seen.count - 500) }
        save()
    }

    func unmarkSeen(_ m: BankMessage) {
        seen.removeAll { $0 == m.key }
        save()
    }

    // MARK: Log

    func record(_ text: String, _ outcome: String, skip: Bool = false) {
        let preview = String(BankMessageParser.clean(text).prefix(90))
        log.insert(BankLogItem(date: .now, preview: preview, outcome: outcome, isSkip: skip), at: 0)
        if log.count > 40 { log.removeLast(log.count - 40) }
        save()
    }

    func clearLog() {
        log = []
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(Stored(items: items, log: log, seen: seen)) else { return }
        // Readable after the first unlock, like the store: bank messages arrive
        // while the phone is locked, and the strictest protection blocks that.
        try? data.write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    // MARK: Settings and what Fintrack has learned

    /// Add a message straight to History when its account is known and it
    /// isn't a possible duplicate.
    static var autoLog: Bool {
        get { UserDefaults.standard.bool(forKey: "bankAutoLog") }
        set { UserDefaults.standard.set(newValue, forKey: "bankAutoLog") }
    }

    /// "Review in Fintrack" notification when a message waits under the bell.
    static var notify: Bool {
        get { UserDefaults.standard.object(forKey: "bankNotify") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "bankNotify") }
    }

    /// Card or account digits → the account the user confirmed for them.
    static var digitsToAccount: [String: String] {
        get { UserDefaults.standard.dictionary(forKey: "bankDigitsAccount") as? [String: String] ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: "bankDigitsAccount") }
    }

    static func remember(digits: String?, account: UUID) {
        guard let digits else { return }
        digitsToAccount[digits] = account.uuidString
    }
}
