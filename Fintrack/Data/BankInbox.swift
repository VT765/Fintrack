import Foundation
import Observation

/// Bank messages waiting for review (the bell on the Add screen). Kept in a
/// small JSON file next to the store, not in SwiftData: they aren't entries
/// until the user adds them, and this keeps the data model unchanged.
@Observable
final class BankInbox {
    static let shared = BankInbox()

    private(set) var items: [BankMessage] = []

    private let url: URL = {
        let dir = URL.applicationSupportDirectory
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appending(path: "bank-inbox.json")
    }()

    init() { reload() }

    /// Reads the file again (a Shortcuts automation may have added a message
    /// while the app was in the background).
    func reload() {
        guard let data = try? Data(contentsOf: url),
              let list = try? JSONDecoder().decode([BankMessage].self, from: data) else { return }
        items = list.sorted { $0.receivedAt > $1.receivedAt }
    }

    /// Reads `text` as a bank message and keeps it for review. Returns nil when
    /// it isn't a payment, or the same message is already waiting.
    @discardableResult
    func add(text: String, at date: Date = .now) -> BankMessage? {
        reload()
        guard let m = BankMessageParser.parse(text, receivedAt: date) else { return nil }
        guard !items.contains(where: { $0.text == m.text }) else { return nil }
        items.insert(m, at: 0)
        save()
        return m
    }

    func remove(_ id: UUID) {
        items.removeAll { $0.id == id }
        save()
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        try? data.write(to: url, options: [.atomic, .completeFileProtection])
    }
}
