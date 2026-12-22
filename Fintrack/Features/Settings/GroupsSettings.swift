import SwiftUI
import SwiftData

// MARK: - People & groups

/// People and companies, listed by their group. Each group decides whether paying
/// for its members counts as "pays me back" or "my treat"; a person can override it.
struct PeopleSettings: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Person.name) private var people: [Person]
    @Query(sort: \PeopleGroup.sortOrder) private var groups: [PeopleGroup]
    @State private var adding = false
    @State private var editing: Person?

    private var liveGroups: [PeopleGroup] { groups.filter { $0.archivedAt == nil } }

    var body: some View {
        PageList {
            Section {
                NavigationLink { PeopleGroupsSettings() } label: {
                    Label("Edit groups", symbol: "folder.badge.gearshape")
                }
            } footer: {
                Footnote("A group's default decides how paying for its people counts. Tap a person to change just them.")
            }
            ForEach(liveGroups) { g in
                let list = people.filter { $0.groupId == g.id && $0.archivedAt == nil }
                Section {
                    if list.isEmpty { Text("No one yet").foregroundStyle(Theme.textTertiary) }
                    ForEach(list) { p in row(p) }
                } header: {
                    GroupHeading(name: g.name, symbol: g.symbol, paysBack: g.paysBackByDefault)
                }
            }
            let loose = people.filter { p in p.archivedAt == nil && !liveGroups.contains { $0.id == p.groupId } }
            if !loose.isEmpty {
                Section(caps: "No group") { ForEach(loose) { p in row(p) } }
            }
            let archived = people.filter { $0.archivedAt != nil }
            if !archived.isEmpty {
                Section(caps: "Archived") {
                    ForEach(archived) { p in
                        Text(p.name).opacity(0.6)
                            .swipeActions { Button("Restore") { p.archivedAt = nil; try? context.save() }.tint(Theme.Swipe.plain) }
                    }
                }
            }
        }
        .navigationTitle("people & groups")
        .toolbar { BarButton(symbol: "plus", label: "Add person") { adding = true } }
        .sheet(isPresented: $adding) { AddPersonSheet().presentationDetents([.height(AddPersonSheet.height)]) }
        .sheet(item: $editing) { p in PersonEditor(person: p) }
    }

    private func row(_ p: Person) -> some View {
        Button { editing = p } label: {
            HStack(spacing: 12) {
                Avatar(name: p.name, kind: p.kind, size: 34)
                Text(p.name).foregroundStyle(Theme.textPrimary)
                Spacer()
                if let paysBack = p.paysBackOverride { ModeKey(paysBack: paysBack) }
            }
        }
        .swipeActions {
            Button("Archive") { p.archivedAt = .now; try? context.save() }.tint(Theme.Swipe.remove)
        }
    }
}

struct PersonEditor: View {
    @Bindable var person: Person
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \PeopleGroup.sortOrder) private var groups: [PeopleGroup]

    @State private var name = ""
    @State private var groupId: UUID?
    /// 0 = group default, 1 = pays back, 2 = my treat
    @State private var mode = 0

    private var clean: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        SheetPage(title: "Edit person", action: "Save", enabled: !clean.isEmpty, perform: save) {
            SheetForm {
                HStack(spacing: 12) {
                    Avatar(name: clean.isEmpty ? "?" : name, kind: person.kind, size: 48)
                        .animation(Theme.Motion.snappy, value: name)
                    FieldBox(prompt: "Name", text: $name)
                }
                .bareRow(bottom: 6)
                PickRow(title: "Group", options: groups.filter { $0.archivedAt == nil }.map { Optional($0.id) }, selection: $groupId,
                        symbol: { id in groups.first { $0.id == id }?.symbol }) { id in groups.first { $0.id == id }?.name ?? "None" }
                Section {
                    SegmentSwitch(options: [0, 1, 2], selection: $mode) {
                        ["Group default", "Pays back", "My treat"][$0]
                    }
                    .bareRow()
                } header: {
                    BoxHeading(title: "When I pay for them")
                } footer: {
                    Footnote("You can still switch it on any single entry.")
                }
                Button(person.archivedAt == nil ? "Archive person" : "Restore person") {
                    person.archivedAt = person.archivedAt == nil ? .now : nil
                    try? context.save()
                    dismiss()
                }
                .foregroundStyle(person.archivedAt == nil ? Theme.danger : Theme.accent)
            }
        }
        .onAppear {
            name = person.name
            groupId = person.groupId
            mode = person.paysBackOverride.map { $0 ? 1 : 2 } ?? 0
        }
    }

    private func save() {
        person.name = clean
        person.groupId = groupId
        if let g = groups.first(where: { $0.id == groupId }) { person.kind = g.isCompany ? .company : .person }
        person.paysBackOverride = mode == 0 ? nil : mode == 1
        try? context.save()
        Haptics.success()
        dismiss()
    }
}

