import SwiftUI
import SwiftData

/// Bottom sheet for Person / Company / Lent / Split.
struct ForPickerSheet: View {
    let mode: ForWhom
    @Bindable var model: QuickAddModel
    let people: [Person]

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""
    @State private var picked: [UUID] = []
    @State private var custom = false
    @State private var customText: [UUID: String] = [:]

    private var kind: PersonKind { mode.personKind ?? .person }
    private var list: [Person] { people.filter { $0.kind == kind && $0.archivedAt == nil } }

    var body: some View {
        NavigationStack {
            List {
                if mode == .split { splitHeader }

                Section {
                    ForEach(list) { p in
                        Button { tap(p) } label: { row(p) }
                            .listRowBackground(Theme.elevated)
                    }
                    HStack {
                        Image(systemName: "plus.circle.fill").foregroundStyle(Theme.color(for: mode))
                        TextField(kind == .company ? "New company" : "New person", text: $newName)
                            .submitLabel(.done)
                            .onSubmit(addNew)
                        if !newName.trimmingCharacters(in: .whitespaces).isEmpty {
                            Button("Add", action: addNew).font(.subheadline.weight(.bold))
                        }
                    }
                    .listRowBackground(Theme.elevated)
                } header: {
                    Text(kind == .company ? "Companies" : "People")
                } footer: {
                    Text(footer)
                }

                if mode == .split, !picked.isEmpty { splitPreview }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                if mode == .split {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Done", action: confirmSplit).disabled(!splitValid).fontWeight(.bold)
                    }
                }
            }
        }
        .onAppear {
            if mode == .split, model.forWhom == .split {
                picked = model.splitPeople
                custom = model.splitCustom
                customText = model.customShares.mapValues { String(Double($0) / 100) }
            }
        }
    }

    private var title: String {
        switch mode {
        case .person: "Spent for"
        case .company: "Company spend"
        case .lent: "Lent to"
        case .split: "Split with"
        case .me: "Me"
        }
    }

    private var footer: String {
        switch mode {
        case .person: "Family or friends. Counts as Non-Personal, not your spending."
        case .company: "Tracked as a claim until the company pays you back."
        case .lent: "They owe you this full amount. Shows in Dues."
        case .split: "Only your share counts as your spending. The rest goes to Dues."
        case .me: ""
        }
    }

    private func row(_ p: Person) -> some View {
        HStack(spacing: 12) {
            Avatar(name: p.name, kind: p.kind, size: 34)
            Text(p.name).foregroundStyle(Theme.textPrimary)
            Spacer()
            if mode == .split {
                Image(systemName: picked.contains(p.id) ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(picked.contains(p.id) ? Theme.orange : Theme.textTertiary)
                    .contentTransition(.symbolEffect(.replace))
            } else if model.forWhom == mode, model.personId == p.id {
                Image(systemName: "checkmark").foregroundStyle(Theme.color(for: mode))
            }
        }
    }

    private func tap(_ p: Person) {
        Haptics.select()
        if mode == .split {
            withAnimation(Theme.Motion.snappy) {
                if let i = picked.firstIndex(of: p.id) { picked.remove(at: i) } else { picked.append(p.id) }
            }
        } else {
            withAnimation(Theme.Motion.spring) {
                model.forWhom = mode
                model.personId = p.id
            }
            dismiss()
        }
    }

    private func addNew() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        let p = Person(name: name, kind: kind)
        context.insert(p)
        try? context.save()
        newName = ""
        tap(p)
    }

    // MARK: Split

    private var splitHeader: some View {
        Section {
            Picker("Split", selection: $custom.animation(Theme.Motion.spring)) {
                Text("Equal").tag(false)
                Text("Custom").tag(true)
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        }
    }

    private var customPaise: [UUID: Paise] {
        customText.compactMapValues { text in
            Calculator(expression: text.replacingOccurrences(of: ",", with: ".")).paise
        }
    }

    private var previewShares: [LedgerShare] {
        let total = model.amount
        if custom {
            let others = picked.map { LedgerShare(personId: $0, amount: customPaise[$0] ?? 0) }
            return [LedgerShare(personId: nil, amount: total - others.reduce(0) { $0 + $1.amount })] + others
        }
        let parts = Ledger.equalShares(total: total, count: picked.count + 1)
        return [LedgerShare(personId: nil, amount: parts[0])]
            + zip(picked, parts.dropFirst()).map { LedgerShare(personId: $0, amount: $1) }
    }

    private var splitValid: Bool {
        guard !picked.isEmpty else { return false }
        return !custom || (previewShares.first?.amount ?? -1) >= 0
    }

    private var splitPreview: some View {
        Section {
            ForEach(previewShares, id: \.personId) { s in
                HStack {
                    Text(s.personId.flatMap { id in people.first { $0.id == id }?.name } ?? "You")
                        .fontWeight(s.personId == nil ? .bold : .regular)
                    Spacer()
                    if custom, let id = s.personId {
                        TextField("0", text: Binding(get: { customText[id] ?? "" }, set: { customText[id] = $0 }))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 110)
                            .font(Theme.Font.amount(17))
                    } else {
                        AmountText(paise: s.amount, size: 17, color: s.amount < 0 ? Theme.red : Theme.textPrimary)
                    }
                }
                .listRowBackground(Theme.elevated)
            }
        } header: {
            Text("Shares of \(Money.format(model.amount))")
        } footer: {
            if model.amount == 0 { Text("Enter the total first; shares update automatically.") }
            else if custom, (previewShares.first?.amount ?? 0) < 0 { Text("Others' shares are more than the total.").foregroundStyle(Theme.red) }
        }
    }

    private func confirmSplit() {
        Haptics.success()
        withAnimation(Theme.Motion.spring) {
            model.forWhom = .split
            model.personId = nil
            model.splitPeople = picked
            model.splitCustom = custom
            model.customShares = customPaise
        }
        dismiss()
    }
}

