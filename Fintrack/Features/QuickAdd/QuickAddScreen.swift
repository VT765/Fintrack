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
    @State private var flight: Flight?
    @State private var saves = 0
    @State private var number = NumberPlace()
    @State private var showOperators = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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

    // Nothing here or in `page` reads the typed amount: `AmountDisplay` and `Keypad` do
    // that themselves, so a key press redraws those two and not the whole screen.
    var body: some View {
        GeometryReader { geo in
            page(Fit(height: geo.size.height, operators: showOperators, isMain: isMainScreen))
        }
        // Nothing on the page itself is typed on the system's keyboard, so it doesn't move for it.
        .ignoresSafeArea(.keyboard)
        .background(Theme.background)
        .onAppear { model.ensureDefaults(accounts: accounts) }
        .onChange(of: accounts.count) { model.ensureDefaults(accounts: accounts) }
        .onChange(of: model.kind) { Haptics.select(); model.ensureDefaults(accounts: accounts) }
        .sheet(item: $peopleSheet) { mode in
            PeoplePickerSheet(mode: mode, model: model)
                .presentationDetents(mode == .split ? [.large] : [.medium, .large])
        }
        .sheet(isPresented: $showTags) {
            TagPickerSheet(selected: $model.tagIds)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showRepaymentPicker) {
            RepaymentPickerSheet(model: model)
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $subSheetFor) { parent in
            SubcategorySheet(parent: parent, subs: subcategories(of: parent), selectedId: model.categoryId) { id in
                withAnimation(Theme.Motion.spring) { model.categoryId = id }
            }
            .presentationDetents([.height(320)])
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
                .presentationDetents([.height(DateSheet.height)])
        }
        .alert("Note", isPresented: $showNote) {
            TextField("e.g. Chai with team", text: $noteDraft)
            Button("Save") { model.note = noteDraft }
            Button("Cancel", role: .cancel) {}
        }
    }

    private func page(_ fit: Fit) -> some View {
        VStack(spacing: fit.gap) {
            if fit.showsHeader { header.transition(.opacity) }
            KindSwitcher(kind: $model.kind)
            AmountDisplay(model: model, tags: lookup.tags, saves: saves, place: number)
                .frame(maxHeight: .infinity)
                // Its dial spreads out behind the controls around it.
                .zIndex(-1)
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
                    .id(side)
                }
            }
            .transition(reduceMotion ? Theme.Motion.swap : Theme.Motion.swap.combined(with: .scale(scale: 0.96)))
            metaRow
            // Paid for (or the credit type) with the calculator button at its end. The same height
            // for every kind, so nothing above it moves when the kind changes.
            HStack(spacing: 6) {
                if model.kind == .debit {
                    PaidForBar(model: model, lookup: lookup,
                               onMe: { withAnimation(Theme.Motion.spring) { model.chooseMe() } },
                               onPerson: tapPerson,
                               onSplit: { peopleSheet = .split },
                               onMore: { peopleSheet = .single })
                        .transition(Theme.Motion.swap)
                } else if model.kind == .credit {
                    creditTypeRow.transition(Theme.Motion.swap)
                } else {
                    Spacer()
                }
                CalculatorToggle(isOn: $showOperators.animation(rowMotion))
            }
            .frame(height: 38)
            Keypad(saveTitle: saveTitle, saveSubtitle: saveSubtitle,
                   canSave: { model.amount > 0 }, showOperators: showOperators, keyHeight: fit.key, onKey: press, onSave: save)
                .modifier(Shake(amount: shake))
        }
        .padding(.horizontal, 16)
        .padding(.top, fit.top)
        .padding(.bottom, fit.bottom)
        .coordinateSpace(.named("add"))
        .overlay {
            if let flight {
                FlyingAmount(flight: flight) {
                    // A second save may already have sent off its own.
                    if self.flight?.id == flight.id { self.flight = nil }
                    router.amountLanded()
                    flight.landed()
                }
                .id(flight.id)
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: 10) {
            if !isMainScreen {
                Button { dismiss() } label: { BoxIcon(symbol: "xmark") }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("Close")
                Text(draft == nil ? "edit entry" : "bank entry").font(Theme.Font.title(.title3))
            } else {
                TodayBox()
            }
            Spacer()
            if model.isEditing {
                Button(role: .destructive) { deleteEditing() } label: { BoxIcon(symbol: "trash", tint: Theme.danger, edge: Theme.danger.opacity(0.5)) }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("Delete entry")
            }
            if isMainScreen {
                InboxBell(count: inbox.items.count) { router.showBankInbox = true }
            }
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
                // Lights up when the entry is not for today, so a changed date is noticed.
                MetaSegment(symbol: "calendar", title: model.date.dayTitle, isSet: !Calendar.current.isDateInToday(model.date))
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
                    MetaSegment(symbol: account?.kind.symbol ?? "creditcard", title: account?.name ?? "Account", morphs: false)
                }
                .simultaneousGesture(TapGesture().onEnded { Haptics.select() })
                .accessibilityLabel("Account, \(account?.name ?? "none")")
                .transition(Theme.Motion.swap)
            }

            Button {
                Haptics.select()
                noteDraft = model.note
                showNote = true
            } label: {
                MetaSegment(symbol: model.note.isEmpty ? "square.and.pencil" : "note.text",
                            title: model.note.isEmpty ? "Note" : model.note,
                            isSet: !model.note.isEmpty, dimmed: model.note.isEmpty)
            }
            .buttonStyle(PressableStyle())
            // It is written out under the amount, so here it is the first to be shortened.
            .layoutPriority(-1)
            .accessibilityLabel(model.note.isEmpty ? "Add note" : "Note, \(model.note)")

            if model.kind != .transfer {
                Button {
                    Haptics.select()
                    showTags = true
                } label: {
                    let n = model.tagIds.count
                    MetaSegment(symbol: "number", title: n == 0 ? "Tags" : n == 1 ? "1 tag" : "\(n) tags",
                                isSet: n > 0, dimmed: n == 0)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Tags")
                .accessibilityValue(model.tagIds.isEmpty ? "None" : "\(model.tagIds.count)")
                .transition(Theme.Motion.swap)
            }
        }
    }

    private var creditTypeRow: some View {
        HStack(spacing: 8) {
            Chip(title: "Income", symbol: "arrow.down.left", selected: model.creditType == .income) {
                withAnimation(Theme.Motion.spring) {
                    model.creditType = .income
                    model.repaymentPersonId = nil
                }
            }
            Chip(title: receivedLabel, symbol: "arrow.uturn.left", selected: model.creditType == .repayment) {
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

    /// How the calculator's row opens and closes.
    private var rowMotion: Animation { reduceMotion ? Theme.Motion.fade : Theme.Motion.spring }

    private func press(_ key: Calculator.Key) {
        Haptics.tap()
        model.calc.press(key)
        // The last message lies over the lowest keys. Whoever types on has seen it.
        if toasts.current != nil { toasts.dismiss() }
    }

    private func save() {
        let error = model.validate()
        if let error {
            Haptics.error()
            if !reduceMotion { withAnimation(.linear(duration: 0.4)) { shake += 1 } }
            toasts.show(error.message, symbol: "exclamationmark")
            return
        }
        let amount = model.amount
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

        let confirm = {
            toasts.show("Saved \(Money.format(amount))", actionTitle: "Undo") {
                context.delete(saved)
                try? context.save()
                Haptics.warning()
            }
        }
        // The number leaves first, and the message comes once it has landed.
        if reduceMotion {
            confirm()
        } else {
            flight = Flight(number: Money.format(amount, symbol: false), moneyIn: model.kind == .credit,
                            from: number.frame, landed: confirm)
        }
        withAnimation(rowMotion) {
            saves += 1
            model.resetAfterSave()
            showOperators = false
        }
        onSaved()
    }

    private func deleteEditing() {
        guard let e = editing else { return }
        Haptics.warning()
        e.deletedAt = .now
        try? context.save()
        toasts.show("Deleted", symbol: "trash", actionTitle: "Undo") {
            e.deletedAt = nil
            try? context.save()
        }
        dismiss()
    }
}

// MARK: - Fitting the screen

/// The sizes on this page that can give way. All of them are full wherever the page fits.
/// On a lower screen, or with the calculator's extra row open, the gaps close first, then
/// the edges, then the keys get lower. The amount takes whatever is left.
private struct Fit {
    var gap: CGFloat = 14, top: CGFloat = 8, bottom: CGFloat = 10
    var key: CGFloat = 54
    var showsHeader = true

    /// Header 38, switch 46, amount 96, categories 92, date bar 44, people 38, keys 240,
    /// six gaps and the edges.
    private static let full: CGFloat = 696

    init(height: CGFloat, operators: Bool, isMain: Bool) {
        var missing = Self.full + (operators ? Keypad.operatorRow : 0) - height
        /// Up to `most` from each of `count` equal parts.
        func give(_ most: CGFloat, from count: CGFloat) -> CGFloat {
            let each = min(most, max(0, missing / count))
            missing -= each * count
            return each
        }
        gap -= give(8, from: 6)
        let edge = give(5, from: 2)
        top -= edge
        bottom -= edge
        key -= give(12, from: 4)
        // The smallest phones have no room for both. The day's total can wait while adding up.
        showsHeader = !(isMain && operators && missing > 24)
    }
}

// MARK: - Amount

/// Where the typed number stands on the screen. A plain box, so measuring redraws nothing.
private final class NumberPlace {
    var frame: CGRect = .zero
}

/// ₹ and the number, on one line.
private struct BigNumber: View {
    let text: String
    let color: Color
    let moneyIn: Bool
    /// The number turns dark wherever it passes over something white.
    var inverts = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            rupee
            Text(text)
                .font(Theme.Font.hero(66))
                .foregroundStyle(color)
                .contentTransition(.numericText())
                .lineLimit(1)
                .minimumScaleFactor(0.4)
                .blendMode(inverts ? .difference : .normal)
            // A hidden twin of the ₹ on the right, so the number itself
            // sits in the middle of the screen, not the ₹ and number together.
            rupee.hidden()
        }
    }

    private var rupee: some View {
        Text("₹")
            .font(Theme.Font.hero(32))
            .foregroundStyle(moneyIn ? Theme.credit : Theme.textTertiary)
    }
}

