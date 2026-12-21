import SwiftUI
import SwiftData

/// A bank message opened with "Edit first": the Add screen, filled in.
struct BankDraft: Identifiable {
    var message: BankMessage
    var accountId: UUID?
    var categoryId: UUID?
    var id: UUID { message.id }
}

struct QuickAddScreen: View {
    var editing: Entry? = nil
    var draft: BankDraft? = nil
    var onSaved: () -> Void
    /// For a bank draft: called with the saved entry instead of the usual toast.
    var onDraftSaved: ((Entry) -> Void)? = nil

    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss

    @Query(filter: #Predicate<Account> { $0.archivedAt == nil }, sort: \Account.sortOrder) private var accounts: [Account]
    @Query(sort: \Category.sortOrder) private var allCategories: [Category]
    @Query(sort: \Person.name) private var people: [Person]
    @Query(sort: \PeopleGroup.sortOrder) private var groups: [PeopleGroup]
    @Query(sort: \Tag.name) private var tags: [Tag]
    @Query(filter: #Predicate<Entry> { $0.deletedAt == nil }, sort: \Entry.date, order: .reverse) private var entries: [Entry]

    @State private var model: QuickAddModel
    @State private var peopleSheet: PeoplePickerSheet.Mode?
    @State private var showTags = false
    private var router = AppRouter.shared
    private var inbox = BankInbox.shared
    @Environment(\.scenePhase) private var scenePhase
    @State private var showRepaymentPicker = false
    @State private var subSheetFor: Category?
    @State private var showDate = false
    @State private var showNote = false
    @State private var noteDraft = ""
    @State private var shake: CGFloat = 0
    @State private var flying: String?
    @State private var flyProgress: CGFloat = 0
    @State private var showOperators = false
    @Namespace private var ns

    init(editing: Entry? = nil, onSaved: @escaping () -> Void) {
        self.editing = editing
        self.onSaved = onSaved
        _model = State(initialValue: QuickAddModel(editing: editing))
    }

    init(draft: BankDraft, onSaved: @escaping (Entry) -> Void) {
        self.draft = draft
        self.onSaved = {}
        self.onDraftSaved = onSaved
        _model = State(initialValue: QuickAddModel(draft: draft))
    }

    /// The Add tab itself (not an edit or a bank draft in a sheet).
    private var isMainScreen: Bool { !model.isEditing && draft == nil }

    private var lookup: Lookup {
        Lookup(accounts: accounts, categories: allCategories, people: people, groups: groups, tags: tags)
    }

    /// People paid for most recently, newest first (up to 3), plus whoever is selected.
    private var recentPeople: [Person] {
        var ids: [UUID] = []
        for e in entries.prefix(150) where e.kind == .debit {
            for id in e.otherPeople where !ids.contains(id) { ids.append(id) }
            if ids.count >= 3 { break }
        }
        if case .person(let id) = model.paidFor, !ids.contains(id) { ids.insert(id, at: 0) }
        return ids.compactMap { lookup.people[$0] }.filter { $0.archivedAt == nil }
    }

    private var todaySpent: Paise {
        Ledger.mySpending(Ledger.inRange(entries.ledger, Period.today.interval()))
    }

    var body: some View {
        VStack(spacing: 12) {
            header
            KindSwitcher(kind: $model.kind, namespace: ns)
            amountDisplay
                .frame(maxHeight: .infinity)
            Group {
                if model.kind == .transfer {
                    TransferPicker(accounts: accounts, from: $model.accountId, to: $model.toAccountId)
                } else {
                    CategoryRail(categories: railCategories,
                                 subcategories: subcategories,
                                 selectedId: model.categoryId,
                                 dimmed: model.kind == .credit && model.creditType == .repayment,
                                 onSelect: selectCategory,
                                 onOpenSubs: { subSheetFor = $0 })
                }
            }
            .transition(.opacity.combined(with: .move(edge: .trailing)))
            metaRow
            // Paid for (or the credit type) with the calculator button at its end.
            HStack(spacing: 6) {
            if model.kind == .debit {
                PaidForRow(paidFor: model.paidFor, personMode: model.personMode, recent: recentPeople,
                           splitCount: model.splitPeople.count + (model.splitIncludeMe ? 1 : 0),
                           onMe: { withAnimation(Theme.Motion.spring) { model.chooseMe() } },
                           onPerson: tapPerson,
                           onSplit: { peopleSheet = .split },
                           onMore: { peopleSheet = .single })
                .transition(.opacity)
            } else if model.kind == .credit {
                creditTypeRow.transition(.opacity)
            } else {
                Spacer()
            }
                CalculatorToggle(isOn: $showOperators)
            }
            Keypad(saveTitle: saveTitle, saveSubtitle: saveSubtitle, saveTint: saveTint,
                   canSave: model.amount > 0, showOperators: showOperators, onKey: press, onSave: save)
                .modifier(Shake(amount: shake))
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 10)
        .background(Theme.background)
        .animation(Theme.Motion.spring, value: model.kind)
        .animation(Theme.Motion.spring, value: model.creditType)
        .overlay { flyingAmount }
        .onAppear { model.ensureDefaults(accounts: accounts) }
        .onChange(of: accounts.count) { model.ensureDefaults(accounts: accounts) }
        .onChange(of: model.kind) { Haptics.select(); model.ensureDefaults(accounts: accounts) }
        .sheet(item: $peopleSheet) { mode in
            PeoplePickerSheet(mode: mode, model: model)
                .presentationDetents(mode == .split ? [.large] : [.medium, .large])
                .presentationBackground(Theme.surface)
        }
        .sheet(isPresented: $showTags) {
            TagPickerSheet(selected: $model.tagIds)
                .presentationDetents([.medium, .large])
                .presentationBackground(Theme.surface)
        }
        .sheet(isPresented: $showRepaymentPicker) {
            RepaymentPickerSheet(model: model)
                .presentationDetents([.medium, .large])
                .presentationBackground(Theme.surface)
        }
        .sheet(item: $subSheetFor) { parent in
            SubcategorySheet(parent: parent, subs: subcategories(of: parent), selectedId: model.categoryId) { id in
                withAnimation(Theme.Motion.spring) { model.categoryId = id }
            }
            .presentationDetents([.height(320)])
            .presentationBackground(Theme.surface)
        }
        .sheet(isPresented: Binding(get: { isMainScreen && router.showBankInbox },
                                    set: { router.showBankInbox = $0 })) {
            BankReviewSheet()
                .presentationBackground(Theme.background)
        }
        // A Shortcuts automation may have added bank messages while we were away.
        .onChange(of: scenePhase) { _, phase in if phase == .active { inbox.reload() } }
        .sheet(isPresented: $showDate) {
            DateSheet(date: $model.date)
                .presentationDetents([.height(520)])
                .presentationBackground(Theme.surface)
        }
        .alert("Note", isPresented: $showNote) {
            TextField("e.g. Chai with team", text: $noteDraft)
            Button("Save") { model.note = noteDraft }
            Button("Cancel", role: .cancel) {}
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            if !isMainScreen {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").scaledFont(15, weight: .bold)
                        .scaledFrame(width: 34, height: 34).background(Theme.elevated, in: Circle())
                }
                .buttonStyle(PressableStyle())
                Text(draft == nil ? "Edit entry" : "Bank entry").scaledFont(17, weight: .semibold)
            } else {
                HStack(spacing: 8) {
                    Circle().fill(Theme.brandGradient).scaledFrame(width: 8, height: 8)
                    Text("Today").scaledFont(15, weight: .medium).foregroundStyle(Theme.textSecondary)
                    AmountText(paise: todaySpent, size: 14, weight: .bold)
                }
                .padding(.horizontal, 12)
                .scaledFrame(height: 34)
                .background(Theme.elevated, in: Capsule())
            }
            Spacer()
            if model.isEditing {
                Button(role: .destructive) { deleteEditing() } label: {
                    Image(systemName: "trash").scaledFont(15, weight: .semibold)
                        .foregroundStyle(Theme.red)
                        .scaledFrame(width: 34, height: 34).background(Theme.elevated, in: Circle())
                }
                .buttonStyle(PressableStyle())
            }
            if isMainScreen {
                InboxBell(count: inbox.items.count) { router.showBankInbox = true }
            }
        }
    }

    // MARK: Amount

    private var amountDisplay: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                rupee
                Text(bigAmount)
                    .scaledFont(58, weight: .bold, design: .rounded)
                    .foregroundStyle(model.calc.isEmpty ? Theme.textTertiary : Theme.color(for: model.kind))
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
                // A hidden twin of the ₹ on the right, so the number itself
                // sits in the middle of the screen, not the ₹ and number together.
                rupee.hidden()
            }
            .animation(Theme.Motion.snappy, value: model.calc.expression)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("amountDisplay")

