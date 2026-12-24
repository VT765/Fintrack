import SwiftUI
import SwiftData

/// Whose money an entry was, for filtering.
enum PaidForFilter: String, CaseIterable, Hashable {
    case mine, forOthers, paysBack, treat

    var title: String {
        switch self {
        case .mine: "Only me"
        case .forOthers: "Paid for others"
        case .paysBack: "Pays me back"
        case .treat: "My treats"
        }
    }

    func matches(_ e: LedgerEntry) -> Bool {
        guard e.kind == .debit else { return false }
        switch self {
        case .mine: return e.mySpending == e.amount
        case .forOthers: return e.mySpending < e.amount
        case .paysBack: return e.toGetBack > 0
        case .treat: return e.onOthers > 0
        }
    }
}

struct HistoryFilter: Equatable {
    var kinds: Set<EntryKind> = []
    var paidFor: Set<PaidForFilter> = []
    var accountId: UUID?
    var categoryId: UUID?
    var personId: UUID?
    var tagId: UUID?

    var isActive: Bool {
        !kinds.isEmpty || !paidFor.isEmpty || accountId != nil || categoryId != nil || personId != nil || tagId != nil
    }
}

struct HistoryScreen: View {
    var body: some View {
        NavigationStack {
            HistoryList(title: "history")
        }
    }
}

/// The history list, usable as a tab or pushed for one account / person.
struct HistoryList: View {
    var title: String
    var fixedAccountId: UUID? = nil
    var fixedPersonId: UUID? = nil
    var fixedTagId: UUID? = nil

    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toasts

    @Query(filter: #Predicate<Entry> { $0.deletedAt == nil }, sort: \Entry.date, order: .reverse) private var entries: [Entry]
    @Query private var accounts: [Account]
    @Query private var categories: [Category]
    @Query(sort: \Person.name) private var people: [Person]
    @Query private var peopleGroups: [PeopleGroup]
    @Query(sort: \Tag.name) private var tags: [Tag]

    @State private var period: Period = .month
    @State private var customRange: ClosedRange<Date> = Calendar.current.date(byAdding: .day, value: -30, to: .now)!...Date.now
    @State private var showCustom = false
    @State private var search = ""
    @State private var searching = false
    @State private var filter = HistoryFilter()
    @State private var showFilters = false
    @State private var editing: Entry?

    private var lookup: Lookup {
        Lookup(accounts: accounts, categories: categories, people: people, groups: peopleGroups, tags: tags)
    }

    private var interval: DateInterval? { period.interval(custom: customRange) }

    private func visible(_ lk: Lookup) -> [Entry] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return entries.filter { e in
            if let interval, !(e.date >= interval.start && e.date < interval.end) { return false }
            if let a = fixedAccountId ?? filter.accountId, e.accountId != a, e.toAccountId != a { return false }
            if let p = fixedPersonId ?? filter.personId {
                if e.personId != p, !e.shares.contains(where: { $0.personId == p }) { return false }
            }
            if !filter.kinds.isEmpty, !filter.kinds.contains(e.kind) { return false }
            if let t = fixedTagId ?? filter.tagId, !e.tagIds.contains(t) { return false }
            if !filter.paidFor.isEmpty {
                let le = e.ledger
                if !filter.paidFor.contains(where: { $0.matches(le) }) { return false }
            }
            if let c = filter.categoryId, lk.root(e.categoryId)?.id != c { return false }
            if !q.isEmpty {
                let names = e.otherPeople.compactMap { lk.people[$0]?.name } + lk.tagNames(e.tagIds)
                let hay = ([e.note, lk.title(for: e), lk.root(e.categoryId)?.name ?? "", lk.tag(for: e) ?? "",
                            lk.accounts[e.accountId]?.name ?? ""] + names).joined(separator: " ").lowercased()
                if !hay.contains(q) { return false }
            }
            return true
        }
    }

    private func days(_ rows: [Entry]) -> [(day: Date, items: [Entry])] {
        let cal = Calendar.current
        let dict = Dictionary(grouping: rows) { cal.startOfDay(for: $0.date) }
        return dict.keys.sorted(by: >).map { ($0, dict[$0]!.sorted { $0.date > $1.date }) }
    }

