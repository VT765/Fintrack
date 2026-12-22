import SwiftUI
import SwiftData

struct DuesScreen: View {
    @Query(filter: #Predicate<Entry> { $0.deletedAt == nil }) private var entries: [Entry]
    @Query(sort: \Person.name) private var people: [Person]
    @Query(sort: \PeopleGroup.sortOrder) private var groups: [PeopleGroup]
    @State private var settleFor: Person?
    @State private var openPerson: Person?
    @State private var showAdd = false
    @State private var deleting: Item?
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toasts

    private struct Item: Identifiable {
        let person: Person
        let due: Paise
        let paidFor: Paise
        var id: UUID { person.id }
    }

    private var items: [Item] {
        let ledger = entries.ledger
        return people.filter { $0.archivedAt == nil }.map {
            Item(person: $0, due: Ledger.due(person: $0.id, entries: ledger),
                 paidFor: Ledger.paidFor(person: $0.id, entries: ledger))
        }
    }

    var body: some View {
        let all = items
        let receive = all.filter { $0.due > 0 }.reduce(0) { $0 + $1.due }
        let owe = all.filter { $0.due < 0 }.reduce(0) { $0 - $1.due }
        let liveGroups = groups.filter { $0.archivedAt == nil }

        NavigationStack {
            // A List (not a stack) so each person row can be swiped to delete.
            List {
                Section {
                    HStack(spacing: 12) {
                        DueTotalCard(title: "You'll get back", amount: receive, color: Theme.credit, symbol: "arrow.down.left").arrives(0)
                        DueTotalCard(title: "You owe", amount: owe, color: Theme.attention, symbol: "arrow.up.right").arrives(1)
                    }
                    .bareRow()

                    if all.isEmpty {
                        EmptyState(symbol: "person.2", title: "No one here yet",
                                   message: "Pay for someone from Add → Paid for. Anyone who pays you back shows up here until they settle.")
                            .bareRow()
                    }
                }

                ForEach(liveGroups) { g in
                    let list = all.filter { $0.person.groupId == g.id }
                    if !list.isEmpty { section(title: g.name, symbol: g.symbol, list: list) }
                }
                let loose = all.filter { i in !liveGroups.contains { $0.id == i.person.groupId } }
                if !loose.isEmpty { section(title: "Others", symbol: "person", list: loose) }
            }
            .boxList()
            .background(Theme.background)
            .confirmationDialog(deleteTitle, isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible, presenting: deleting) { item in
                Button("Delete \(item.person.name)", role: .destructive) { delete(item.person) }
            } message: { item in
                Text(item.due == 0
                     ? "Their past entries stay in History. You can bring them back from Settings → People & groups."
                     : "\(item.due > 0 ? "They still owe you" : "You still owe them") \(Money.format(abs(item.due))). Their entries stay in History, and you can bring them back from Settings → People & groups.")
            }
            .navigationTitle("dues")
            .navigationDestination(item: $openPerson) { PersonDetail(person: $0) }
            .toolbar { BarButton(symbol: "plus", label: "Add person") { showAdd = true } }
            .sheet(item: $settleFor) { p in
                SettleSheet(person: p, pending: Ledger.due(person: p.id, entries: entries.ledger))
                    .presentationDetents([.large])
            }
            .sheet(isPresented: $showAdd) {
                AddPersonSheet().presentationDetents([.height(AddPersonSheet.height)])
            }
        }
    }

    private func section(title: String, symbol: String, list: [Item]) -> some View {
        let pending = list.filter { $0.due > 0 }.reduce(0) { $0 + $1.due }
        let sorted = list.sorted {
            if ($0.due != 0) != ($1.due != 0) { return $0.due != 0 }
            if abs($0.due) != abs($1.due) { return abs($0.due) > abs($1.due) }
            return $0.person.name < $1.person.name
        }
        return Section {
            ForEach(sorted) { item in
                // The row opens the person; its Settle button is a separate target.
                PersonDueRow(person: item.person, amount: item.due, paidFor: item.paidFor,
                             onOpen: { openPerson = item.person },
                             onSettle: { settleFor = item.person })
                    .boxRow(vertical: 0)
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button { deleting = item } label: { Label("Delete", systemImage: "trash") }
                            .tint(Theme.Swipe.remove)
                    }
            }
        } header: {
            HStack(spacing: 8) {
                Image(systemName: symbol).font(.caption.weight(.medium)).foregroundStyle(Theme.textSecondary)
                    .accessibilityHidden(true)
                SectionHeader(title: title, trailing: pending > 0 ? Money.format(pending) + " pending" : nil)
            }
            .boxHeader()
        }
    }