struct PeopleGroupsSettings: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \PeopleGroup.sortOrder) private var groups: [PeopleGroup]
    @State private var editing: PeopleGroup?
    @State private var adding = false
    @State private var editMode: EditMode = .inactive

    var body: some View {
        PageList {
            Section {
                ForEach(groups.filter { $0.archivedAt == nil }) { g in
                    Button { editing = g } label: {
                        HStack {
                            Label(g.name, symbol: g.symbol)
                            Spacer()
                            // Clear of the drag handle.
                            ModeKey(paysBack: g.paysBackByDefault).padding(.trailing, editMode.isEditing ? 14 : 0)
                        }
                    }
                }
                .onMove(perform: move)
            } footer: {
                Footnote("Make groups like Office, Roommates or Cousins. Drag to reorder.")
            }
            let archived = groups.filter { $0.archivedAt != nil }
            if !archived.isEmpty {
                Section(caps: "Archived") {
                    ForEach(archived) { g in
                        Label(g.name, systemImage: g.symbol).opacity(0.6)
                            .swipeActions { Button("Restore") { g.archivedAt = nil; try? context.save() }.tint(Theme.Swipe.plain) }
                    }
                }
            }
        }
        .navigationTitle("people groups")
        .toolbar {
            ReorderButton(mode: $editMode)
            BarButton(symbol: "plus", label: "Add group") { adding = true }
        }
        .environment(\.editMode, $editMode)
        .sheet(item: $editing) { g in GroupEditor(kind: .people, peopleGroup: g, nextOrder: groups.count) }
        .sheet(isPresented: $adding) { GroupEditor(kind: .people, nextOrder: groups.count) }
    }

    private func move(from: IndexSet, to: Int) {
        var items = groups.filter { $0.archivedAt == nil }
        items.move(fromOffsets: from, toOffset: to)
        for (i, g) in items.enumerated() { g.sortOrder = i }
        try? context.save()
    }
}

// MARK: - Tags

