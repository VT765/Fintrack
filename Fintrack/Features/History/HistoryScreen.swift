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
            HistoryList(title: "History")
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
    @State private var filter = HistoryFilter()
    @State private var showFilters = false
    @State private var editing: Entry?

    private var lookup: Lookup {
        Lookup(accounts: accounts, categories: categories, people: people, groups: peopleGroups, tags: tags)
    }

    private var interval: DateInterval? { period.interval(custom: customRange) }

    private var visible: [Entry] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        let lk = lookup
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
                let hay = ([e.note, lk.title(for: e), lk.root(e.categoryId)?.name ?? "", lk.tag(for: e)?.0 ?? "",
                            lk.accounts[e.accountId]?.name ?? ""] + names).joined(separator: " ").lowercased()
                if !hay.contains(q) { return false }
            }
            return true
        }
    }

    private var groups: [(day: Date, items: [Entry])] {
        let cal = Calendar.current
        let dict = Dictionary(grouping: visible) { cal.startOfDay(for: $0.date) }
        return dict.keys.sorted(by: >).map { ($0, dict[$0]!.sorted { $0.date > $1.date }) }
    }

    var body: some View {
        let rows = visible
        let ledger = rows.ledger
        List {
            Section {
                periodChips
                    .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 8, trailing: 16))
                SummaryCard(mySpending: Ledger.mySpending(ledger), forOthers: Ledger.forOthers(ledger),
                            received: Ledger.receivedBack(ledger) + Ledger.income(ledger))
                    .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 12, trailing: 16))
            }
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)

            if rows.isEmpty {
                EmptyState(symbol: "tray", title: "Nothing here yet",
                           message: search.isEmpty && !filter.isActive ? "Entries you save show up here, grouped by day." : "No entries match your search or filters.")
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }

            ForEach(groups, id: \.day) { group in
                Section {
                    ForEach(group.items) { e in
                        EntryRow(entry: e, lookup: lookup)
                            .contentShape(Rectangle())
                            .onTapGesture { Haptics.select(); if e.kind != .writeOff { editing = e } }
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) { delete(e) } label: { Label("Delete", systemImage: "trash") }
                                    .tint(Theme.swipeDelete)
                            }
                            .swipeActions(edge: .leading) {
                                if e.kind != .writeOff {
                                    Button { editing = e } label: { Label("Edit", systemImage: "pencil") }.tint(Theme.swipeEdit)
                                }
                            }
                            .listRowBackground(Theme.background)
                            .listRowSeparatorTint(Theme.separator)
                    }
                } header: {
                    HStack {
                        Text(group.day.dayTitle).font(.footnote.weight(.bold)).foregroundStyle(Theme.textPrimary)
                        Spacer()
                        let spent = Ledger.mySpending(group.items.ledger)
                        if spent > 0 {
                            AmountText(paise: spent, size: 13, weight: .semibold, color: Theme.textSecondary)
                        }
                    }
                    .textCase(nil)
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle(title)
        .searchable(text: $search, prompt: "Search notes, categories, people, #tags")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showFilters = true } label: {
                    Image(systemName: filter.isActive ? "line.3.horizontal.decrease.circle.fill" : "line.3.horizontal.decrease.circle")
                        .foregroundStyle(filter.isActive ? Theme.accent : Theme.textPrimary)
                }
                .accessibilityLabel("Filters")
            }
        }
        .animation(Theme.Motion.spring, value: period)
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
                .presentationBackground(Theme.surface)
        }
        .sheet(isPresented: $showCustom) {
            CustomRangeSheet(range: $customRange)
                .presentationDetents([.medium])
                .presentationBackground(Theme.surface)
        }
    }

    private var periodChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach([Period.today, .week, .month, .year, .all, .custom]) { p in
                    PillChip(title: p == .custom && period == .custom ? rangeLabel : p.title, selected: period == p) {
                        period = p
                        if p == .custom { showCustom = true }
                    }
                }
            }
        }
    }

    private var rangeLabel: String {
        let f = Date.FormatStyle().day().month(.abbreviated)
        return "\(customRange.lowerBound.formatted(f)) – \(customRange.upperBound.formatted(f))"
    }

    private func delete(_ e: Entry) {
        Haptics.warning()
        withAnimation { e.deletedAt = .now }
        try? context.save()
        toasts.show("Entry deleted", symbol: "trash.fill", actionTitle: "Undo") {
            withAnimation { e.deletedAt = nil }
            try? context.save()
        }
    }
}

struct SummaryCard: View {
    let mySpending: Paise
    let forOthers: Paise
    let received: Paise

    var body: some View {
        HStack(spacing: 0) {
            stat("My spending", mySpending, Theme.accent)
            divider
            stat("For others", forOthers, Theme.lilac)
            divider
            stat("Money in", received, Theme.green)
        }
        .padding(.vertical, 16)
        .background(
            LinearGradient(colors: [Theme.surface, Theme.elevated.opacity(0.6)], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous).strokeBorder(Theme.separator))
    }