    var body: some View {
        let lk = lookup
        let rows = visible(lk)
        let ledger = rows.ledger
        List {
            Section {
                if searching {
                    FieldBox(prompt: "Note, category, person, #tag", text: $search, symbol: "magnifyingglass", startsFocused: true)
                        .bareRow(bottom: 14)
                }
                periodChips.bareRow(bottom: 16)
                if filter.isActive { clearFilters.bareRow(bottom: 16) }
                SummaryCard(mySpending: Ledger.mySpending(ledger), forOthers: Ledger.forOthers(ledger),
                            received: Ledger.receivedBack(ledger) + Ledger.income(ledger))
                    .arrives(0)
                    .bareRow()
            }

            if rows.isEmpty {
                let narrowed = !search.isEmpty || filter.isActive
                EmptyState(symbol: narrowed ? "magnifyingglass" : "tray",
                           title: narrowed ? "No matches" : "Nothing here yet",
                           message: narrowed ? "No entries match your search or filters in this period." : "Entries you save show up here, grouped by day.")
                    .bareRow()
            }

            ForEach(days(rows), id: \.day) { group in
                Section {
                    ForEach(group.items) { e in
                        EntryRow(entry: e, lookup: lk)
                            .contentShape(Rectangle())
                            .onTapGesture { Haptics.select(); if e.kind != .writeOff { editing = e } }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) { delete(e) } label: { Label("Delete", systemImage: "trash") }
                                    .tint(Theme.Swipe.remove)
                            }
                            .swipeActions(edge: .leading) {
                                if e.kind != .writeOff {
                                    Button { editing = e } label: { Label("Edit", systemImage: "pencil") }.tint(Theme.Swipe.edit)
                                }
                            }
                            .boxRow()
                    }
                } header: {
                    HStack(alignment: .firstTextBaseline) {
                        Text(group.day.dayTitle).caps(.caption).foregroundStyle(Theme.textSecondary)
                        Spacer()
                        let spent = Ledger.mySpending(group.items.ledger)
                        if spent > 0 {
                            AmountText(paise: spent, size: 13, weight: .semibold, color: Theme.textSecondary)
                        }
                    }
                    .textCase(nil)
                    .boxHeader()
                }
            }
        }
        .boxList()
        .clearOfBar(fixedAccountId != nil || fixedPersonId != nil || fixedTagId != nil)
        .background(Theme.background)
        .scrollDismissesKeyboard(.immediately)
        .navigationTitle(title)
        .toolbar {
            BarButton(symbol: searching ? "xmark" : "magnifyingglass", label: searching ? "Close search" : "Search", on: searching) {
                withAnimation(Theme.Motion.spring) {
                    searching.toggle()
                    if !searching { search = "" }
                }
            }
            BarButton(symbol: "line.3.horizontal.decrease", label: filter.isActive ? "Filters, on" : "Filters", on: filter.isActive) {
                showFilters = true
            }
        }
        .animation(Theme.Motion.spring, value: filter)
        .sheet(item: $editing) { e in
            QuickAddScreen(editing: e, onSaved: {})
                .presentationBackground(Theme.background)
        }
        .sheet(isPresented: $showFilters) {
            FilterSheet(filter: $filter, accounts: accounts.filter { $0.archivedAt == nil },
                        categories: categories.filter { $0.parentId == nil && $0.archivedAt == nil },
                        people: people.filter { $0.archivedAt == nil }, tags: tags.filter { $0.archivedAt == nil },
                        hideAccount: fixedAccountId != nil, hidePerson: fixedPersonId != nil, hideTag: fixedTagId != nil)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showCustom) {
            CustomRangeSheet(range: $customRange)
                .presentationDetents([.medium])
        }
    }

    private var periodChips: some View {
        ChipSlider(options: [Period.today, .week, .month, .year, .all, .custom], selection: period) { p in
            p == .custom && period == .custom ? rangeLabel : p.title
        } onSelect: { p in
            period = p
            if p == .custom { showCustom = true }
        }
    }

    /// Says that a filter is hiding entries, and takes it off.
    private var clearFilters: some View {
        Button {
            Haptics.select()
            filter = HistoryFilter()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: "line.3.horizontal.decrease").font(.caption.weight(.semibold))
                Text("Filtered").font(.subheadline.weight(.semibold))
                Spacer()
                Text("Clear").caps(.caption, weight: .bold)
                Image(systemName: "xmark").font(.caption.weight(.semibold))
            }
            .foregroundStyle(Theme.accent)
            .padding(.horizontal, 14)
            .frame(height: 44)
            .background(Tone.main.tile)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Clear filters")
    }

    private var rangeLabel: String {
        let f = Date.FormatStyle().day().month(.abbreviated)
        return "\(customRange.lowerBound.formatted(f)) – \(customRange.upperBound.formatted(f))"
    }

    private func delete(_ e: Entry) {
        Haptics.warning()
        withAnimation { e.deletedAt = .now }
        try? context.save()
        toasts.show("Entry deleted", symbol: "trash", actionTitle: "Undo") {
            withAnimation { e.deletedAt = nil }
            try? context.save()
        }
    }
}

