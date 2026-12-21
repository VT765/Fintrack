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
                        DueTotalCard(title: "You'll get back", amount: receive, tint: Theme.green, symbol: "arrow.down.left")
                        DueTotalCard(title: "You owe", amount: owe, tint: Theme.orange, symbol: "arrow.up.right")
                    }
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)

                    if all.isEmpty {
                        hint("Pay for someone from Add → Paid for. Anyone who pays you back shows up here until they settle.")
                            .listRowInsets(EdgeInsets(top: 12, leading: 0, bottom: 0, trailing: 0))
                            .listRowBackground(Color.clear)
                    }
                }

                ForEach(liveGroups) { g in
                    let list = all.filter { $0.person.groupId == g.id }
                    if !list.isEmpty { section(title: g.name, symbol: g.symbol, list: list) }
                }
                let loose = all.filter { i in !liveGroups.contains { $0.id == i.person.groupId } }
                if !loose.isEmpty { section(title: "Others", symbol: "person.fill", list: loose) }
            }
            .listStyle(.insetGrouped)
            .listSectionSpacing(18)
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .confirmationDialog(deleteTitle, isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible, presenting: deleting) { item in
                Button("Delete \(item.person.name)", role: .destructive) { delete(item.person) }
            } message: { item in
                Text(item.due == 0
                     ? "Their past entries stay in History. You can bring them back from Settings → People & groups."
                     : "\(item.due > 0 ? "They still owe you" : "You still owe them") \(Money.format(abs(item.due))). Their entries stay in History, and you can bring them back from Settings → People & groups.")
            }
            .navigationTitle("Dues")
            .navigationDestination(item: $openPerson) { PersonDetail(person: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAdd = true } label: { Image(systemName: "person.badge.plus") }
                        .accessibilityLabel("Add person")
                }
            }
            .sheet(item: $settleFor) { p in
                SettleSheet(person: p, pending: Ledger.due(person: p.id, entries: entries.ledger))
                    .presentationDetents([.large])
                    .presentationBackground(Theme.surface)
            }
            .sheet(isPresented: $showAdd) {
                AddPersonSheet()
                    .presentationDetents([.height(320)])
                    .presentationBackground(Theme.surface)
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
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Theme.surface)
                    .listRowSeparatorTint(Theme.separator)
                    .alignmentGuide(.listRowSeparatorLeading) { _ in 64 }
                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                        Button { deleting = item } label: { Label("Delete", systemImage: "trash") }
                            .tint(Theme.swipeDelete)
                    }
            }
        } header: {
            HStack(spacing: 6) {
                Image(systemName: symbol).scaledFont(12, weight: .bold).foregroundStyle(Theme.textSecondary)
                SectionHeader(title: title, trailing: pending > 0 ? Money.format(pending) + " pending" : nil)
            }
            .padding(.horizontal, -16)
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

    private func hint(_ text: String) -> some View {
        Text(text)
            .scaledFont(13).foregroundStyle(Theme.textSecondary)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface.opacity(0.6), in: RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
    }
}

