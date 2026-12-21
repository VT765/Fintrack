import SwiftUI
import SwiftData

struct DuesScreen: View {
    @Query(filter: #Predicate<Entry> { $0.deletedAt == nil }) private var entries: [Entry]
    @Query(sort: \Person.name) private var people: [Person]
    @State private var claimFor: Person?
    @State private var showAdd = false

    private var dues: [(person: Person, amount: Paise)] {
        let ledger = entries.ledger
        return people.filter { $0.archivedAt == nil }
            .map { ($0, Ledger.due(person: $0.id, entries: ledger)) }
    }

    var body: some View {
        let all = dues
        let people = all.filter { $0.person.kind == .person }
        let companies = all.filter { $0.person.kind == .company }
        let receive = all.filter { $0.amount > 0 }.reduce(0) { $0 + $1.amount }
        let owe = all.filter { $0.amount < 0 }.reduce(0) { $0 - $1.amount }

        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    HStack(spacing: 12) {
                        DueTotalCard(title: "You'll receive", amount: receive, tint: Theme.green, symbol: "arrow.down.left")
                        DueTotalCard(title: "You owe", amount: owe, tint: Theme.orange, symbol: "arrow.up.right")
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "Company claims",
                                      trailing: Money.format(companies.filter { $0.amount > 0 }.reduce(0) { $0 + $1.amount }) + " pending")
                        if companies.isEmpty {
                            hint("Pick For → Company when you pay for work. It shows here until they reimburse you.")
                        }
                        ForEach(companies, id: \.person.id) { item in
                            ClaimCard(person: item.person, pending: item.amount) { claimFor = item.person }
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        SectionHeader(title: "People")
                        if people.isEmpty {
                            hint("Lend money or split a bill and each person's balance shows up here.")
                        }
                        VStack(spacing: 0) {
                            ForEach(Array(people.sorted { abs($0.amount) > abs($1.amount) }.enumerated()), id: \.element.person.id) { i, item in
                                NavigationLink {
                                    PersonDetail(person: item.person)
                                } label: {
                                    PersonDueRow(person: item.person, amount: item.amount)
                                }
                                .buttonStyle(.plain)
                                if i < people.count - 1 { Divider().overlay(Theme.separator).padding(.leading, 64) }
                            }
                        }
                        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous))
                    }
                }
                .padding(16)
            }
            .background(Theme.background)
            .navigationTitle("Dues")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAdd = true } label: { Image(systemName: "person.badge.plus") }
                        .accessibilityLabel("Add person or company")
                }
            }
            .sheet(item: $claimFor) { p in
                SettleSheet(person: p, pending: Ledger.due(person: p.id, entries: entries.ledger))
                    .presentationDetents([.medium])
                    .presentationBackground(Theme.surface)
            }
            .sheet(isPresented: $showAdd) {
                AddPersonSheet()
                    .presentationDetents([.height(280)])
                    .presentationBackground(Theme.surface)
            }
        }
    }

    private func hint(_ text: String) -> some View {
        Text(text)
            .font(.footnote).foregroundStyle(Theme.textSecondary)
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
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 28, height: 28)
                .background(tint, in: Circle())
            Text(title).font(.caption.weight(.medium)).foregroundStyle(Theme.textSecondary)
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

struct ClaimCard: View {
    let person: Person
    let pending: Paise
    let onClaim: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Avatar(name: person.name, kind: .company, size: 42)
            VStack(alignment: .leading, spacing: 3) {
                Text(person.name).font(.subheadline.weight(.semibold))
                Text(pending > 0 ? "Pending claim" : "All settled").font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 6) {
                AmountText(paise: max(pending, 0), size: 17, weight: .bold, color: pending > 0 ? Theme.blue : Theme.textSecondary)
                if pending > 0 {
                    Button("Mark claimed", action: onClaim)
                        .font(.caption.weight(.bold))
                        .foregroundStyle(.black)
                        .padding(.horizontal, 10).padding(.vertical, 5)
                        .background(Theme.blue, in: Capsule())
                        .buttonStyle(PressableStyle())
                }
            }
        }
        .padding(14)
        .background(Theme.surface, in: RoundedRectangle(cornerRadius: Theme.Radius.medium, style: .continuous))
    }
}

