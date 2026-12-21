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
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
                .frame(width: 38, height: 38)
                .background(Theme.elevated, in: Circle())
                .overlay(alignment: .topTrailing) {
                    if count > 0 {
                        Text(count > 9 ? "9+" : "\(count)")
                            .font(.system(size: 10, weight: .heavy))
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

/// Bank messages as cards: check the amount, pick a category and account,
/// then Add (saved for me, or as income) or Skip.
struct BankReviewSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toasts
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query(sort: \Category.sortOrder) private var categories: [Category]

    private var inbox = BankInbox.shared
    @State private var categoryFor: [UUID: UUID] = [:]
    @State private var accountFor: [UUID: UUID] = [:]
    @State private var pasteFailed = false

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
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.fontWeight(.bold)
                }
            }
            .alert("No payment found", isPresented: $pasteFailed) {
                Button("OK", role: .cancel) {}
            } message: {
                Text("Copy the whole bank SMS (with the amount and “debited” or “credited”), then paste again.")
            }
        }
    }

    // MARK: Card

    private func card(_ m: BankMessage) -> some View {
        let category = categories.first { $0.id == (categoryFor[m.id] ?? guessCategory(m)) }
        let account = accounts.first { $0.id == (accountFor[m.id] ?? guessAccount(m)) }

        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Image(systemName: "building.columns").font(.caption.weight(.bold))
                Text(sourceLine(m)).font(.caption.weight(.semibold))
                Spacer()
                Text(m.receivedAt, format: .dateTime.day().month(.abbreviated).hour().minute())
                    .font(.caption)
            }
            .foregroundStyle(Theme.textSecondary)

            VStack(alignment: .leading, spacing: 4) {
                Text((m.isCredit ? "+" : "−") + Money.format(m.amount))
                    .font(Theme.Font.amount(34, weight: .bold))
                    .foregroundStyle(m.isCredit ? Theme.green : Theme.textPrimary)
                Text(partyLine(m)).font(.subheadline.weight(.semibold))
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
                        Text(category?.name ?? "Category").font(.subheadline.weight(.semibold)).lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.bold)).foregroundStyle(Theme.textTertiary)
                    }
                    .padding(.horizontal, 10).frame(height: 40)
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
                        Image(systemName: account?.kind.symbol ?? "creditcard").font(.caption.weight(.semibold))
                        Text(account?.name ?? "Account").font(.subheadline.weight(.semibold)).lineLimit(1)
                        Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.bold)).foregroundStyle(Theme.textTertiary)
                    }
                    .padding(.horizontal, 10).frame(height: 40)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.elevated, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                }
            }
            .foregroundStyle(Theme.textPrimary)

            Text(m.text)
                .font(.caption).foregroundStyle(Theme.textTertiary)
                .lineLimit(3)

            HStack(spacing: 10) {
                Button {
                    Haptics.select()
                    withAnimation { inbox.remove(m.id) }
                } label: {
                    Text("Skip").font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .background(Theme.elevated, in: Capsule())
                        .foregroundStyle(Theme.textPrimary)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Skip this message")

                Button { add(m, category: category, account: account) } label: {
                    Text(m.isCredit ? "Add income" : "Add expense").font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity).frame(height: 44)
                        .background(Color.white, in: Capsule())
                        .foregroundStyle(.black)
                }
                .buttonStyle(PressableStyle())
                .disabled(account == nil)
            }
        }
        .padding(16)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Theme.separator))
    }

    private var empty: some View {
        VStack(spacing: 14) {
            Image(systemName: "bell").font(.system(size: 34, weight: .light)).foregroundStyle(Theme.textSecondary)
            Text("Nothing to review").font(.headline)
            Text("Bank messages show up here as cards, ready to add in one tap. Set it up once with a Shortcuts automation, or copy a bank SMS and tap paste.")
                .font(.subheadline).foregroundStyle(Theme.textSecondary)
                .multilineTextAlignment(.center)
            NavigationLink { ShortcutsSettings() } label: {
                Label("Set up bank messages", systemImage: "bolt.badge.automatic")
                    .font(.subheadline.weight(.bold))
                    .padding(.horizontal, 16).frame(height: 40)
                    .background(Theme.elevated, in: Capsule())
            }
            .foregroundStyle(Theme.textPrimary)
        }
        .padding(.top, 60)
        .padding(.horizontal, 20)
    }

    // MARK: Guesses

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

    /// From the payee's name ("Swiggy" → Food & Dining), else the last one used.
    private func guessCategory(_ m: BankMessage) -> UUID? {
        let names = categories.filter { $0.archivedAt == nil }
            .map { ImportName(id: $0.id, name: $0.name, side: $0.side, parentId: $0.parentId) }
        if let id = ImportMapper.category(named: "", description: m.party ?? m.text,
                                          kind: m.isCredit ? .credit : .debit, categories: names) {
            return id
        }
        let key = m.isCredit ? "lastCreditCategoryId" : "lastDebitCategoryId"
        let last = UserDefaults.standard.string(forKey: key).flatMap(UUID.init(uuidString:))
        return roots(m).first { $0.id == last }?.id ?? roots(m).first { $0.name.hasPrefix("Other") }?.id ?? roots(m).first?.id
    }

    /// The account whose bank the message names. A bank you have no account
    /// for goes to "No account", to sort later; otherwise the last one used.
    private func guessAccount(_ m: BankMessage) -> UUID? {
        let live = accounts.filter { $0.archivedAt == nil }
        if let bank = m.bank?.lowercased() {
            if let a = live.first(where: { $0.bankCode?.lowercased() == bank || $0.name.lowercased().contains(bank) }) {
                return a.id
            }
            if let none = live.first(where: { $0.kind == .unassigned }) { return none.id }
        }
        let last = UserDefaults.standard.string(forKey: "lastAccountId").flatMap(UUID.init(uuidString:))
        return live.first { $0.id == last }?.id ?? live.first { $0.kind != .unassigned }?.id
    }

    // MARK: Actions

    private func paste(_ text: String) {
        if inbox.add(text: text) == nil {
            pasteFailed = true
        } else {
            Haptics.success()
        }
    }

    private func add(_ m: BankMessage, category: Category?, account: Account?) {
        guard let account else { return }
        let entry = Entry(kind: m.isCredit ? .credit : .debit, amount: m.amount, date: m.receivedAt, accountId: account.id)
        entry.categoryId = category?.id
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
        guard Validation.validate(check) == nil else {
            toasts.show("That couldn't be saved", symbol: "exclamationmark.triangle.fill")
            return
        }
        context.insert(entry)
        for s in shares {
            let share = Share(personId: s.personId, amount: s.amount, mode: s.mode)
            context.insert(share)
            share.entry = entry
        }
        category?.usageCount += 1
        try? context.save()
        Haptics.success()
        withAnimation { inbox.remove(m.id) }
        toasts.show("Added \(Money.format(m.amount))", symbol: "checkmark.circle.fill")
    }
}