struct DueTotalCard: View {
    let title: String
    let amount: Paise
    let tint: Color
    let symbol: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: symbol)
                .scaledFont(13, weight: .bold)
                .foregroundStyle(.black)
                .frame(width: 28, height: 28)
                .background(tint, in: Circle())
            Text(title).scaledFont(12, weight: .medium).foregroundStyle(Theme.textSecondary)
            AmountText(paise: amount, size: 24, weight: .bold)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(colors: [tint.opacity(0.16), Theme.surface], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous).strokeBorder(tint.opacity(0.25)))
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
                    Text(person.name).scaledFont(15, weight: .semibold)
                    Text(status).scaledFont(12).foregroundStyle(Theme.textSecondary).lineLimit(1)
                }
                Spacer()
                AmountText(paise: abs(amount), size: 16, weight: .bold,
                           color: amount > 0 ? Theme.green : amount < 0 ? Theme.orange : Theme.textTertiary)
            }
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isButton)
            VStack(alignment: .trailing, spacing: 6) {
                if amount > 0, let onSettle {
                    Button("Settle", action: onSettle)
                        .scaledFont(12, weight: .bold)
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10).padding(.vertical, 4)
                        .background(Theme.green, in: Capsule())
                        .buttonStyle(PressableStyle())
                        .accessibilityLabel("Settle \(person.name)")
                }
            }
            Image(systemName: "chevron.right").scaledFont(12, weight: .bold).foregroundStyle(Theme.textTertiary)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 14)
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
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    HStack(spacing: 12) {
                        Avatar(name: person.name, kind: person.kind, size: 44)
                        VStack(alignment: .leading) {
                            Text(person.name).scaledFont(17, weight: .semibold)
                            Text(incoming ? "Owes you \(Money.format(pending))" : "You owe \(Money.format(-pending))")
                                .scaledFont(15).foregroundStyle(Theme.textSecondary)
                        }
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        SectionHeader(title: incoming ? "Amount received" : "Amount paid")
                        HStack {
                            Text("₹").scaledFont(30, weight: .semibold, design: .rounded).foregroundStyle(Theme.textSecondary)
                            TextField("0", text: $text)
                                .keyboardType(.decimalPad)
                                .scaledFont(36, weight: .bold, design: .rounded)
                                .accessibilityLabel(incoming ? "Amount received" : "Amount paid")
                        }
                        .padding(14)
                        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
                        if incoming, amount > pending, pending > 0 {
                            Text("That's more than they owe.").scaledFont(13).foregroundStyle(Theme.red)
                        }
                    }
                    if amount > 0 {
                        VStack(alignment: .leading, spacing: 8) {
                            SectionHeader(title: incoming ? "Arrived in" : "Paid from")
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack(spacing: 8) {
                                    ForEach(accounts) { a in
                                        PillChip(title: a.name, symbol: a.kind.symbol, selected: accountId == a.id) { accountId = a.id }
                                    }
                                }
                            }
                        }
                        .transition(.opacity)
                    }
                    if remainder > 0 {
                        VStack(alignment: .leading, spacing: 8) {
                            SectionHeader(title: "The other \(Money.format(remainder))")
                            Picker("Remaining", selection: $rest) {
                                ForEach(Rest.allCases) { Text($0.title).tag($0) }
                            }
                            .pickerStyle(.segmented)
                            Text(restHint).scaledFont(13).foregroundStyle(Theme.textSecondary)
                        }
                        .transition(.opacity)
                    }
                }
                .padding(20)
                .animation(Theme.Motion.spring, value: remainder)
                .animation(Theme.Motion.spring, value: amount > 0)
            }
            .navigationTitle(incoming ? "Settle up" : "Pay back")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).fontWeight(.bold).disabled(!canSave)
                }
            }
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
            toasts.show("Couldn't save this settlement", symbol: "exclamationmark.circle.fill")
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
                    Button {
                        settle = true
                    } label: {
                        HStack {
                            Text(due > 0 ? "Settle up" : "Pay back").fontWeight(.bold)
                            Spacer()
                            Text(due > 0 ? "Owes \(Money.format(due))" : "You owe \(Money.format(-due))").scaledFont(15, weight: .semibold)
                        }
                        .foregroundStyle(.black)
                        .padding(.horizontal, 20)
                        .frame(height: 54)
                        .background(due > 0 ? Theme.green : Theme.orange, in: Capsule())
                    }
                    .buttonStyle(PressableStyle())
                    .padding(.horizontal, 16)
                    .padding(.bottom, 8)
                }
            }
            .sheet(isPresented: $settle) {
                SettleSheet(person: person, pending: due)
                    .presentationDetents([.large])
                    .presentationBackground(Theme.surface)
            }
    }
}

struct AddPersonSheet: View {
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

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                TextField("Name", text: $name)
                    .padding(14)
                    .background(Theme.elevated, in: RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
                HStack {
                    Text("Group").foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Menu {
                        ForEach(liveGroups) { g in
                            Button { groupId = g.id } label: {
                                Label(g.name, systemImage: g.id == groupId ? "checkmark" : g.symbol)
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Image(systemName: group?.symbol ?? "person.2").scaledFont(15, weight: .semibold)
                            Text(group?.name ?? "Group").scaledFont(17, weight: .semibold)
                            Image(systemName: "chevron.up.chevron.down").scaledFont(11, weight: .bold)
                                .foregroundStyle(Theme.textTertiary)
                        }
                        .foregroundStyle(Theme.textPrimary)
                    }
                    .accessibilityLabel("Group")
                    .accessibilityValue(group?.name ?? "None")
                }
                .padding(14)
                .background(Theme.elevated, in: RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
                Text(groupHint)
                    .scaledFont(13).foregroundStyle(Theme.textSecondary)
                Spacer()
            }
            .padding(20)
            .navigationTitle("Add")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        context.insert(Person(name: name.trimmingCharacters(in: .whitespaces),
                                              kind: group?.isCompany == true ? .company : .person, groupId: groupId))
                        try? context.save()
                        Haptics.success()
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        // Defaults to the first pays-back group that isn't companies (Friends).
        .onAppear { groupId = groupId ?? liveGroups.first { !$0.isCompany && $0.paysBackByDefault }?.id ?? liveGroups.first?.id }
    }
}