            subtitleLine
        }
        .frame(maxWidth: .infinity)
        .scaledFrame(minHeight: 86)
        .padding(.horizontal, 24)
        .animation(Theme.Motion.snappy, value: model.tagIds)
    }

    private var rupee: some View {
        Text("₹")
            .scaledFont(30, weight: .medium, design: .rounded)
            .foregroundStyle(Theme.textSecondary)
    }

    /// One line under the amount: #tag chips, then the expression (while
    /// calculating) or the note.
    private var subtitleLine: some View {
        let text = model.calc.hasOperator ? model.calc.expression : model.note
        let tags = model.kind == .transfer ? [] : selectedTags
        return HStack(spacing: 8) {
            if !tags.isEmpty {
                TagChips(names: tags, pinned: Set(ActiveTags.ids)) { id in
                    withAnimation(Theme.Motion.snappy) { model.tagIds.removeAll { $0 == id } }
                }
                .fixedSize()
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
            if !text.isEmpty || tags.isEmpty {
                Text(text.isEmpty ? " " : text)
                    .scaledFont(16, weight: .medium, design: .rounded)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .contentTransition(.interpolate)
            }
        }
        .scaledFrame(height: 26)
    }

    private var selectedTags: [(id: UUID, name: String)] {
        model.tagIds.compactMap { id in lookup.tags[id].map { (id: id, name: $0.name) } }
    }

    private var bigAmount: String {
        if model.calc.isEmpty { return "0" }
        if model.calc.hasOperator {
            guard let p = model.calc.paise else { return "—" }
            return Money.format(p, symbol: false)
        }
        // Show what was typed, with Indian grouping, keeping a trailing dot or zeros.
        let typed = model.calc.expression
        let parts = typed.split(separator: ".", omittingEmptySubsequences: false)
        let intPart = UInt(parts.first ?? "0") ?? 0
        var s = Money.group(intPart)
        if parts.count > 1 { s += "." + parts[1] }
        return s
    }

    @ViewBuilder private var flyingAmount: some View {
        if let flying {
            GeometryReader { geo in
                Text(flying)
                    .scaledFont(40, weight: .bold, design: .rounded)
                    .foregroundStyle(Theme.accent)
                    .scaleEffect(1 - 0.8 * flyProgress)
                    .opacity(1 - Double(flyProgress) * 0.9)
                    .position(x: geo.size.width / 2 - flyProgress * geo.size.width * 0.38,
                              y: geo.size.height * 0.2 + flyProgress * geo.size.height * 0.85)
            }
            .allowsHitTesting(false)
        }
    }

    // MARK: Meta bar (date · account · note)

    private var metaRow: some View {
        let account = model.accountId.flatMap { lookup.accounts[$0] }
        return MetaBar {
            Button {
                Haptics.select()
                showDate = true
            } label: {
                MetaSegment(symbol: "calendar.badge.clock", title: model.date.dayTitle)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Date, \(model.date.dayTitle)")

            if model.kind != .transfer {
                Menu {
                    ForEach(accounts) { a in
                        Button { model.accountId = a.id } label: {
                            Label(a.name, systemImage: a.kind.symbol)
                        }
                    }
                } label: {
                    MetaSegment(symbol: account?.kind.symbol ?? "creditcard", title: account?.name ?? "Account")
                }
                .simultaneousGesture(TapGesture().onEnded { Haptics.select() })
                .accessibilityLabel("Account, \(account?.name ?? "none")")
            }

            Button {
                Haptics.select()
                noteDraft = model.note
                showNote = true
            } label: {
                MetaSegment(symbol: model.note.isEmpty ? "square.and.pencil" : "note.text",
                            title: model.note.isEmpty ? "Note" : model.note,
                            dimmed: model.note.isEmpty)
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel(model.note.isEmpty ? "Add note" : "Note, \(model.note)")

            if model.kind != .transfer {
                Button {
                    Haptics.select()
                    showTags = true
                } label: {
                    let n = model.tagIds.count
                    MetaSegment(symbol: "number", title: n == 0 ? "Tags" : n == 1 ? "1 tag" : "\(n) tags", dimmed: n == 0)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Tags")
                .accessibilityValue(model.tagIds.isEmpty ? "None" : "\(model.tagIds.count)")
            }
        }
    }

    private var creditTypeRow: some View {
        HStack(spacing: 8) {
            PillChip(title: "Income", symbol: "arrow.down.left", selected: model.creditType == .income, tint: Theme.green) {
                model.creditType = .income
                model.repaymentPersonId = nil
            }
            PillChip(title: receivedLabel, symbol: "arrow.uturn.left", selected: model.creditType == .repayment, tint: Theme.green) {
                showRepaymentPicker = true
            }
            Spacer()
        }
    }

    private var receivedLabel: String {
        if model.creditType == .repayment, let p = model.repaymentPersonId.flatMap({ lookup.people[$0] }) {
            return "Back from \(p.name)"
        }
        return "Received back"
    }

    // MARK: Categories

    private var side: CategorySide { model.kind == .credit ? .credit : .debit }

    private var railCategories: [Category] {
        allCategories
            .filter { $0.side == side && $0.parentId == nil && $0.archivedAt == nil }
            .sorted {
                if $0.pinned != $1.pinned { return $0.pinned }
                if $0.usageCount != $1.usageCount { return $0.usageCount > $1.usageCount }
                return $0.sortOrder < $1.sortOrder
            }
    }

    private func subcategories(of parent: Category) -> [Category] {
        allCategories.filter { $0.parentId == parent.id && $0.archivedAt == nil }
    }

    private func selectCategory(_ c: Category) {
        Haptics.select()
        let root = lookup.root(model.categoryId)
        if root?.id == c.id, !subcategories(of: c).isEmpty {
            subSheetFor = c
            return
        }
        withAnimation(Theme.Motion.spring) {
            model.categoryId = c.id
            if model.kind == .credit { model.creditType = .income; model.repaymentPersonId = nil }
        }
    }

    // MARK: Labels

    private var saveTitle: String { model.isEditing ? "Update" : "Save" }

    private var saveSubtitle: String {
        switch model.kind {
        case .transfer: return "Transfer"
        case .credit: return model.creditType == .income ? "Income" : "Received"
        case .writeOff: return "Write-off"
        case .debit:
            switch model.paidFor {
            case .me: return "For Me"
            case .split: return "Split \(model.splitPeople.count + (model.splitIncludeMe ? 1 : 0))"
            case .person(let id):
                let name = lookup.people[id]?.name ?? "Someone"
                return model.personMode == .treat ? "Treat · \(name)" : "\(name) pays back"
            }
        }
    }

    private var saveTint: Color {
        switch model.kind {
        case .debit:
            switch model.paidFor {
            case .me: Theme.accent
            case .person: Theme.color(for: model.personMode)
            case .split: Theme.color(for: .paysBack)
            }
        case .credit: Theme.green
        case .transfer: Theme.blue
        case .writeOff: Theme.textSecondary
        }
    }

    /// First tap picks the person with their usual mode; tapping them again
    /// switches between "pays me back" and "my treat".
    private func tapPerson(_ p: Person) {
        withAnimation(Theme.Motion.spring) {
            if model.paidFor == .person(p.id) {
                model.personMode = model.personMode == .paysBack ? .treat : .paysBack
            } else {
                model.choose(person: p.id, mode: lookup.defaultMode(for: p.id))
            }
        }
    }

    // MARK: Actions

    private func press(_ key: Calculator.Key) {
        Haptics.tap()
        model.calc.press(key)
    }

    private func save() {
        let error = model.validate()
        if let error {
            Haptics.error()
            withAnimation(.linear(duration: 0.4)) { shake += 1 }
            toasts.show(error.message, symbol: "exclamationmark.circle.fill")
            return
        }
        let text = Money.format(model.amount)
        guard let saved = model.save(in: context, categories: lookup.categories) else { return }
        Haptics.success()

        if draft != nil {
            onDraftSaved?(saved)
            dismiss()
            return
        }

        if model.isEditing {
            toasts.show("Updated")
            onSaved()
            dismiss()
            return
        }

        // Amount flies down toward History
        flying = text
        flyProgress = 0
        withAnimation(.easeIn(duration: 0.55)) { flyProgress = 1 }
        Task {
            try? await Task.sleep(for: .seconds(0.6))
            flying = nil
        }

        withAnimation(Theme.Motion.spring) {
            model.resetAfterSave()
            showOperators = false
        }
        toasts.show("Saved \(text)", actionTitle: "Undo") {
            context.delete(saved)
            try? context.save()
            Haptics.warning()
        }
        onSaved()
    }

    private func deleteEditing() {
        guard let e = editing else { return }
        Haptics.warning()
        e.deletedAt = .now
        try? context.save()
        toasts.show("Deleted", symbol: "trash.fill", actionTitle: "Undo") {
            e.deletedAt = nil
            try? context.save()
        }
        dismiss()
    }
}

nonisolated struct Shake: GeometryEffect {
    var amount: CGFloat
    var animatableData: CGFloat {
        get { amount }
        set { amount = newValue }
    }
    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: 8 * sin(amount * .pi * 6), y: 0))
    }
}