/// Credit → "Received back": pick who returned money.
struct RepaymentPickerSheet: View {
    @Bindable var model: QuickAddModel
    let people: [Person]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(PersonKind.allCases, id: \.self) { kind in
                    let list = people.filter { $0.kind == kind && $0.archivedAt == nil }
                    if !list.isEmpty {
                        Section(kind == .company ? "Companies" : "People") {
                            ForEach(list) { p in
                                Button {
                                    Haptics.select()
                                    withAnimation(Theme.Motion.spring) {
                                        model.creditType = .repayment
                                        model.repaymentPersonId = p.id
                                    }
                                    dismiss()
                                } label: {
                                    HStack(spacing: 12) {
                                        Avatar(name: p.name, kind: p.kind, size: 34)
                                        Text(p.name).foregroundStyle(Theme.textPrimary)
                                        Spacer()
                                        if model.repaymentPersonId == p.id { Image(systemName: "checkmark").foregroundStyle(Theme.green) }
                                    }
                                }
                                .listRowBackground(Theme.elevated)
                            }
                        }
                    }
                }
                if people.isEmpty {
                    Text("No people yet. Add someone from a Debit → Person, Lent or Split first, or in Profile → Settings.")
                        .font(.subheadline).foregroundStyle(Theme.textSecondary)
                        .listRowBackground(Color.clear)
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Received back from")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } } }
        }
    }
}

struct Avatar: View {
    let name: String
    var kind: PersonKind = .person
    var size: CGFloat = 40

    var body: some View {
        let tint = kind == .company ? Theme.blue : Theme.lilac
        Group {
            if kind == .company {
                Image(systemName: "briefcase.fill").font(.system(size: size * 0.4, weight: .semibold))
            } else {
                Text(initials).font(.system(size: size * 0.38, weight: .bold, design: .rounded))
            }
        }
        .foregroundStyle(tint)
        .frame(width: size, height: size)
        .background(tint.opacity(0.15), in: Circle())
    }

    private var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        return parts.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }
}