/// The typed amount, with tags, the sum being worked out, or the note under it.
private struct AmountDisplay: View {
    let model: QuickAddModel
    let tags: [UUID: Tag]
    /// How many entries have been saved here; each one sends a ring through the dial.
    let saves: Int
    let place: NumberPlace
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 6) {
            ZStack {
                BigNumber(text: bigAmount, color: model.calc.isEmpty ? Theme.textTertiary : Theme.textPrimary,
                          moneyIn: model.kind == .credit)
                    // After a save the next number is a new 0, and not the old one rolling back.
                    // The old one goes at once: from that moment its copy in `FlyingAmount` is seen.
                    .id(saves)
                    .transition(reduceMotion ? Theme.Motion.swap : .asymmetric(insertion: Theme.Motion.swap, removal: .identity))
            }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("add")) } action: { [place] in place.frame = $0 }
            .animation(Theme.Motion.snappy, value: model.calc.expression)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("amountDisplay")
            .background { AmountDial(turn: model.calc.expression.count, pulse: saves).fixedSize() }

            subtitleLine
        }
        .frame(maxWidth: .infinity)
        // The number gets smaller where the screen is too low for it.
        .frame(minHeight: 64)
        .padding(.horizontal, 24)
        .animation(Theme.Motion.snappy, value: model.tagIds)
    }

    /// One line under the amount: #tag chips, then the expression (while
    /// calculating) or the note.
    private var subtitleLine: some View {
        let text = model.calc.hasOperator ? model.calc.expression : model.note
        let chips = model.kind == .transfer ? [] : model.tagIds.compactMap { id in tags[id].map { (id: id, name: $0.name) } }
        return HStack(spacing: 8) {
            if !chips.isEmpty {
                TagChips(names: chips, pinned: Set(ActiveTags.ids)) { id in
                    withAnimation(Theme.Motion.snappy) { model.tagIds.removeAll { $0 == id } }
                }
                .fixedSize()
                .transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
            if !text.isEmpty || chips.isEmpty {
                Text(text.isEmpty ? " " : text)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
                    .contentTransition(.interpolate)
            }
        }
        .frame(height: 26)
        .padding(.horizontal, 8)
        // The dial passes behind this line; its ticks stop short of the words.
        .background(Theme.background.opacity(text.isEmpty && chips.isEmpty ? 0 : 1))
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
}

/// A saved amount on its way to the History tab.
private struct Flight: Identifiable {
    let id = UUID()
    let number: String
    let moneyIn: Bool
    /// Where the number stood when it was saved.
    let from: CGRect
    let landed: () -> Void
}

/// The number lifts a little from where it was typed, then drops into the History tab.
private struct FlyingAmount: View {
    let flight: Flight
    let onLanded: () -> Void
    @State private var away = false

    private struct Pose {
        var x = 0.0, y = 0.0, scale = 1.0, opacity = 1.0
    }

    var body: some View {
        GeometryReader { geo in
            // The first of the bar's five columns, just below this screen's edge.
            let bar = geo.size.width - 44
            let to = CGPoint(x: 22 + bar / 10, y: geo.size.height + FintrackTabBar.height / 2)
            let from = CGPoint(x: flight.from.midX, y: flight.from.midY)
            BigNumber(text: flight.number, color: Theme.textPrimary, moneyIn: flight.moneyIn, inverts: true)
                .frame(width: flight.from.width)
                .keyframeAnimator(initialValue: Pose(), trigger: away) { number, pose in
                    number
                        .scaleEffect(pose.scale)
                        .opacity(pose.opacity)
                        .position(x: from.x + (to.x - from.x) * pose.x, y: from.y + (to.y - from.y) * pose.y)
                } keyframes: { _ in
                    KeyframeTrack(\.x) { CubicKeyframe(0.04, duration: 0.16); CubicKeyframe(1, duration: 0.44) }
                    // 10 points up: enough to be seen, and still below the switch above it.
                    KeyframeTrack(\.y) { CubicKeyframe(-10 / (to.y - from.y), duration: 0.14); CubicKeyframe(1, duration: 0.46) }
                    KeyframeTrack(\.scale) { CubicKeyframe(1.06, duration: 0.16); CubicKeyframe(0.22, duration: 0.44) }
                    KeyframeTrack(\.opacity) { LinearKeyframe(1, duration: 0.5); LinearKeyframe(0, duration: 0.1) }
                }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { away = true }
        .task {
            try? await Task.sleep(for: .seconds(0.58))
            onLanded()
        }
    }
}

// MARK: - Parts with their own small queries

/// What I spent today. It only loads today's entries.
private struct TodayBox: View {
    @Query private var entries: [Entry]

    init() {
        let start = Calendar.current.startOfDay(for: .now)
        _entries = Query(filter: #Predicate<Entry> { $0.deletedAt == nil && $0.date >= start })
    }

    var body: some View {
        HStack(spacing: 8) {
            Text("Today").caps().foregroundStyle(Theme.textSecondary)
                .accessibilityLabel("Spent today")
            AmountText(paise: Ledger.mySpending(Ledger.inRange(entries.ledger, Period.today.interval())), size: 15, weight: .bold)
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .fitsBox()
        .background(Theme.background)
        .overlay(Rectangle().strokeBorder(Theme.separator))
        .animation(Theme.Motion.spring, value: entries.count)
        .accessibilityElement(children: .combine)
    }
}

/// `PaidForRow` with the people paid for most recently (up to 3), plus whoever is selected.
private struct PaidForBar: View {
    let model: QuickAddModel
    let lookup: Lookup
    let onMe: () -> Void
    let onPerson: (Person) -> Void
    let onSplit: () -> Void
    let onMore: () -> Void

    @Query private var latest: [Entry]

    init(model: QuickAddModel, lookup: Lookup, onMe: @escaping () -> Void, onPerson: @escaping (Person) -> Void,
         onSplit: @escaping () -> Void, onMore: @escaping () -> Void) {
        self.model = model
        self.lookup = lookup
        self.onMe = onMe
        self.onPerson = onPerson
        self.onSplit = onSplit
        self.onMore = onMore
        var recent = FetchDescriptor<Entry>(predicate: #Predicate { $0.deletedAt == nil },
                                            sortBy: [SortDescriptor(\Entry.date, order: .reverse)])
        recent.fetchLimit = 150
        _latest = Query(recent)
    }

    private var people: [Person] {
        var ids: [UUID] = []
        for e in latest where e.kind == .debit {
            for id in e.otherPeople where !ids.contains(id) { ids.append(id) }
            if ids.count >= 3 { break }
        }
        if case .person(let id) = model.paidFor, !ids.contains(id) { ids.insert(id, at: 0) }
        return ids.compactMap { lookup.people[$0] }.filter { $0.archivedAt == nil }
    }

    var body: some View {
        PaidForRow(paidFor: model.paidFor, personMode: model.personMode, recent: people,
                   splitCount: model.splitPeople.count + (model.splitIncludeMe ? 1 : 0),
                   onMe: onMe, onPerson: onPerson, onSplit: onSplit, onMore: onMore)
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
