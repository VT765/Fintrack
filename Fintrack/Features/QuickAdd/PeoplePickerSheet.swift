import SwiftUI
import SwiftData

/// The "Paid for" row on the Add screen: Me and recent people scroll; Split and
/// More (all people) stay pinned on the right. Tapping the selected person again switches
/// between "pays me back" and "my treat".
struct PaidForRow: View {
    let paidFor: PaidFor
    let personMode: ShareMode
    let recent: [Person]
    let splitCount: Int
    let onMe: () -> Void
    let onPerson: (Person) -> Void
    let onSplit: () -> Void
    let onMore: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        chip(on: paidFor == .me, tint: .white, action: onMe) {
                            Image(systemName: "person.fill").font(.system(size: 10, weight: .bold))
                            Text("Me")
                        }
                        .accessibilityLabel("Paid for me")
                        ForEach(recent) { p in
                            let on = paidFor == .person(p.id)
                            chip(on: on, tint: Theme.color(for: personMode), action: { onPerson(p) }) {
                                if p.kind == .company { Image(systemName: "briefcase.fill").font(.system(size: 10, weight: .bold)) }
                                // Long names end in "…" instead of being cut off.
                                Text(p.name)
                                    .truncationMode(.tail)
                                    .frame(maxWidth: on ? 84 : 104)
                                if on {
                                    Image(systemName: personMode.symbol).font(.system(size: 10, weight: .heavy))
                                    Text(personMode.title).font(.system(size: 11, weight: .bold)).opacity(0.75)
                                }
                            }
                            .id(p.id)
                            .accessibilityLabel(on ? "Paid for \(p.name), \(personMode == .paysBack ? "pays me back" : "my treat")" : "Paid for \(p.name)")
                            .accessibilityHint(on ? "Double tap to switch pays back or treat" : "")
                        }
                    }
                    .padding(.horizontal, 2)
                }
                .scrollBounceBehavior(.basedOnSize)
                // Chips that run past the edge fade out instead of being sliced.
                .mask {
                    HStack(spacing: 0) {
                        Rectangle()
                        LinearGradient(colors: [.black, .clear], startPoint: .leading, endPoint: .trailing).frame(width: 32)
                    }
                }
                .onChange(of: paidFor) {
                    if case .person(let id) = paidFor { withAnimation { proxy.scrollTo(id, anchor: .center) } }
                }
            }
            chip(on: paidFor == .split, tint: Theme.color(for: .paysBack), action: onSplit) {
                Image(systemName: "person.3.fill").font(.system(size: 10, weight: .bold))
                Text(paidFor == .split ? "Split \(splitCount)" : "Split")
            }
            .accessibilityLabel(paidFor == .split ? "Split between \(splitCount)" : "Split")
            chip(on: false, tint: .white, action: onMore) {
                Text("More")
            }
            .accessibilityLabel("More people")
        }
        .frame(height: 38)
        .animation(Theme.Motion.spring, value: paidFor)
        .animation(Theme.Motion.spring, value: personMode)
    }

    private func chip<L: View>(on: Bool, tint: Color, action: @escaping () -> Void,
                               @ViewBuilder label: () -> L) -> some View {
        Button {
            Haptics.select()
            action()
        } label: {
            HStack(spacing: 5) { label() }
                .font(.system(size: 13, weight: on ? .bold : .medium))
                .lineLimit(1)
                .foregroundStyle(on ? Color.black : Theme.textPrimary)
                .padding(.horizontal, 12)
                .frame(height: 34)
                .background(on ? tint : Theme.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(on ? .clear : Theme.separator))
                .contentTransition(.interpolate)
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// Pick one person (single) or several to share a cost with (split).
struct PeoplePickerSheet: View {
    enum Mode: Identifiable {
        case single, split
        var id: Self { self }
    }

    let mode: Mode
    @Bindable var model: QuickAddModel

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Person.name) private var people: [Person]
    @Query(sort: \PeopleGroup.sortOrder) private var groups: [PeopleGroup]

    @State private var newName = ""
    @State private var newGroupId: UUID?
    @State private var picked: [UUID] = []
    @State private var includeMe = true
    @State private var custom = false
    @State private var customText: [UUID: String] = [:]
    @State private var modes: [UUID: ShareMode] = [:]

    private var lookup: Lookup { Lookup(accounts: [], categories: [], people: people, groups: groups) }
    private var activeGroups: [PeopleGroup] { groups.filter { $0.archivedAt == nil } }

    var body: some View {
        NavigationStack {
            List {
                if mode == .split { splitHeader }

                ForEach(activeGroups) { g in
                    let list = people.filter { $0.groupId == g.id && $0.archivedAt == nil }
                    if !list.isEmpty {
                        Section {
                            ForEach(list) { p in
                                Button { tap(p) } label: { row(p) }
                                    .listRowBackground(Theme.elevated)
                            }
                        } header: {
                            Label(g.name, systemImage: g.symbol)
                        } footer: {
                            Text(g.paysBackByDefault ? "Usually pays you back" : "Usually your treat")
                        }
                    }
                }
                let ungrouped = people.filter { p in p.archivedAt == nil && !activeGroups.contains { $0.id == p.groupId } }
                if !ungrouped.isEmpty {
                    Section("Others") {
                        ForEach(ungrouped) { p in
                            Button { tap(p) } label: { row(p) }
                                .listRowBackground(Theme.elevated)
                        }
                    }
                }

                Section("Add someone") {
                    HStack {
                        Image(systemName: "plus.circle.fill").foregroundStyle(Theme.accent)
                        TextField("Name", text: $newName)
                            .submitLabel(.done)
                            .onSubmit(addNew)
                        Menu {
                            ForEach(activeGroups) { g in
                                Button { newGroupId = g.id } label: { Label(g.name, systemImage: g.symbol) }
                            }
                        } label: {
                            Text(activeGroups.first { $0.id == newGroupId }?.name ?? "Group")
                                .font(.subheadline.weight(.semibold))
                        }
                        if !newName.trimmingCharacters(in: .whitespaces).isEmpty {
                            Button("Add", action: addNew).font(.subheadline.weight(.bold))
                        }
                    }
                    .listRowBackground(Theme.elevated)
                }

                if mode == .split, !picked.isEmpty { splitPreview }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(mode == .split ? "Split with" : "Paid for")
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
        .onAppear(perform: start)
    }

    private func start() {
        newGroupId = activeGroups.first { !$0.isCompany && $0.paysBackByDefault }?.id ?? activeGroups.first?.id
        guard mode == .split else { return }
        if model.paidFor == .split {
            picked = model.splitPeople
            includeMe = model.splitIncludeMe
            custom = model.splitCustom
            modes = model.splitModes
            customText = model.customShares.mapValues { Calculator(paise: $0).expression }
        }
    }

    private func row(_ p: Person) -> some View {
        HStack(spacing: 12) {
            Avatar(name: p.name, kind: p.kind, size: 34)
            Text(p.name).foregroundStyle(Theme.textPrimary)
            Spacer()
            if mode == .split {
                Image(systemName: picked.contains(p.id) ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(picked.contains(p.id) ? Theme.accent : Theme.textTertiary)
                    .contentTransition(.symbolEffect(.replace))
            } else if model.paidFor == .person(p.id) {
                Image(systemName: "checkmark").foregroundStyle(Theme.accent)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits((mode == .split ? picked.contains(p.id) : model.paidFor == .person(p.id)) ? .isSelected : [])
    }

    private func tap(_ p: Person) {
        Haptics.select()
        if mode == .split {
            withAnimation(Theme.Motion.snappy) {
                if let i = picked.firstIndex(of: p.id) {
                    picked.remove(at: i)
                } else {
                    picked.append(p.id)
                    if modes[p.id] == nil { modes[p.id] = lookup.defaultMode(for: p.id) }
                }
            }
        } else {
            withAnimation(Theme.Motion.spring) { model.choose(person: p.id, mode: lookup.defaultMode(for: p.id)) }
            dismiss()
        }
    }

    private func addNew() {
        let name = newName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        let group = activeGroups.first { $0.id == newGroupId }
        let p = Person(name: name, kind: group?.isCompany == true ? .company : .person, groupId: group?.id)
        context.insert(p)
        try? context.save()
        newName = ""
        // The new person isn't in `people` until the query refreshes, so resolve their mode here.
        let mode: ShareMode = (group?.paysBackByDefault ?? true) ? .paysBack : .treat
        if self.mode == .split {
            withAnimation(Theme.Motion.snappy) { picked.append(p.id); modes[p.id] = mode }
        } else {
            model.choose(person: p.id, mode: mode)
            dismiss()
        }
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
            Toggle("Include my share", isOn: $includeMe.animation(Theme.Motion.spring))
                .listRowBackground(Theme.elevated)
        } footer: {
            Text("Only your share counts as your spending. Tap Pays back / My treat on a person to switch it.")
        }
    }

    private var customPaise: [UUID: Paise] {
        customText.compactMapValues { text in
            Calculator(expression: text.replacingOccurrences(of: ",", with: ".")).paise
        }
    }

    private var previewShares: [LedgerShare] {
        QuickAddModel.splitShares(total: model.amount, people: picked, includeMe: includeMe, custom: custom,
                                  amounts: customPaise, modes: modes)
    }

    private var splitValid: Bool {
        guard !picked.isEmpty else { return false }
        return model.amount == 0 || Validation.validShares(previewShares, total: model.amount) == nil
    }

    private var splitPreview: some View {
        Section {
            ForEach(previewShares, id: \.personId) { s in
                HStack(spacing: 10) {
                    Text(s.personId.flatMap { id in people.first { $0.id == id }?.name } ?? "You")
                        .fontWeight(s.personId == nil ? .bold : .regular)
                        .lineLimit(1)
                    if let id = s.personId {
                        Button {
                            Haptics.select()
                            modes[id] = s.mode == .paysBack ? .treat : .paysBack
                        } label: {
                            Text(s.mode.title)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(.black)
                                .padding(.horizontal, 8).padding(.vertical, 4)
                                .background(Theme.color(for: s.mode), in: Capsule())
                        }
                        .buttonStyle(.borderless)
                        .accessibilityLabel("\(s.mode.title), switch")
                    }
                    Spacer()
                    if custom, let id = s.personId {
                        TextField("0", text: Binding(get: { customText[id] ?? "" }, set: { customText[id] = $0 }))
                            .keyboardType(.decimalPad)
                            .multilineTextAlignment(.trailing)
                            .frame(width: 100)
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
            if model.amount == 0 {
                Text("Enter the total first; shares update automatically.")
            } else if !splitValid {
                Text(includeMe ? "Others' shares are more than the total." : "Shares must add up to \(Money.format(model.amount)).")
                    .foregroundStyle(Theme.red)
            }
        }
    }

    private func confirmSplit() {
        Haptics.success()
        withAnimation(Theme.Motion.spring) {
            model.setSplit(people: picked, includeMe: includeMe, custom: custom,
                           amounts: customPaise, modes: modes.filter { picked.contains($0.key) })
        }
        dismiss()
    }
}

/// Credit → "Received back": pick who returned money.
struct RepaymentPickerSheet: View {
    @Bindable var model: QuickAddModel
    @Query(sort: \Person.name) private var people: [Person]
    @Query(sort: \PeopleGroup.sortOrder) private var groups: [PeopleGroup]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                ForEach(groups.filter { $0.archivedAt == nil }) { g in
                    let list = people.filter { $0.groupId == g.id && $0.archivedAt == nil }
                    if !list.isEmpty {
                        Section {
                            ForEach(list) { p in row(p) }
                        } header: {
                            Label(g.name, systemImage: g.symbol)
                        }
                    }
                }
                if people.isEmpty {
                    Text("No people yet. Add someone from Debit → Paid for, or in Profile → Settings.")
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

    private func row(_ p: Person) -> some View {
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
        .accessibilityHidden(true)
    }

    private var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        return parts.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }
}