struct PersonDueRow: View {
    let person: Person
    let amount: Paise

    var body: some View {
        HStack(spacing: 12) {
            Avatar(name: person.name, kind: person.kind, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text(person.name).font(.subheadline.weight(.semibold))
                Text(amount > 0 ? "Owes you" : amount < 0 ? "You owe" : "Settled up")
                    .font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            AmountText(paise: abs(amount), size: 16, weight: .bold,
                       color: amount > 0 ? Theme.green : amount < 0 ? Theme.orange : Theme.textTertiary)
            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Theme.textTertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .contentShape(Rectangle())
    }
}

/// Mark Claimed (company) or Record Payment (person).
/// Positive pending → they pay me (credit · repayment). Negative → I pay them (debit · lent).
struct SettleSheet: View {
    let person: Person
    let pending: Paise

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toasts
    @Query(filter: #Predicate<Account> { $0.archivedAt == nil }, sort: \Account.sortOrder) private var accounts: [Account]

    @State private var text = ""
    @State private var accountId: UUID?

    private var incoming: Bool { pending >= 0 }
    private var amount: Paise { Calculator(expression: text.replacingOccurrences(of: ",", with: ".")).paise ?? 0 }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 12) {
                    Avatar(name: person.name, kind: person.kind, size: 44)
                    VStack(alignment: .leading) {
                        Text(person.name).font(.headline)
                        Text(incoming ? "Pending \(Money.format(pending))" : "You owe \(Money.format(-pending))")
                            .font(.subheadline).foregroundStyle(Theme.textSecondary)
                    }
                }
                VStack(alignment: .leading, spacing: 8) {
                    SectionHeader(title: incoming ? "Amount received" : "Amount paid")
                    HStack {
                        Text("₹").font(Theme.Font.amount(30)).foregroundStyle(Theme.textSecondary)
                        TextField("0", text: $text)
                            .keyboardType(.decimalPad)
                            .font(Theme.Font.amount(36, weight: .bold))
                    }
                    .padding(14)
                    .background(Theme.elevated, in: RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
                }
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
                Spacer()
            }
            .padding(20)
            .navigationTitle(person.kind == .company ? "Mark claimed" : "Record payment")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).fontWeight(.bold).disabled(amount <= 0 || accountId == nil)
                }
            }
        }
        .onAppear {
            text = Calculator(paise: abs(pending)).expression
            accountId = UserDefaults.standard.string(forKey: "lastAccountId").flatMap(UUID.init(uuidString:))
                .flatMap { id in accounts.first { $0.id == id }?.id } ?? accounts.first?.id
        }
    }

    private func save() {
        guard let accountId, amount > 0 else { return }
        let e: Entry
        if incoming {
            e = Entry(kind: .credit, amount: amount, date: .now, accountId: accountId)
            e.creditType = .repayment
            e.note = person.kind == .company ? "Claim received" : "Paid back"
        } else {
            e = Entry(kind: .debit, amount: amount, date: .now, accountId: accountId)
            e.forWhom = .lent
            e.note = "Settled up"
        }
        e.personId = person.id
        context.insert(e)
        try? context.save()
        Haptics.success()
        toasts.show(incoming ? "Received \(Money.format(amount))" : "Paid \(Money.format(amount))", actionTitle: "Undo") {
            context.delete(e)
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
                            Text(due > 0 ? "Record payment" : "Pay back").fontWeight(.bold)
                            Spacer()
                            Text(due > 0 ? "Owes \(Money.format(due))" : "You owe \(Money.format(-due))").font(.subheadline.weight(.semibold))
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
                    .presentationDetents([.medium])
                    .presentationBackground(Theme.surface)
            }
    }
}

struct AddPersonSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var kind: PersonKind = .person

    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Picker("Kind", selection: $kind) {
                    Text("Person").tag(PersonKind.person)
                    Text("Company").tag(PersonKind.company)
                }
                .pickerStyle(.segmented)
                TextField(kind == .company ? "Company name" : "Name", text: $name)
                    .padding(14)
                    .background(Theme.elevated, in: RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
                Spacer()
            }
            .padding(20)
            .navigationTitle("Add")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") {
                        context.insert(Person(name: name.trimmingCharacters(in: .whitespaces), kind: kind))
                        try? context.save()
                        Haptics.success()
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