/// My spending in large, how it compares with what I paid for others, and money in.
struct SummaryCard: View {
    let mySpending: Paise
    let forOthers: Paise
    let received: Paise

    var body: some View {
        Card(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 7) {
                        Circle().fill(Theme.accent).frame(width: 8, height: 8)
                        Text("My spending").caps().foregroundStyle(Theme.textSecondary)
                    }
                    AmountText(paise: mySpending, size: 38, hero: true)
                }
                .accessibilityElement(children: .combine)
                .padding(16)
                SplitBar(parts: [.init(value: mySpending, tone: .main), .init(value: forOthers, tone: .quiet)], height: 6)
                StatRow(stats: [.init(title: "For others", value: forOthers, tone: .quiet),
                                .init(title: "Money in", value: received, color: received > 0 ? Theme.credit : Theme.textPrimary, isPrivate: true)])
            }
        }
    }
}

struct EntryRow: View {
    let entry: Entry
    let lookup: Lookup
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // With very large text there is no room side by side: the amount goes under the words.
        let stacked = typeSize.isAccessibilitySize
        let row = stacked ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 8))
        HStack(alignment: stacked ? .top : .center, spacing: 12) {
            badge
            row {
                words.frame(maxWidth: .infinity, alignment: .leading)
                money(stacked ? .leading : .trailing)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(entry.kind == .writeOff ? [] : .isButton)
    }

    private var words: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(lookup.title(for: entry)).font(.subheadline.weight(.semibold)).nameLines()
            HStack(spacing: 6) {
                if let tag = lookup.tag(for: entry) {
                    Text(tag)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Tone.neutral.tile)
                        .lineLimit(1)
                        // Who it was for matters more than the note, so the note is cut first.
                        .layoutPriority(1)
                }
                Text(detail)
                    .font(.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
            }
        }
    }

    private func money(_ side: HorizontalAlignment) -> some View {
        VStack(alignment: side, spacing: 3) {
            AmountText(paise: entry.amount, sign: sign, size: 16, weight: .bold, color: amountColor,
                       isPrivate: entry.kind == .credit && entry.creditType != .repayment)
            Text(subline).font(.caption2).foregroundStyle(Theme.textTertiary).lineLimit(1)
        }
    }

    @ViewBuilder private var badge: some View {
        switch entry.kind {
        case .transfer:
            SymbolBadge(symbol: "arrow.left.arrow.right", size: 42)
        case .writeOff:
            SymbolBadge(symbol: "checkmark.seal", size: 42)
        case .credit where entry.creditType == .repayment:
            SymbolBadge(symbol: "arrow.uturn.left", size: 42)
        default:
            CategoryBadge(icon: lookup.root(entry.categoryId)?.icon ?? CategoryIcon.fallback, size: 42)
        }
    }

    private var sign: Money.SignStyle {
        switch entry.kind {
        case .debit: .negative
        case .credit: .always
        case .transfer, .writeOff: .none
        }
    }

    private var amountColor: Color {
        switch entry.kind {
        case .debit: Theme.textPrimary
        case .credit: Theme.credit
        case .transfer, .writeOff: Theme.textSecondary
        }
    }

    /// Tags first, then the note, else the account.
    private var detail: String {
        if entry.kind == .writeOff {
            return entry.shares.first?.mode == .treat ? "Counted as spent on them" : "Counted as my spending"
        }
        let tags = lookup.tagNames(entry.tagIds).joined(separator: " ")
        let rest = entry.note.isEmpty ? (entry.kind == .writeOff ? "" : (lookup.accounts[entry.accountId]?.name ?? "")) : entry.note
        return [tags, rest].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private var subline: String {
        if entry.kind == .writeOff { return entry.date.formatted(date: .omitted, time: .shortened) }
        if let mine = entry.partialMyShare { return "Your share \(Money.format(mine))" }
        let time = entry.date.formatted(date: .omitted, time: .shortened)
        let acct = lookup.accounts[entry.accountId]?.name ?? ""
        return entry.kind == .transfer ? time : "\(acct) · \(time)"
    }
}

