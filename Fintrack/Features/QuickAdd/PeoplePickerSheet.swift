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
                        chip(on: paidFor == .me, action: onMe) {
                            Image(systemName: "person.fill").font(.system(size: 10, weight: .bold))
                            Text("Me")
                        }
                        .accessibilityLabel("Paid for me")
                        ForEach(recent) { p in
                            let on = paidFor == .person(p.id)
                            chip(on: on, action: { onPerson(p) }) {
                                if p.kind == .company { Image(systemName: "briefcase.fill").font(.system(size: 10, weight: .bold)) }
                                // Long names end in "…" instead of being cut off.
                                Text(p.name)
                                    .truncationMode(.tail)
                                    .frame(maxWidth: on ? 84 : 104)
                                if on {
                                    Image(systemName: personMode.symbol).font(.system(size: 10, weight: .heavy))
                                        .contentTransition(.symbolEffect(.replace))
                                    Text(personMode.title).font(.system(size: 11, weight: .bold))
                                }
                            }
                            .id(p.id)
                            .accessibilityLabel(on ? "Paid for \(p.name), \(personMode == .paysBack ? "pays me back" : "my treat")" : "Paid for \(p.name)")
                            .accessibilityHint(on ? "Double tap to switch pays back or treat" : "")
                        }
                    }
                    // Room for the chosen chip's sides, which stick out past it.
                    .padding(.trailing, Theme.depth)
                    .padding(.vertical, 5)
                }
                .scrollBounceBehavior(.basedOnSize)
                .fadesAtEdges()
                .onChange(of: paidFor) {
                    if case .person(let id) = paidFor { withAnimation { proxy.scrollTo(id, anchor: .center) } }
                }
            }
            chip(on: paidFor == .split, action: onSplit) {
                Image(systemName: "person.3.fill").font(.system(size: 10, weight: .bold))
                Text(paidFor == .split ? "Split \(splitCount)" : "Split")
            }
            .accessibilityLabel(paidFor == .split ? "Split between \(splitCount)" : "Split")
            chip(on: false, action: onMore) {
                Text("More")
            }
            .accessibilityLabel("More people")
        }
        // Drawn 38 points high, touchable over 44.
        .frame(height: 44)
        .padding(.vertical, -3)
        .animation(Theme.Motion.spring, value: paidFor)
        .animation(Theme.Motion.spring, value: personMode)
    }

    private func chip<L: View>(on: Bool, action: @escaping () -> Void,
                               @ViewBuilder label: () -> L) -> some View {
        Button {
            Haptics.select()
            action()
        } label: {
            HStack(spacing: 5) { label() }
                .font(.system(size: 13, weight: on ? .bold : .medium))
                .lineLimit(1)
                .padding(.horizontal, 11)
                .frame(height: 34)
                .contentTransition(.interpolate)
        }
        .buttonStyle(ChipStyle(selected: on))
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
        SheetPage(title: mode == .split ? "Split with" : "Paid for", action: splitAction,
                  enabled: splitValid, problem: splitProblem, perform: confirmSplit) {
            SheetForm {
                if mode == .split { splitHeader }

                ForEach(activeGroups) { g in
                    let list = people.filter { $0.groupId == g.id && $0.archivedAt == nil }
                    if !list.isEmpty {
                        Section {
                            ForEach(list) { p in row(p) }
                        } header: {
                            GroupHeading(name: g.name, symbol: g.symbol, paysBack: g.paysBackByDefault)
                        }
                    }
                }
                let ungrouped = people.filter { p in p.archivedAt == nil && !activeGroups.contains { $0.id == p.groupId } }
                if !ungrouped.isEmpty {
                    Section(caps: "Others") { ForEach(ungrouped) { p in row(p) } }
                }
                Section(caps: "Add someone") { addRow.bareRow() }
            }
        }
        .onAppear(perform: start)
    }

    /// A new name, the group it goes in, and Add once there is a name.
    private var addRow: some View {
        let ready = !newName.trimmingCharacters(in: .whitespaces).isEmpty
        return HStack(spacing: 8) {
            FieldBox(prompt: "Name", text: $newName)
                .submitLabel(.done)
                .onSubmit(addNew)
            Menu {
                ForEach(activeGroups) { g in
                    Button { newGroupId = g.id } label: { Label(g.name, systemImage: g.id == newGroupId ? "checkmark" : g.symbol) }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(activeGroups.first { $0.id == newGroupId }?.name ?? "Group").lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(Theme.textTertiary)
                }
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Theme.textPrimary)
                .fitsBox()
                .padding(.horizontal, 12)
                .frame(height: 48)
                .overlay(Rectangle().strokeBorder(Theme.outline))
                .contentShape(Rectangle())
            }
            .accessibilityLabel("Group for the new person")
            if ready {
                Button(action: addNew) { Text("Add").font(.subheadline.weight(.bold)).fitsBox().frame(width: 52, height: 45) }
                    .buttonStyle(BlockStyle())
                    .transition(.scale(scale: 0.6, anchor: .trailing).combined(with: .opacity))
            }
        }
        .animation(Theme.Motion.snappy, value: ready)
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

    /// One person. In a split, everything about their share is in their own row.
    @ViewBuilder private func row(_ p: Person) -> some View {
        let on = mode == .split ? picked.contains(p.id) : model.paidFor == .person(p.id)
        let share = on && mode == .split ? previewShares.first { $0.personId == p.id } : nil
        HStack(spacing: 10) {
            Button { tap(p) } label: {
                HStack(spacing: 12) {
                    if mode == .split { TickBox(on: on) }
                    Avatar(name: p.name, kind: p.kind, size: 34)
                    Text(p.name).foregroundStyle(Theme.textPrimary).nameLines()
                    Spacer(minLength: 0)
                    if mode == .single, on { Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(Theme.accent) }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PressableStyle())
            .accessibilityAddTraits(on ? .isSelected : [])
            if let share {
                Button {
                    Haptics.select()
                    withAnimation(Theme.Motion.snappy) { modes[p.id] = share.mode == .paysBack ? .treat : .paysBack }
                } label: {
                    Text(share.mode.title).font(.caption.weight(.bold)).fitsBox().padding(.horizontal, 8).frame(height: 26)
                }
                .buttonStyle(BlockStyle(tone: .key, depth: 2))
                .padding(8)
                .contentShape(Rectangle())
                .padding(-8)
                .accessibilityLabel("\(p.name): \(share.mode.title). Switch")
                shareAmount(share).frame(minWidth: custom ? 88 : 62, maxWidth: 88, alignment: .trailing).fixedSize(horizontal: !custom, vertical: false)
            }
        }
        .frame(minHeight: 34)
    }

    /// What someone's share comes to, or a field for it when shares are custom.
    @ViewBuilder private func shareAmount(_ share: LedgerShare) -> some View {
        if custom, let id = share.personId {
            TextField("0", text: Binding(get: { customText[id] ?? "" }, set: { customText[id] = $0 }))
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .font(.callout.weight(.semibold))
                .fitsBox()
                .padding(.horizontal, 8)
                .frame(height: 34)
                .background(Theme.background)
                .overlay(Rectangle().strokeBorder(Theme.outline).allowsHitTesting(false))
                .accessibilityLabel("Share of \(people.first { $0.id == id }?.name ?? "this person")")
        } else {
            AmountText(paise: share.amount, size: 16, color: share.amount < 0 ? Theme.danger : Theme.textPrimary)
        }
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

    @ViewBuilder private var splitHeader: some View {
        Section {
            SegmentSwitch(options: [false, true], selection: $custom) { $0 ? "Custom" : "Equal" }
                .bareRow(bottom: 2)
        } footer: {
            Footnote(model.amount == 0 ? "Enter the total first; shares update by themselves."
                                       : "Shares of \(Money.format(model.amount)). Only yours counts as your spending.")
        }
        Section {
            HStack(spacing: 10) {
                Button {
                    Haptics.select()
                    withAnimation(Theme.Motion.snappy) { includeMe.toggle() }
                } label: {
                    HStack(spacing: 12) {
                        TickBox(on: includeMe)
                        Image(systemName: "person.fill").font(.system(size: 14, weight: .semibold)).foregroundStyle(Tone.main.label)
                            .frame(width: 34, height: 34)
                            .background(Tone.main.color, in: Circle())
                        Text("You").fontWeight(.semibold)
                        Spacer(minLength: 0)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel("Include my share")
                .accessibilityAddTraits(includeMe ? .isSelected : [])
                if includeMe, let mine = previewShares.first(where: { $0.personId == nil }) { shareAmount(mine) }
            }
            .frame(minHeight: 34)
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

    private var splitAction: String? {
        guard mode == .split else { return nil }
        return picked.isEmpty ? "Choose people" : "Split between \(picked.count + (includeMe ? 1 : 0))"
    }

    private var splitProblem: String? {
        guard mode == .split, !picked.isEmpty, !splitValid else { return nil }
        return includeMe ? "The others' shares are more than the total." : "Shares must add up to \(Money.format(model.amount))."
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
        SheetPage(title: "Received back from") {
            SheetForm {
                ForEach(groups.filter { $0.archivedAt == nil }) { g in
                    let list = people.filter { $0.groupId == g.id && $0.archivedAt == nil }
                    if !list.isEmpty {
                        Section { ForEach(list) { p in row(p) } } header: { GroupHeading(name: g.name, symbol: g.symbol) }
                    }
                }
                if people.isEmpty {
                    Text("No people yet. Add someone from Debit → Paid for, or in Profile → Settings.")
                        .font(.subheadline).foregroundStyle(Theme.textSecondary)
                        .bareRow()
                }
            }
        }
    }

    private func row(_ p: Person) -> some View {
        let on = model.repaymentPersonId == p.id
        return Button {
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
                if on { Image(systemName: "checkmark").font(.body.weight(.semibold)).foregroundStyle(Theme.accent) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The heading over a group of people, with what paying for them usually means.
struct GroupHeading: View {
    let name: String
    let symbol: String
    var paysBack: Bool? = nil

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.caption.weight(.medium)).foregroundStyle(Theme.textSecondary)
                .accessibilityHidden(true)
            Text(name).caps(.caption).foregroundStyle(Theme.textSecondary).accessibilityAddTraits(.isHeader)
            Spacer()
            if let paysBack { ModeKey(paysBack: paysBack) }
        }
        .textCase(nil)
        .boxHeader()
    }
}

/// A person's initials in a circle, or a company's briefcase in a square.
struct Avatar: View {
    let name: String
    var kind: PersonKind = .person
    var size: CGFloat = 40

    var body: some View {
        Group {
            if kind == .company {
                Image(systemName: "briefcase.fill").font(.system(size: size * 0.4, weight: .semibold))
            } else {
                Text(initials).font(.system(size: size * 0.38, weight: .bold))
            }
        }
        .foregroundStyle(Theme.textPrimary)
        .frame(width: size, height: size)
        .background(Theme.raised, in: kind == .company ? AnyShape(Rectangle()) : AnyShape(Circle()))
        .accessibilityHidden(true)
    }

    private var initials: String {
        let parts = name.split(separator: " ").prefix(2)
        return parts.compactMap { $0.first.map(String.init) }.joined().uppercased()
    }
}
