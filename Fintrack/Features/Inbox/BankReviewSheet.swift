import SwiftUI
import SwiftData

/// The bell on the Add screen: shows how many bank messages wait for review.
struct InboxBell: View {
    let count: Int
    let action: () -> Void

    var body: some View {
        Button {
            Haptics.select()
            action()
        } label: {
            Image(systemName: count > 0 ? "bell.badge" : "bell")
                .scaledFont(16, weight: .semibold)
                .foregroundStyle(Theme.textPrimary)
                .scaledFrame(width: 38, height: 38)
                .background(Theme.elevated, in: Circle())
                .overlay(alignment: .topTrailing) {
                    if count > 0 {
                        Text(count > 9 ? "9+" : "\(count)")
                            .scaledFont(10, weight: .heavy)
                            .foregroundStyle(.black)
                            .padding(.horizontal, 4)
                            .frame(minWidth: 17, minHeight: 17)
                            .background(Color.white, in: Capsule())
                            .offset(x: 4, y: -3)
                    }
                }
                .contentTransition(.symbolEffect(.replace))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Bank messages to review")
        .accessibilityValue(count == 0 ? "None" : "\(count)")
    }
}

/// Bank messages as cards: check the amount, category and account, then
/// Add, Edit first, or Dismiss. Every action can be undone from the toast.
struct BankReviewSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toasts
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    private var inbox = BankInbox.shared
    @State private var suggestions: [UUID: BankSuggestion] = [:]
    @State private var categoryFor: [UUID: UUID] = [:]
    @State private var accountFor: [UUID: UUID] = [:]
    @State private var editing: BankDraft?
    @State private var pasteResult: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    if inbox.items.isEmpty {
                        empty
                    } else {
                        ForEach(inbox.items) { m in
                            card(m).transition(.asymmetric(insertion: .opacity, removal: .move(edge: .leading).combined(with: .opacity)))
                        }
                    }
                }
                .padding(16)
                .animation(Theme.Motion.spring, value: inbox.items)
            }
            .background(Theme.background)
            .navigationTitle("To review")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    PasteButton(payloadType: String.self) { strings in
                        Task { @MainActor in paste(strings.first ?? "") }
                    }
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.circle)
                    .tint(Theme.elevated)
                    .accessibilityLabel("Paste a bank message")
                }
                if inbox.items.count > 1 {
                    ToolbarItem(placement: .primaryAction) {
                        Button("Add all", action: addAll)
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.fontWeight(.bold)
                }
            }
            .alert("Nothing added", isPresented: Binding(get: { pasteResult != nil }, set: { if !$0 { pasteResult = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(pasteResult ?? "")
            }
        }
        .overlay(alignment: .bottom) { ToastView().padding(.bottom, 24) }
        .sheet(item: $editing) { d in
            QuickAddScreen(draft: d) { entry in finishEdit(d.message, entry: entry) }
                .presentationBackground(Theme.background)
        }
        .onAppear { refresh() }
        .onChange(of: inbox.items) { refresh() }
    }

    // MARK: Card

    private func card(_ m: BankMessage) -> some View {
        let category = categories.first { $0.id == categoryId(m) }
        let account = accounts.first { $0.id == accountId(m) }
        let duplicate = suggestions[m.id]?.possibleDuplicate == true

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: "building.columns").scaledFont(12, weight: .bold)
                Text(sourceLine(m)).scaledFont(12, weight: .semibold)
                Spacer()
                Text(m.receivedAt, format: .dateTime.day().month(.abbreviated).hour().minute())
                    .scaledFont(12)
            }
            .foregroundStyle(Theme.textSecondary)

            VStack(alignment: .leading, spacing: 4) {
                Text((m.isCredit ? "+" : "−") + Money.format(m.amount))
                    .scaledFont(34, weight: .bold, design: .rounded)
                    .foregroundStyle(m.isCredit ? Theme.green : Theme.textPrimary)
                Text(partyLine(m)).scaledFont(15, weight: .semibold)
            }

            if duplicate {
                Label("Possible duplicate: an entry with this amount is already saved that day", systemImage: "exclamationmark.triangle.fill")
                    .scaledFont(12, weight: .semibold)
                    .foregroundStyle(Theme.red)
            }

            HStack(spacing: 8) {
                Menu {
                    ForEach(roots(m)) { c in
                        Button { categoryFor[m.id] = c.id } label: {
                            Label(c.name, systemImage: c.id == category?.id ? "checkmark" : (c.symbolName ?? "circle"))
                        }
                    }
                } label: {
                    HStack(spacing: 8) {
                        CategoryBadge(icon: category?.icon ?? CategoryIcon.fallback, color: category?.colorHex ?? 0x8E8E93, size: 26)
                        Text(category?.name ?? "Category").scaledFont(15, weight: .semibold).lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down").scaledFont(11, weight: .bold).foregroundStyle(Theme.textTertiary)
                    }
                    .padding(.horizontal, 10).scaledFrame(height: 40)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
                Menu {
                    ForEach(accounts.filter { $0.archivedAt == nil }) { a in
                        Button { accountFor[m.id] = a.id } label: {
                            Label(a.name, systemImage: a.id == account?.id ? "checkmark" : a.kind.symbol)
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: account?.kind.symbol ?? "creditcard").scaledFont(12, weight: .semibold)
                        Text(account?.name ?? "Account").scaledFont(15, weight: .semibold).lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down").scaledFont(11, weight: .bold).foregroundStyle(Theme.textTertiary)
                    }
                    .padding(.horizontal, 10).scaledFrame(height: 40)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .foregroundStyle(Theme.textPrimary)

            Text(m.text)
                .scaledFont(12).foregroundStyle(Theme.textTertiary)
                .lineLimit(3)

            HStack(spacing: 8) {
                cardButton("Dismiss", filled: false) { dismissMessage(m) }
                    .accessibilityLabel("Dismiss this message")
                cardButton("Edit", filled: false) {
                    editing = BankDraft(message: m, accountId: accountId(m), categoryId: categoryId(m))
                }
                .accessibilityLabel("Edit before adding")
                cardButton("Add", filled: true) { add(m) }
                    .disabled(account == nil)
                    .accessibilityLabel(m.isCredit ? "Add income" : "Add expense")
            }
        }
        .padding(16)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .strokeBorder(duplicate ? Theme.red.opacity(0.5) : Theme.separator))
    }

    private func cardButton(_ title: String, filled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).scaledFont(15, weight: .bold)
                .frame(maxWidth: .infinity).scaledFrame(height: 44)
                .background(filled ? Color.white : Theme.elevated, in: Capsule())
                .foregroundStyle(filled ? Color.black : Theme.textPrimary)
        }
        .buttonStyle(PressableStyle())
    }

    private var empty: some View {
        VStack(spacing: 14) {
            Image(systemName: "bell").scaledFont(34, weight: .light).foregroundStyle(Theme.textSecondary)
            Text("Nothing to review").scaledFont(17, weight: .semibold)
            Text("Bank SMS and emails show up here as cards, ready to add in one tap. Set it up once with a Shortcuts automation, or copy a bank message and tap paste.")
                .scaledFont(15).foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            NavigationLink { BankSettings() } label: {
                Label("Set up bank SMS & email", systemImage: "bolt.badge.automatic")
                    .scaledFont(15, weight: .bold)
                    .padding(.horizontal, 16).scaledFrame(height: 40)
                    .background(Theme.elevated, in: Capsule())
            }
            .foregroundStyle(Theme.textPrimary)
        }
        .padding(.top, 60)
        .padding(.horizontal, 20)
    }

    // MARK: Guesses

    private func refresh() {
        for m in inbox.items where suggestions[m.id] == nil {
            suggestions[m.id] = BankPipeline.suggest(for: m, in: context)
        }
    }

    private var noAccountId: UUID? { accounts.first { $0.kind == .unassigned && $0.archivedAt == nil }?.id }

    /// The user's pick, else the match; a message whose account isn't known
    /// goes to "No account", to sort later.
    private func accountId(_ m: BankMessage) -> UUID? {
        accountFor[m.id] ?? suggestions[m.id]?.accountId ?? noAccountId
    }

    private func categoryId(_ m: BankMessage) -> UUID? {
        categoryFor[m.id] ?? suggestions[m.id]?.categoryId
    }

    private func sourceLine(_ m: BankMessage) -> String {
        let line = [m.bank, m.accountDigits.map { "··\($0)" }].compactMap { $0 }.joined(separator: " ")
        return line.isEmpty ? "Bank message" : line
    }

    private func partyLine(_ m: BankMessage) -> String {
        guard let p = m.party else { return m.isCredit ? "Money received" : "Payment" }
        return m.isCredit ? "From \(p)" : "To \(p)"
    }

    private func roots(_ m: BankMessage) -> [Category] {
        let side: CategorySide = m.isCredit ? .credit : .debit
        return categories.filter { $0.side == side && $0.parentId == nil && $0.archivedAt == nil }
    }

    // MARK: Actions

    private func paste(_ text: String) {
        switch BankPipeline.receive(text, in: context) {
        case .logged(let e, let account):
            Haptics.success()
            toasts.show("Logged \(Money.format(e.amount)) to \(account)")
        case .waiting:
            Haptics.success()
        case .alreadyIn:
            pasteResult = "That message is already in Fintrack."
        case .ignored(let why):
            pasteResult = "\(why). Copy the whole bank SMS or email, with the amount and words like “sent”, “debited”, “Dr.” or “credited”."
        }
    }

    private func add(_ m: BankMessage) {
        let learned = BankInbox.digitsToAccount
        guard let accountId = accountId(m),
              let entry = BankPipeline.save(m, accountId: accountId, categoryId: categoryId(m), in: context) else {
            toasts.show("That couldn't be saved", symbol: "exclamationmark.triangle.fill")
            return
        }
        Haptics.success()
        withAnimation { inbox.remove(m.id) }
        toasts.show("Added \(Money.format(m.amount))", actionTitle: "Undo") { undoAdd([(m, entry)], learned: learned) }
    }

    private func finishEdit(_ m: BankMessage, entry: Entry) {
        let learned = BankInbox.digitsToAccount
        BankPipeline.confirmed(m, accountId: entry.accountId)
        withAnimation { inbox.remove(m.id) }
        toasts.show("Added \(Money.format(entry.amount))", actionTitle: "Undo") { undoAdd([(m, entry)], learned: learned) }
    }

    /// Adds every card as it is, leaving possible duplicates for a closer look.
    private func addAll() {
        let learned = BankInbox.digitsToAccount
        var added: [(BankMessage, Entry)] = []
        var left = 0
        for m in inbox.items {
            guard suggestions[m.id]?.possibleDuplicate != true, let accountId = accountId(m),
                  let entry = BankPipeline.save(m, accountId: accountId, categoryId: categoryId(m), in: context) else {
                left += 1
                continue
            }
            added.append((m, entry))
        }
        guard !added.isEmpty else {
            toasts.show("Only possible duplicates left: check them one by one", symbol: "exclamationmark.triangle.fill")
            return
        }
        Haptics.success()
        withAnimation { for (m, _) in added { inbox.remove(m.id) } }
        let more = left > 0 ? " · \(left) left to check" : ""
        toasts.show("Added \(added.count)\(more)", actionTitle: "Undo") { undoAdd(added, learned: learned) }
    }

    /// Deletes the entries, brings the cards back and forgets the cards learned.
    private func undoAdd(_ pairs: [(BankMessage, Entry)], learned: [String: String]) {
        BankInbox.digitsToAccount = learned
        for (m, entry) in pairs {
            context.delete(entry)
            inbox.restore(m)
        }
        try? context.save()
        Haptics.warning()
    }

    private func dismissMessage(_ m: BankMessage) {
        Haptics.select()
        withAnimation { inbox.remove(m.id) }
        inbox.record(m.text, "Dismissed", skip: true)
        toasts.show("Dismissed", symbol: "xmark.circle.fill", actionTitle: "Undo") {
            inbox.restore(m)
        }
    }
}