struct FilterSheet: View {
    @Binding var filter: HistoryFilter
    let accounts: [Account]
    let categories: [Category]
    let people: [Person]
    let tags: [Tag]
    var hideAccount = false
    var hidePerson = false
    var hideTag = false
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SheetPage(title: "Filters", action: "Show entries", perform: { dismiss() }) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    group("Type") {
                        ForEach(EntryKind.allCases, id: \.self) { k in
                            Chip(title: k.title, symbol: k.symbol, selected: filter.kinds.contains(k)) { toggle(&filter.kinds, k) }
                        }
                    }
                    group("Paid for") {
                        ForEach(PaidForFilter.allCases, id: \.self) { f in
                            Chip(title: f.title, selected: filter.paidFor.contains(f)) { toggle(&filter.paidFor, f) }
                        }
                    }
                    if !hideTag, !tags.isEmpty {
                        group("Tag") {
                            ForEach(tags) { t in
                                Chip(title: "#\(t.name)", selected: filter.tagId == t.id) {
                                    filter.tagId = filter.tagId == t.id ? nil : t.id
                                }
                            }
                        }
                    }
                    if !hideAccount {
                        group("Account") {
                            ForEach(accounts) { a in
                                Chip(title: a.name, symbol: a.kind.symbol, selected: filter.accountId == a.id) {
                                    filter.accountId = filter.accountId == a.id ? nil : a.id
                                }
                            }
                        }
                    }
                    group("Category") {
                        ForEach(categories) { c in
                            Chip(title: c.symbolName == nil ? "\(c.icon) \(c.name)" : c.name, symbol: c.symbolName, selected: filter.categoryId == c.id) {
                                filter.categoryId = filter.categoryId == c.id ? nil : c.id
                            }
                        }
                    }
                    if !hidePerson, !people.isEmpty {
                        group("Person") {
                            ForEach(people) { p in
                                Chip(title: p.name, selected: filter.personId == p.id) {
                                    filter.personId = filter.personId == p.id ? nil : p.id
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
            }
        } extra: {
            if filter.isActive {
                Button { Haptics.select(); withAnimation(Theme.Motion.snappy) { filter = HistoryFilter() } } label: {
                    Text("Reset").caps(.caption, weight: .bold).foregroundStyle(Theme.accent)
                        .frame(minHeight: 44).padding(.horizontal, 8).contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
            }
        }
    }

    private func group<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: title)
            FlowLayout(spacing: 9) { content() }
        }
    }

    private func toggle<T: Hashable>(_ set: inout Set<T>, _ v: T) {
        if set.contains(v) { set.remove(v) } else { set.insert(v) }
    }
}

struct CustomRangeSheet: View {
    @Binding var range: ClosedRange<Date>
    @Environment(\.dismiss) private var dismiss
    @State private var start = Date.now
    @State private var end = Date.now

    var body: some View {
        SheetPage(title: "Custom range", action: "Apply", perform: { range = start...end; dismiss() }) {
            SheetForm {
                DatePicker("From", selection: $start, in: ...end, displayedComponents: .date)
                DatePicker("To", selection: $end, in: start...Date.now, displayedComponents: .date)
            }
            .tint(Theme.calendarTint)
        }
        .onAppear { start = range.lowerBound; end = range.upperBound }
    }
}