    private var deleteTitle: String { "Delete \(deleting?.person.name ?? "")?" }

    /// Hides the person (archive), so past entries and the numbers stay right;
    /// they can be restored from Settings → People & groups.
    private func delete(_ person: Person) {
        person.archivedAt = .now
        try? context.save()
        Haptics.success()
        toasts.show("\(person.name) deleted", symbol: "trash")
        deleting = nil
    }
}

/// A total: a raised black card with the number in colour while there is money in it, a
/// flat box when there isn't.
struct DueTotalCard: View {
    let title: String
    let amount: Paise
    let color: Color
    let symbol: String

    var body: some View {
        if amount > 0 {
            HeroCard(tone: .key, rosette: 112) { content(color: color) }
        } else {
            Card(padding: 0) { content(color: Theme.textSecondary) }
        }
    }

    private func content(color: Color) -> some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.system(size: 11, weight: .bold))
                Text(title).font(.footnote.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8).fitsBox()
            }
            .foregroundStyle(Theme.textSecondary)
            AmountText(paise: amount, size: 29, color: color, hero: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct PersonDueRow: View {
    let person: Person
    let amount: Paise
    var paidFor: Paise = 0
    var onOpen: () -> Void = {}
    var onSettle: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 12) {
            HStack(spacing: 12) {
                Avatar(name: person.name, kind: person.kind, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(person.name).font(.subheadline.weight(.semibold)).nameLines()
                    Text(status).font(.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
                }
                Spacer(minLength: 8)
                if amount != 0 {
                    AmountText(paise: abs(amount), size: 16, weight: .bold, color: amount > 0 ? Theme.credit : Theme.attention)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            if amount != 0, let onSettle {
                Button {
                    Haptics.select()
                    onSettle()
                } label: {
                    Text(amount > 0 ? "Settle" : "Pay")
                        .font(.caption.weight(.bold))
                        .fitsBox()
                        .frame(width: 52, height: 28)
                }
                .buttonStyle(BlockStyle(tone: .key))
                .padding(8)
                .contentShape(Rectangle())
                .padding(-8)
                .accessibilityLabel(amount > 0 ? "Settle \(person.name)" : "Pay \(person.name) back")
            } else {
                Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.textTertiary)
                    .accessibilityHidden(true)
            }
        }
        .padding(.vertical, 12)
        .contentShape(Rectangle())
        .onTapGesture {
            Haptics.select()
            onOpen()
        }
    }

    private var status: String {
        if amount > 0 { return "Owes you" }
        if amount < 0 { return "You owe" }
        return paidFor > 0 ? "Settled · paid for \(Money.format(paidFor))" : "Settled up"
    }
}

/// Settle up with someone. Positive pending → they pay me (a repayment), with an
/// option to close whatever is left as my spending or as spent on them.
/// Negative pending → I pay them.
struct SettleSheet: View {
    let person: Person
    let pending: Paise

    enum Rest: String, CaseIterable, Identifiable {
        case keep, mine, treat
        var id: Self { self }
        var title: String {
            switch self {
            case .keep: "Keep pending"
            case .mine: "My spending"
            case .treat: "Spent on them"
            }
        }
    }

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toasts
    @Query(filter: #Predicate<Account> { $0.archivedAt == nil }, sort: \Account.sortOrder) private var accounts: [Account]

    @State private var text = ""
    @State private var accountId: UUID?
    @State private var rest: Rest = .keep

    private var incoming: Bool { pending >= 0 }
    private var amount: Paise { Calculator(expression: text.replacingOccurrences(of: ",", with: ".")).paise ?? 0 }
    private var remainder: Paise { incoming ? max(pending - amount, 0) : 0 }
    private var closesRest: Bool { remainder > 0 && rest != .keep }

    private var canSave: Bool {
        if amount > 0 { return accountId != nil && (!incoming || amount <= pending || pending == 0) }
        return closesRest
    }

    var body: some View {
        SheetPage(title: incoming ? "Settle up" : "Pay back", action: "Save",
                  enabled: canSave, perform: save) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    HStack(spacing: 12) {
                        Avatar(name: person.name, kind: person.kind, size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(person.name).font(.headline)
                            Text(incoming ? "Owes you \(Money.format(pending))" : "You owe \(Money.format(-pending))")
                                .font(.subheadline).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: incoming ? "Amount received" : "Amount paid")
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("₹").font(Theme.Font.hero(26)).foregroundStyle(incoming ? Theme.credit : Theme.textTertiary)
                            TextField("0", text: $text)
                                .keyboardType(.decimalPad)
                                .font(Theme.Font.hero(40))
                                .accessibilityLabel(incoming ? "Amount received" : "Amount paid")
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 10)
                        .background(Theme.background)
                        .overlay(Rectangle().strokeBorder(Theme.outline).allowsHitTesting(false))
                        if incoming, amount > pending, pending > 0 {
                            Text("That's more than they owe.").font(.footnote).foregroundStyle(Theme.danger)
                        }
                    }
                    if amount > 0 {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionHeader(title: incoming ? "Arrived in" : "Paid from")
                            FlowLayout(spacing: 9) {
                                ForEach(accounts) { a in
                                    Chip(title: a.name, symbol: a.kind.symbol, selected: accountId == a.id) { accountId = a.id }
                                }
                            }
                        }
                        .transition(.opacity)
                    }
                    if remainder > 0 {
                        VStack(alignment: .leading, spacing: 10) {
                            SectionHeader(title: "The other \(Money.format(remainder))")
                            SegmentSwitch(options: Rest.allCases, selection: $rest) { $0.title }
                            Text(restHint).font(.footnote).foregroundStyle(Theme.textSecondary)
                                .contentTransition(.opacity)
                        }
                        .transition(.opacity)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 20)
                .animation(Theme.Motion.spring, value: remainder)
                .animation(Theme.Motion.spring, value: amount > 0)
            }
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear {
            text = Calculator(paise: abs(pending)).expression
            accountId = UserDefaults.standard.string(forKey: "lastAccountId").flatMap(UUID.init(uuidString:))
                .flatMap { id in accounts.first { $0.id == id }?.id } ?? accounts.first?.id
        }
    }

    private var restHint: String {
        switch rest {
        case .keep: "Stays in Dues until they pay the rest."
        case .mine: "They won't pay it: it becomes part of your spending, and the balance closes."
        case .treat: "Consider it a treat: it counts as spent on others, and the balance closes."
        }
    }

    private func save() {
        var made: [Entry] = []
        if amount > 0, let accountId {
            let e: Entry
            if incoming {
                e = Entry(kind: .credit, amount: amount, date: .now, accountId: accountId)
                e.creditType = .repayment
                e.personId = person.id
                e.note = person.kind == .company ? "Claim received" : "Paid back"
            } else {
                e = Entry(kind: .debit, amount: amount, date: .now, accountId: accountId)
                e.note = "Settled up"
                let share = Share(personId: person.id, amount: amount, mode: .paysBack)
                context.insert(share)
                share.entry = e
            }
            context.insert(e)
            made.append(e)
        }
        if closesRest {
            let w = Entry(kind: .writeOff, amount: remainder, date: .now, accountId: Ledger.noAccount)
            w.personId = person.id
            w.note = rest == .mine ? "Closed · my spending" : "Closed · my treat"
            let share = rest == .mine ? Share(personId: nil, amount: remainder, mode: .mine)
                                      : Share(personId: person.id, amount: remainder, mode: .treat)
            context.insert(w)
            context.insert(share)
            share.entry = w
            made.append(w)
        }
        guard !made.isEmpty else { return }
        if made.contains(where: { Validation.validate($0.ledger) != nil }) {
            made.forEach(context.delete)
            Haptics.error()
            toasts.show("Couldn't save this settlement", symbol: "exclamationmark")
            return
        }
        try? context.save()
        Haptics.success()
        let message = amount > 0 ? (incoming ? "Received \(Money.format(amount))" : "Paid \(Money.format(amount))")
                                 : "Closed \(Money.format(remainder))"
        toasts.show(message, actionTitle: "Undo") {
            made.forEach(context.delete)
            try? context.save()
        }
        dismiss()
    }
}

