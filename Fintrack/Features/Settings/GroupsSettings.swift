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
        List {
            Section {
                NavigationLink { PeopleGroupsSettings() } label: {
                    Label("Edit groups", systemImage: "folder.badge.gearshape")
                }
            } footer: {
                Text("A group's default decides how paying for its people counts. Tap a person to change just them.")
            }
            ForEach(liveGroups) { g in
                let list = people.filter { $0.groupId == g.id && $0.archivedAt == nil }
                Section {
                    if list.isEmpty { Text("No one yet").foregroundStyle(Theme.textTertiary) }
                    ForEach(list) { p in row(p) }
                } header: {
                    HStack {
                        Label(g.name, systemImage: g.symbol)
                        Spacer()
                        Text(g.paysBackByDefault ? "Pays back" : "My treat").textCase(nil)
                    }
                }
            }
            let loose = people.filter { p in p.archivedAt == nil && !liveGroups.contains { $0.id == p.groupId } }
            if !loose.isEmpty {
                Section("No group") { ForEach(loose) { p in row(p) } }
            }
            let archived = people.filter { $0.archivedAt != nil }
            if !archived.isEmpty {
                Section("Archived") {
                    ForEach(archived) { p in
                        Text(p.name).opacity(0.6)
                            .swipeActions { Button("Restore") { p.archivedAt = nil; try? context.save() }.tint(Theme.green) }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("People & groups")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { adding = true } label: { Image(systemName: "plus") }.accessibilityLabel("Add person")
            }
        }
        .sheet(isPresented: $adding) {
            AddPersonSheet().presentationDetents([.height(300)]).presentationBackground(Theme.surface)
        }
        .sheet(item: $editing) { p in
            PersonEditor(person: p).presentationDetents([.medium, .large]).presentationBackground(Theme.surface)
        }
    }

    private func row(_ p: Person) -> some View {
        Button { editing = p } label: {
            HStack(spacing: 12) {
                Avatar(name: p.name, kind: p.kind, size: 34)
                Text(p.name).foregroundStyle(Theme.textPrimary)
                Spacer()
                if let o = p.paysBackOverride {
                    Text(o ? "Pays back" : "My treat").font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .swipeActions {
            Button("Archive") { p.archivedAt = .now; try? context.save() }.tint(Theme.orange)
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

    var body: some View {
        NavigationStack {
            Form {
                TextField("Name", text: $name)
                Picker("Group", selection: $groupId) {
                    ForEach(groups.filter { $0.archivedAt == nil }) { g in
                        Label(g.name, systemImage: g.symbol).tag(Optional(g.id))
                    }
                }
                Section {
                    Picker("When I pay for them", selection: $mode) {
                        Text("Group default").tag(0)
                        Text("Pays me back").tag(1)
                        Text("My treat").tag(2)
                    }
                    .pickerStyle(.inline)
                    .labelsHidden()
                } header: {
                    Text("When I pay for them")
                } footer: {
                    Text("You can still switch it on any single entry.")
                }
                Button(person.archivedAt == nil ? "Archive" : "Restore", role: person.archivedAt == nil ? .destructive : nil) {
                    person.archivedAt = person.archivedAt == nil ? .now : nil
                    try? context.save()
                    dismiss()
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle("Edit person")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).fontWeight(.bold)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .onAppear {
            name = person.name
            groupId = person.groupId
            mode = person.paysBackOverride.map { $0 ? 1 : 2 } ?? 0
        }
    }

    private func save() {
        person.name = name.trimmingCharacters(in: .whitespaces)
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

    var body: some View {
        List {
            Section {
                ForEach(groups.filter { $0.archivedAt == nil }) { g in
                    Button { editing = g } label: {
                        HStack {
                            Label(g.name, systemImage: g.symbol).foregroundStyle(Theme.textPrimary)
                            Spacer()
                            Text(g.paysBackByDefault ? "Pays back" : "My treat").font(.caption).foregroundStyle(Theme.textSecondary)
                        }
                    }
                }
                .onMove(perform: move)
            } footer: {
                Text("Make groups like Office, Roommates or Cousins. Drag to reorder.")
            }
            let archived = groups.filter { $0.archivedAt != nil }
            if !archived.isEmpty {
                Section("Archived") {
                    ForEach(archived) { g in
                        Label(g.name, systemImage: g.symbol).opacity(0.6)
                            .swipeActions { Button("Restore") { g.archivedAt = nil; try? context.save() }.tint(Theme.green) }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("People groups")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
            ToolbarItem(placement: .topBarTrailing) {
                Button { adding = true } label: { Image(systemName: "plus") }.accessibilityLabel("Add group")
            }
        }
        .sheet(item: $editing) { g in
            GroupEditor(kind: .people, peopleGroup: g, nextOrder: groups.count).presentationBackground(Theme.surface)
        }
        .sheet(isPresented: $adding) {
            GroupEditor(kind: .people, nextOrder: groups.count).presentationBackground(Theme.surface)
        }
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
        List {
            Section {
            } footer: {
                Text("Tags label what an entry was about — a trip, an event, a project. They never change your spending numbers. Pin a tag to add it to every new entry (great during a trip).")
            }
            ForEach(liveGroups) { g in
                Section {
                    ForEach(tags.filter { $0.groupId == g.id && $0.archivedAt == nil }) { t in row(t) }
                    Button { addingTagTo = g } label: { Label("Add tag", systemImage: "plus") }
                } header: {
                    HStack {
                        Label(g.name, systemImage: g.symbol)
                        Spacer()
                        Button("Edit") { editingGroup = g }.font(.caption.weight(.semibold)).textCase(nil)
                    }
                }
            }
            let loose = tags.filter { t in t.archivedAt == nil && !liveGroups.contains { $0.id == t.groupId } }
            if !loose.isEmpty {
                Section("No group") { ForEach(loose) { t in row(t) } }
            }
            let archived = tags.filter { $0.archivedAt != nil }
            if !archived.isEmpty {
                Section("Archived") {
                    ForEach(archived) { t in
                        Text("#\(t.name)").opacity(0.6)
                            .swipeActions { Button("Restore") { t.archivedAt = nil; try? context.save() }.tint(Theme.green) }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Tags")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { addingGroup = true } label: { Image(systemName: "folder.badge.plus") }
                    .accessibilityLabel("Add tag group")
            }
        }
        .sheet(item: $editingTag) { t in TagEditor(tag: t, groupId: t.groupId).presentationBackground(Theme.surface) }
        .sheet(item: $addingTagTo) { g in TagEditor(tag: nil, groupId: g.id).presentationBackground(Theme.surface) }
        .sheet(item: $editingGroup) { g in
            GroupEditor(kind: .tags, tagGroup: g, nextOrder: groups.count).presentationBackground(Theme.surface)
        }
        .sheet(isPresented: $addingGroup) {
            GroupEditor(kind: .tags, nextOrder: groups.count).presentationBackground(Theme.surface)
        }
    }

    private func row(_ t: Tag) -> some View {
        let pinned = active.contains(t.id)
        return HStack {
            Button { editingTag = t } label: {
                Text("#\(t.name)").foregroundStyle(Theme.textPrimary).frame(maxWidth: .infinity, alignment: .leading)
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
            .tint(Theme.orange)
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
        NavigationStack {
            Form {
                HStack(spacing: 2) {
                    Text("#").foregroundStyle(Theme.textSecondary)
                    TextField("Goa2025", text: $name).autocorrectionDisabled()
                }
                if duplicate { Text("A tag with this name already exists.").font(.footnote).foregroundStyle(Theme.red) }
                Picker("Group", selection: $groupId) {
                    ForEach(groups.filter { $0.archivedAt == nil }) { g in
                        Label(g.name, systemImage: g.symbol).tag(Optional(g.id))
                    }
                }
                if let tag {
                    Button("Archive tag", role: .destructive) {
                        tag.archivedAt = .now
                        if ActiveTags.isActive(tag.id) { ActiveTags.toggle(tag.id) }
                        try? context.save()
                        dismiss()
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(tag == nil ? "New tag" : "Edit tag")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let t = tag ?? Tag(name: clean, groupId: groupId)
                        if tag == nil { context.insert(t) }
                        t.name = clean
                        t.groupId = groupId
                        try? context.save()
                        Haptics.success()
                        dismiss()
                    }
                    .fontWeight(.bold)
                    .disabled(clean.isEmpty || duplicate)
                }
            }
        }
        .onAppear { name = tag?.name ?? "" }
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
        NavigationStack {
            Form {
                TextField(kind == .people ? "Group name, e.g. Roommates" : "Group name, e.g. Weddings", text: $name)
                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(symbols, id: \.self) { s in
                            Image(systemName: s)
                                .font(.system(size: 18, weight: .semibold))
                                .foregroundStyle(symbol == s ? Color.black : Theme.textPrimary)
                                .frame(width: 42, height: 42)
                                .background(symbol == s ? Color.white : Theme.elevated, in: Circle())
                                .onTapGesture { symbol = s; Haptics.select() }
                                .accessibilityLabel(s)
                                .accessibilityAddTraits(symbol == s ? .isSelected : [])
                        }
                    }
                }
                if kind == .people {
                    Section {
                        Toggle("They usually pay me back", isOn: $paysBack)
                        Toggle("These are companies", isOn: $isCompany)
                    } footer: {
                        Text(paysBack ? "Paying for someone here counts as money to get back, and shows in Dues."
                                      : "Paying for someone here counts as a treat: spent on others, not your spending.")
                    }
                }
                if !isNew {
                    Button("Archive group", role: .destructive) {
                        peopleGroup?.archivedAt = .now
                        tagGroup?.archivedAt = .now
                        try? context.save()
                        dismiss()
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(isNew ? "New group" : "Edit group")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).fontWeight(.bold)
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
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