/// Tag groups (Trips, Events, Projects…) and their #tags. A pinned tag is added
/// to every new entry until it is unpinned.
struct TagsSettings: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \TagGroup.sortOrder) private var groups: [TagGroup]
    @Query(sort: \Tag.name) private var tags: [Tag]
    @State private var active = ActiveTags.ids
    @State private var editingTag: Tag?
    @State private var editingGroup: TagGroup?
    @State private var addingTagTo: TagGroup?
    @State private var addingGroup = false

    private var liveGroups: [TagGroup] { groups.filter { $0.archivedAt == nil } }

    var body: some View {
        PageList {
            Text("Tags label what an entry was about — a trip, an event, a project. They never change your spending numbers. Pin a tag to add it to every new entry (great during a trip).")
                .font(.subheadline).foregroundStyle(Theme.textSecondary)
                .bareRow()
            ForEach(liveGroups) { g in
                Section {
                    ForEach(tags.filter { $0.groupId == g.id && $0.archivedAt == nil }) { t in row(t) }
                    Button { addingTagTo = g } label: { Label("Add tag", systemImage: "plus").foregroundStyle(Theme.accent) }
                } header: {
                    HStack(spacing: 8) {
                        Image(systemName: g.symbol).font(.caption.weight(.medium)).foregroundStyle(Theme.textSecondary)
                        SectionHeader(title: g.name)
                        Button { editingGroup = g } label: {
                            Text("Edit").caps(.caption, weight: .bold).foregroundStyle(Theme.edit)
                                .frame(minWidth: 44, minHeight: 32, alignment: .trailing)
                                .contentShape(Rectangle().inset(by: -6))
                        }
                        .textCase(nil)
                        .accessibilityLabel("Edit \(g.name)")
                    }
                    .boxHeader()
                }
            }
            let loose = tags.filter { t in t.archivedAt == nil && !liveGroups.contains { $0.id == t.groupId } }
            if !loose.isEmpty {
                Section(caps: "No group") { ForEach(loose) { t in row(t) } }
            }
            let archived = tags.filter { $0.archivedAt != nil }
            if !archived.isEmpty {
                Section(caps: "Archived") {
                    ForEach(archived) { t in
                        Text("#\(t.name)").opacity(0.6)
                            .swipeActions { Button("Restore") { t.archivedAt = nil; try? context.save() }.tint(Theme.Swipe.plain) }
                    }
                }
            }
        }
        .navigationTitle("tags")
        .toolbar { BarButton(symbol: "folder.badge.plus", label: "Add tag group") { addingGroup = true } }
        .sheet(item: $editingTag) { t in TagEditor(tag: t, groupId: t.groupId).presentationDetents([.medium, .large]) }
        .sheet(item: $addingTagTo) { g in TagEditor(tag: nil, groupId: g.id).presentationDetents([.medium, .large]) }
        .sheet(item: $editingGroup) { g in GroupEditor(kind: .tags, tagGroup: g, nextOrder: groups.count) }
        .sheet(isPresented: $addingGroup) { GroupEditor(kind: .tags, nextOrder: groups.count) }
    }

    private func row(_ t: Tag) -> some View {
        let pinned = active.contains(t.id)
        return HStack {
            Button { editingTag = t } label: {
                HStack(spacing: 2) {
                    Text("#").foregroundStyle(Theme.textTertiary)
                    Text(t.name).foregroundStyle(Theme.textPrimary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
                .accessibilityElement(children: .combine)
            }
            .buttonStyle(.plain)
            Button {
                Haptics.select()
                ActiveTags.toggle(t.id)
                active = ActiveTags.ids
            } label: {
                Image(systemName: pinned ? "pin.fill" : "pin")
                    .foregroundStyle(pinned ? Theme.accent : Theme.textTertiary)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 44, height: 32)
                    .contentShape(Rectangle().inset(by: -6))
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(pinned ? "Unpin #\(t.name)" : "Pin #\(t.name)")
        }
        .swipeActions {
            Button("Archive") {
                t.archivedAt = .now
                if ActiveTags.isActive(t.id) { ActiveTags.toggle(t.id); active = ActiveTags.ids }
                try? context.save()
            }
            .tint(Theme.Swipe.remove)
        }
    }
}

struct TagEditor: View {
    let tag: Tag?
    @State var groupId: UUID?
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \TagGroup.sortOrder) private var groups: [TagGroup]
    @Query private var tags: [Tag]
    @State private var name = ""

    private var clean: String {
        name.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "#"))
    }

    private var duplicate: Bool {
        tags.contains { $0.id != tag?.id && $0.archivedAt == nil && $0.name.caseInsensitiveCompare(clean) == .orderedSame }
    }

    var body: some View {
        SheetPage(title: tag == nil ? "New tag" : "Edit tag", action: "Save", enabled: !clean.isEmpty && !duplicate,
                  problem: duplicate ? "A tag with this name already exists." : nil, perform: save) {
            SheetForm {
                FieldBox(prompt: "Goa2025", text: $name, symbol: "number", startsFocused: tag == nil)
                    .autocorrectionDisabled()
                    .bareRow(bottom: 6)
                PickRow(title: "Group", options: groups.filter { $0.archivedAt == nil }.map { Optional($0.id) }, selection: $groupId,
                        symbol: { id in groups.first { $0.id == id }?.symbol }) { id in groups.first { $0.id == id }?.name ?? "None" }
                if let tag {
                    Button("Archive tag") {
                        tag.archivedAt = .now
                        if ActiveTags.isActive(tag.id) { ActiveTags.toggle(tag.id) }
                        try? context.save()
                        dismiss()
                    }
                    .foregroundStyle(Theme.danger)
                }
            }
        }
        .onAppear { name = tag?.name ?? "" }
    }

    private func save() {
        let t = tag ?? Tag(name: clean, groupId: groupId)
        if tag == nil { context.insert(t) }
        t.name = clean
        t.groupId = groupId
        try? context.save()
        Haptics.success()
        dismiss()
    }
}