    private var divider: some View {
        Rectangle().fill(Theme.separator).frame(width: 1, height: 36)
    }

    private func stat(_ title: String, _ value: Paise, _ tint: Color) -> some View {
        VStack(spacing: 6) {
            HStack(spacing: 5) {
                Circle().fill(tint).frame(width: 6, height: 6)
                Text(title).font(.caption.weight(.medium)).foregroundStyle(Theme.textSecondary)
            }
            AmountText(paise: value, size: 18, weight: .bold)
        }
        .frame(maxWidth: .infinity)
    }
}

struct EntryRow: View {
    let entry: Entry
    let lookup: Lookup

    var body: some View {
        let root = lookup.root(entry.categoryId)
        HStack(spacing: 12) {
            badge(root)
            VStack(alignment: .leading, spacing: 3) {
                Text(lookup.title(for: entry)).font(.subheadline.weight(.semibold)).lineLimit(1)
                HStack(spacing: 6) {
                    if let (tag, color) = lookup.tag(for: entry) {
                        Text(tag)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(color)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(color.opacity(0.14), in: Capsule())
                            .lineLimit(1)
                    }
                    Text(detail)
                        .font(.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 3) {
                AmountText(paise: entry.amount, sign: sign, size: 16, weight: .bold, color: amountColor)
                Text(subline).font(.caption2).foregroundStyle(Theme.textTertiary).lineLimit(1)
            }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private func badge(_ root: Category?) -> some View {
        switch entry.kind {
        case .transfer:
            Image(systemName: "arrow.left.arrow.right").font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.blue)
                .frame(width: 42, height: 42).background(Theme.blue.opacity(0.15), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        case .writeOff:
            Image(systemName: "checkmark.seal").font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.textSecondary)
                .frame(width: 42, height: 42).background(Theme.elevated, in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        case .credit where entry.creditType == .repayment:
            Image(systemName: "arrow.uturn.left").font(.system(size: 16, weight: .bold)).foregroundStyle(Theme.green)
                .frame(width: 42, height: 42).background(Theme.green.opacity(0.15), in: RoundedRectangle(cornerRadius: 13, style: .continuous))
        default:
            CategoryBadge(icon: root?.icon ?? CategoryIcon.fallback, color: root?.colorHex ?? 0x8E8E93, size: 42)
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
        case .credit: Theme.green
        case .transfer: Theme.blue
        case .writeOff: Theme.textSecondary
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
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    group("Type") {
                        ForEach(EntryKind.allCases, id: \.self) { k in
                            PillChip(title: k.title, selected: filter.kinds.contains(k)) { toggle(&filter.kinds, k) }
                        }
                    }
                    group("Paid for") {
                        ForEach(PaidForFilter.allCases, id: \.self) { f in
                            PillChip(title: f.title, selected: filter.paidFor.contains(f), tint: Theme.lilac) { toggle(&filter.paidFor, f) }
                        }
                    }
                    if !hideTag, !tags.isEmpty {
                        group("Tag") {
                            ForEach(tags) { t in
                                PillChip(title: "#\(t.name)", selected: filter.tagId == t.id) {
                                    filter.tagId = filter.tagId == t.id ? nil : t.id
                                }
                            }
                        }
                    }
                    if !hideAccount {
                        group("Account") {
                            ForEach(accounts) { a in
                                PillChip(title: a.name, symbol: a.kind.symbol, selected: filter.accountId == a.id) {
                                    filter.accountId = filter.accountId == a.id ? nil : a.id
                                }
                            }
                        }
                    }
                    group("Category") {
                        ForEach(categories) { c in
                            PillChip(title: c.symbolName == nil ? "\(c.icon) \(c.name)" : c.name, symbol: c.symbolName, selected: filter.categoryId == c.id, tint: Theme.category(c.colorHex)) {
                                filter.categoryId = filter.categoryId == c.id ? nil : c.id
                            }
                        }
                    }
                    if !hidePerson, !people.isEmpty {
                        group("Person") {
                            ForEach(people) { p in
                                PillChip(title: p.name, selected: filter.personId == p.id, tint: Theme.lilac) {
                                    filter.personId = filter.personId == p.id ? nil : p.id
                                }
                            }
                        }
                    }
                }
                .padding(20)
            }
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Reset") { filter = HistoryFilter() }.disabled(!filter.isActive)
                }
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() }.fontWeight(.bold) }
            }
        }
    }

    private func group<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: title)
            FlowLayout(spacing: 8) { content() }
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
        NavigationStack {
            Form {
                DatePicker("From", selection: $start, in: ...end, displayedComponents: .date)
                DatePicker("To", selection: $end, in: start...Date.now, displayedComponents: .date)
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Custom range")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") { range = start...end; dismiss() }.fontWeight(.bold)
                }
            }
        }
        .onAppear { start = range.lowerBound; end = range.upperBound }
    }
}