struct PersonDetail: View {
    let person: Person
    @Query(filter: #Predicate<Entry> { $0.deletedAt == nil }) private var entries: [Entry]
    @State private var settle = false

    var body: some View {
        let due = Ledger.due(person: person.id, entries: entries.ledger)
        HistoryList(title: person.name, fixedPersonId: person.id)
            .safeAreaInset(edge: .bottom) {
                if due != 0 {
                    MainButton(title: due > 0 ? "Settle up" : "Pay back",
                               detail: due > 0 ? "Owes \(Money.format(due))" : "You owe \(Money.format(-due))") {
                        Haptics.select()
                        settle = true
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }
            }
            .sheet(isPresented: $settle) {
                SettleSheet(person: person, pending: due).presentationDetents([.large])
            }
    }
}

struct AddPersonSheet: View {
    /// Tall enough for the form and its button.
    static let height: CGFloat = 356

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \PeopleGroup.sortOrder) private var groups: [PeopleGroup]
    @State private var name = ""
    @State private var groupId: UUID?

    private var liveGroups: [PeopleGroup] { groups.filter { $0.archivedAt == nil } }
    private var group: PeopleGroup? { liveGroups.first { $0.id == groupId } }

    private var groupHint: String {
        guard let group else { return "" }
        if group.isCompany { return "A company you claim expenses from. What you pay for it waits in Dues until it reimburses you." }
        return group.paysBackByDefault
            ? "Paying for them counts as “pays me back”, so Dues tracks it."
            : "Paying for them counts as a treat: spent on others, nothing to get back."
    }

    private var clean: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        SheetPage(title: "Add person", action: "Add", enabled: !clean.isEmpty, perform: add) {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 12) {
                    // Their initials, as you type them.
                    Avatar(name: clean.isEmpty ? "?" : name, kind: group?.isCompany == true ? .company : .person, size: 48)
                        .animation(Theme.Motion.snappy, value: name)
                    FieldBox(prompt: "Name", text: $name)
                }
                PickRow(title: "Group", options: liveGroups.map { Optional($0.id) }, selection: $groupId,
                        symbol: { id in liveGroups.first { $0.id == id }?.symbol }) { id in liveGroups.first { $0.id == id }?.name ?? "None" }
                    .frame(minHeight: 48)
                    .padding(.horizontal, 14)
                    .overlay(Rectangle().strokeBorder(Theme.outline).allowsHitTesting(false))
                Text(groupHint).font(.footnote).foregroundStyle(Theme.textSecondary)
            }
            .padding(.horizontal, 20)
        }
        // Defaults to the first pays-back group that isn't companies (Friends).
        .onAppear { groupId = groupId ?? liveGroups.first { !$0.isCompany && $0.paysBackByDefault }?.id ?? liveGroups.first?.id }
    }

    private func add() {
        context.insert(Person(name: clean, kind: group?.isCompany == true ? .company : .person, groupId: groupId))
        try? context.save()
        Haptics.success()
        dismiss()
    }
}