// MARK: - Shared group editor

/// Creates or edits a people group or a tag group.
struct GroupEditor: View {
    enum Kind { case people, tags }

    let kind: Kind
    var peopleGroup: PeopleGroup? = nil
    var tagGroup: TagGroup? = nil
    let nextOrder: Int

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var symbol = "folder.fill"
    @State private var paysBack = true
    @State private var isCompany = false

    private var isNew: Bool { peopleGroup == nil && tagGroup == nil }

    private var symbols: [String] {
        kind == .people
            ? ["person.2.fill", "briefcase.fill", "house.fill", "building.2.fill", "graduationcap.fill", "figure.run",
               "heart.fill", "star.fill", "bed.double.fill", "gamecontroller.fill", "stethoscope", "folder.fill"]
            : ["airplane", "party.popper.fill", "folder.fill", "gift.fill", "heart.fill", "house.fill",
               "car.fill", "graduationcap.fill", "briefcase.fill", "sparkles", "calendar", "star.fill"]
    }

    var body: some View {
        SheetPage(title: isNew ? "New group" : "Edit group", action: "Save",
                  enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty, perform: save) {
            SheetForm {
                FieldBox(prompt: kind == .people ? "Group name, e.g. Roommates" : "Group name, e.g. Weddings", text: $name)
                    .bareRow()
                Section(caps: "Icon") {
                    IconGrid(symbols: symbols, selection: $symbol).bareRow(bottom: 4)
                }
                if kind == .people {
                    Section {
                        Toggle("They usually pay me back", isOn: $paysBack)
                        Toggle("These are companies", isOn: $isCompany)
                    } footer: {
                        Footnote(paysBack ? "Paying for someone here counts as money to get back, and shows in Dues."
                                          : "Paying for someone here counts as a treat: spent on others, not your spending.")
                    }
                }
                if !isNew {
                    Button("Archive group") {
                        peopleGroup?.archivedAt = .now
                        tagGroup?.archivedAt = .now
                        try? context.save()
                        dismiss()
                    }
                    .foregroundStyle(Theme.danger)
                }
            }
        }
        .onAppear {
            if let g = peopleGroup {
                name = g.name; symbol = g.symbol; paysBack = g.paysBackByDefault; isCompany = g.isCompany
            } else if let g = tagGroup {
                name = g.name; symbol = g.symbol
            } else {
                symbol = symbols[0]
            }
        }
    }

    private func save() {
        let clean = name.trimmingCharacters(in: .whitespaces)
        switch kind {
        case .people:
            let g = peopleGroup ?? PeopleGroup(name: clean, symbol: symbol, paysBackByDefault: paysBack, sortOrder: nextOrder)
            if peopleGroup == nil { context.insert(g) }
            g.name = clean; g.symbol = symbol; g.paysBackByDefault = paysBack; g.isCompany = isCompany
        case .tags:
            let g = tagGroup ?? TagGroup(name: clean, symbol: symbol, sortOrder: nextOrder)
            if tagGroup == nil { context.insert(g) }
            g.name = clean; g.symbol = symbol
        }
        try? context.save()
        Haptics.success()
        dismiss()
    }
}
