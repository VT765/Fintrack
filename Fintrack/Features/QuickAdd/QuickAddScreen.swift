import SwiftUI
import SwiftData

struct QuickAddScreen: View {
    var editing: Entry? = nil
    var onSaved: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toasts
    @Environment(\.dismiss) private var dismiss

    @Query(filter: #Predicate<Account> { $0.archivedAt == nil }, sort: \Account.sortOrder) private var accounts: [Account]
    @Query(sort: \Category.sortOrder) private var allCategories: [Category]
    @Query(sort: \Person.name) private var people: [Person]
    @Query(filter: #Predicate<Entry> { $0.deletedAt == nil }) private var entries: [Entry]

    @State private var model: QuickAddModel
    @State private var forSheet: ForWhom?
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

    private var lookup: Lookup { Lookup(accounts: accounts, categories: allCategories, people: people) }

    private var todaySpent: Paise {
        Ledger.mySpending(Ledger.inRange(entries.ledger, Period.today.interval()))
    }

    var body: some View {
        VStack(spacing: 14) {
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
            if model.kind == .debit {
                ForSelector(selected: model.forWhom, label: forLabel, namespace: ns) { pick in
                    if pick == .me {
                        withAnimation(Theme.Motion.spring) { model.forWhom = .me; model.personId = nil }
                    } else {
                        forSheet = pick
                    }
                }
                .transition(.opacity)
            } else if model.kind == .credit {
                creditTypeRow.transition(.opacity)
            }
            Keypad(saveTitle: saveTitle, saveSubtitle: saveSubtitle, saveTint: saveTint,
                   canSave: model.amount > 0, showOperators: showOperators, onKey: press, onSave: save)
                .modifier(Shake(amount: shake))
        }
        .padding(.horizontal, 16)
        .padding(.top, 8)
        .padding(.bottom, 26)
        .background(Theme.background)
        .animation(Theme.Motion.spring, value: model.kind)
        .animation(Theme.Motion.spring, value: model.creditType)
        .overlay { flyingAmount }
        .onAppear { model.ensureDefaults(accounts: accounts) }
        .onChange(of: accounts.count) { model.ensureDefaults(accounts: accounts) }
        .onChange(of: model.kind) { Haptics.select(); model.ensureDefaults(accounts: accounts) }
        .sheet(item: $forSheet) { mode in
            ForPickerSheet(mode: mode, model: model, people: people)
                .presentationDetents(mode == .split ? [.large] : [.medium, .large])
                .presentationBackground(Theme.surface)
        }
        .sheet(isPresented: $showRepaymentPicker) {
            RepaymentPickerSheet(model: model, people: people)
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
            if model.isEditing {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.system(size: 15, weight: .bold))
                        .frame(width: 38, height: 38).background(Theme.elevated, in: Circle())
                }
                .buttonStyle(PressableStyle())
                Text("Edit entry").font(.headline)
            } else {
                HStack(spacing: 8) {
                    Circle().fill(Theme.brandGradient).frame(width: 8, height: 8)
                    Text("Today").font(.subheadline.weight(.medium)).foregroundStyle(Theme.textSecondary)
                    AmountText(paise: todaySpent, size: 15, weight: .bold)
                }
                .padding(.horizontal, 14)
                .frame(height: 38)
                .background(Theme.elevated, in: Capsule())
            }
            Spacer()
            if model.isEditing {
                Button(role: .destructive) { deleteEditing() } label: {
                    Image(systemName: "trash").font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(Theme.red)
                        .frame(width: 38, height: 38).background(Theme.elevated, in: Circle())
                }
                .buttonStyle(PressableStyle())
            }
            PrivacyToggle()
        }
    }

    // MARK: Amount

    private var amountDisplay: some View {
        VStack(spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("₹")
                    .font(Theme.Font.amount(34, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                Text(bigAmount)
                    .font(Theme.Font.amount(66, weight: .bold))
                    .foregroundStyle(model.calc.isEmpty ? Theme.textTertiary : Theme.color(for: model.kind))
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
            }
            .animation(Theme.Motion.snappy, value: model.calc.expression)

            Text(model.calc.hasOperator ? model.calc.expression : (model.note.isEmpty ? " " : model.note))
                .font(.system(size: 16, weight: .medium, design: .rounded))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .contentTransition(.interpolate)
        }
        .frame(maxWidth: .infinity)
        .frame(minHeight: 96)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("amountDisplay")
        .padding(.horizontal, 48)
        .overlay(alignment: .trailing) {
            CalculatorToggle(isOn: $showOperators)
        }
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
                    .font(Theme.Font.amount(40, weight: .bold))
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

    private var forLabel: String? {
        switch model.forWhom {
        case .me: nil
        case .person, .company, .lent: model.personId.flatMap { lookup.people[$0]?.name }
        case .split: "Split \(model.splitPeople.count + 1)"
        }
    }

    private var saveTitle: String { model.isEditing ? "Update" : "Save" }

    private var saveSubtitle: String {
        switch model.kind {
        case .transfer: return "Transfer"
        case .credit: return model.creditType == .income ? "Income" : "Received"
        case .debit:
            switch model.forWhom {
            case .me: return "For Me"
            case .split: return "Split \(model.splitPeople.count + 1)"
            case .lent: return "Lent · \(forLabel ?? "")"
            default: return "For \(forLabel ?? model.forWhom.title)"
            }
        }
    }

    private var saveTint: Color {
        switch model.kind {
        case .debit: model.forWhom == .me ? Theme.accent : Theme.color(for: model.forWhom)
        case .credit: Theme.green
        case .transfer: Theme.blue
        }
    }

    // MARK: Actions

    private func press(_ key: Calculator.Key) {
        Haptics.tap()
        model.calc.press(key)
    }

    private func save() {
        let error = model.validate(personKind: { lookup.people[$0]?.kind })
        if let error {
            Haptics.error()
            withAnimation(.linear(duration: 0.4)) { shake += 1 }
            toasts.show(error.message, symbol: "exclamationmark.circle.fill")
            return
        }
        let text = Money.format(model.amount)
        guard let saved = model.save(in: context, categories: lookup.categories) else { return }
        Haptics.success()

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

extension ForWhom: Identifiable { var id: String { rawValue } }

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
