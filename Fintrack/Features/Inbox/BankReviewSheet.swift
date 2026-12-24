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
            BoxIcon(symbol: "bell")
                // Rings when a message arrives.
                .symbolEffect(.wiggle, value: count)
                .overlay(alignment: .topTrailing) {
                    if count > 0 {
                        Text(count > 9 ? "9+" : "\(count)")
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(Tone.attention.label)
                            .contentTransition(.numericText())
                            .padding(.horizontal, 4)
                            .frame(minWidth: 17, minHeight: 17)
                            // Never past its own edges, or it would run on into the status bar.
                            .background(Tone.attention.color, ignoresSafeAreaEdges: [])
                            .overlay(Rectangle().stroke(Theme.background, lineWidth: 2))
                            .offset(x: 6, y: -6)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .animation(Theme.Motion.bouncy, value: count)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(ToastCenter.self) private var toasts
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    private var inbox = BankInbox.shared
    @State private var suggestions: [UUID: BankSuggestion] = [:]
    @State private var categoryFor: [UUID: UUID] = [:]
    @State private var accountFor: [UUID: UUID] = [:]
    @State private var editing: BankDraft?
    @State private var pasteResult: String?
    @AppStorage("privacyMode") private var privacy = false

    var body: some View {
        NavigationStack {
            SheetPage(title: "To review", action: inbox.items.count > 1 ? "Add all \(inbox.items.count)" : nil,
                      ground: Theme.background, perform: addAll) {
                ScrollView {
                    VStack(spacing: 16) {
                        if inbox.items.isEmpty {
                            empty
                        } else {
                            ForEach(inbox.items) { m in
                                card(m).transition(reduceMotion ? .opacity
                                    : .asymmetric(insertion: .opacity, removal: .move(edge: .leading).combined(with: .opacity)))
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 16)
                    .animation(Theme.Motion.spring, value: inbox.items)
                }
            } extra: {
                PasteButton(payloadType: String.self) { strings in
                    Task { @MainActor in paste(strings.first ?? "") }
                }
                .labelStyle(.iconOnly)
                .buttonBorderShape(.roundedRectangle(radius: 0))
                .tint(Theme.elevated)
                .accessibilityLabel("Paste a bank message")
            }
            .toolbar(.hidden, for: .navigationBar)
            .alert("Nothing added", isPresented: Binding(get: { pasteResult != nil }, set: { if !$0 { pasteResult = nil } })) {
                Button("OK", role: .cancel) {}
            } message: {
                Text(pasteResult ?? "")
            }
        }
        .environment(\.barRoom, 0)
        .presentationBackground(Theme.background)
        .overlay(alignment: .bottom) { ToastView().padding(.bottom, inbox.items.count > 1 ? 84 : 24) }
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

        return VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 7) {
                Image(systemName: "building.columns").font(.caption.weight(.semibold))
                Text(sourceLine(m)).caps()
                Spacer()
                Text(m.receivedAt, format: .dateTime.day().month(.abbreviated).hour().minute())
                    .font(.caption)
            }
            .foregroundStyle(Theme.textSecondary)

            VStack(alignment: .leading, spacing: 4) {
                AmountText(paise: m.amount, sign: m.isCredit ? .always : .negative, size: 36,
                           color: m.isCredit ? Theme.credit : Theme.textPrimary, hero: true, isPrivate: m.isCredit)
                Text(partyLine(m)).font(.subheadline.weight(.semibold))
            }

            if duplicate {
                Label("Possible duplicate: an entry with this amount is already saved that day", systemImage: "exclamationmark.triangle")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.attention)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Tone.attention.tile)
            }

            HStack(spacing: 8) {
                Menu {
                    ForEach(roots(m)) { c in
                        Button { categoryFor[m.id] = c.id } label: {
                            Label(c.name, systemImage: c.id == category?.id ? "checkmark" : (c.symbolName ?? "circle"))
                        }
                    }
                } label: {
                    picker(category?.name ?? "Category") {
                        CategoryGlyph(icon: category?.icon ?? CategoryIcon.fallback, tint: Theme.textSecondary, size: 16)
                    }
                }
                Menu {
                    ForEach(accounts.filter { $0.archivedAt == nil }) { a in
                        Button { accountFor[m.id] = a.id } label: {
                            Label(a.name, systemImage: a.id == account?.id ? "checkmark" : a.kind.symbol)
                        }
                    }
                } label: {
                    picker(account?.name ?? "Account") {
                        Image(systemName: account?.kind.symbol ?? "creditcard").font(.system(size: 14))
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            }

            // Banks like to add the balance to their messages, so in privacy mode the text goes.
            if !privacy {
                Text(m.text)
                    .font(.caption).foregroundStyle(Theme.textSecondary)
                    .lineLimit(3)
            }

            HStack(spacing: 8) {
                Button("Dismiss") { dismissMessage(m) }
                    .buttonStyle(OutlineStyle(tint: Theme.textSecondary, height: 44))
                    .accessibilityLabel("Dismiss this message")
                Button("Edit") {
                    editing = BankDraft(message: m, accountId: accountId(m), categoryId: categoryId(m))
                }
                .buttonStyle(OutlineStyle(tint: Theme.edit, height: 44))
                .accessibilityLabel("Edit before adding")
                Button { add(m) } label: {
                    Text("Add").font(.subheadline.weight(.bold)).fitsBox().frame(maxWidth: .infinity).frame(height: 44 - Theme.depth)
                }
                .buttonStyle(BlockStyle())
                .disabled(account == nil)
                .accessibilityLabel(m.isCredit ? "Add income" : "Add expense")
            }
        }
        .padding(16)
        .background(Theme.surface)
        .overlay(Rectangle().strokeBorder(duplicate ? Theme.attention.opacity(0.6) : Theme.separator).allowsHitTesting(false))
    }

    /// A box that opens a menu: an icon, the choice, and the arrows that say it can change.
    private func picker<I: View>(_ title: String, @ViewBuilder icon: () -> I) -> some View {
        HStack(spacing: 8) {
            icon().frame(width: 20)
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary).lineLimit(1)
            Spacer(minLength: 0)
            Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(Theme.textTertiary)
        }
        .fitsBox()
        .padding(.horizontal, 10)
        .frame(height: 44)
        .overlay(Rectangle().strokeBorder(Theme.outline))
        .contentShape(Rectangle())
    }

    private var empty: some View {
        VStack(spacing: 4) {
            EmptyState(symbol: "bell", title: "Nothing to review",
                       message: "Bank SMS and emails show up here as cards, ready to add in one tap. Set it up once with a Shortcuts automation, or copy a bank message and tap paste.")
            NavigationLink { BankSettings() } label: { MainLabel(title: "Set up bank SMS & email") }
                .buttonStyle(BlockStyle())
        }
        .padding(.top, 20)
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
            toasts.show("That couldn't be saved", symbol: "exclamationmark")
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
            toasts.show("Only possible duplicates left", symbol: "exclamationmark")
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
        toasts.show("Dismissed", symbol: "xmark", actionTitle: "Undo") {
            inbox.restore(m)
        }
    }
}
