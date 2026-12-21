import SwiftUI
import SwiftData

/// Pick any number of #tags for an entry, grouped by tag group. Tags only label
/// an entry (a trip, an event, a project): they never change any money number.
struct TagPickerSheet: View {
    @Binding var selected: [UUID]

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \TagGroup.sortOrder) private var groups: [TagGroup]
    @Query(sort: \Tag.name) private var tags: [Tag]

    @State private var search = ""
    @State private var newGroupId: UUID?
    @State private var active = ActiveTags.ids

    private var liveGroups: [TagGroup] { groups.filter { $0.archivedAt == nil } }

    private var liveTags: [Tag] {
        let q = search.trimmingCharacters(in: .whitespaces).lowercased()
        return tags.filter { $0.archivedAt == nil && (q.isEmpty || $0.name.lowercased().contains(q)) }
    }

    /// What the search box would create: the text without a leading #.
    private var newName: String {
        search.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "#"))
    }

    private var canCreate: Bool {
        !newName.isEmpty && !tags.contains { $0.archivedAt == nil && $0.name.caseInsensitiveCompare(newName) == .orderedSame }
    }

    var body: some View {
        NavigationStack {
            List {
                if canCreate {
                    Section {
                        HStack {
                            Button(action: create) {
                                Label("Create #\(newName)", systemImage: "plus.circle.fill")
                                    .font(.body.weight(.semibold))
                            }
                            Spacer()
                            Menu {
                                ForEach(liveGroups) { g in
                                    Button { newGroupId = g.id } label: { Label(g.name, systemImage: g.symbol) }
                                }
                            } label: {
                                Text("in \(liveGroups.first { $0.id == newGroupId }?.name ?? "Group")")
                                    .font(.subheadline.weight(.semibold))
                            }
                        }
                        .listRowBackground(Theme.elevated)
                    }
                }

                ForEach(liveGroups) { g in
                    let list = liveTags.filter { $0.groupId == g.id }
                    Section {
                        if list.isEmpty {
                            Text(search.isEmpty ? "No tags yet. Type a name above to add one." : "No match")
                                .font(.subheadline).foregroundStyle(Theme.textTertiary)
                                .listRowBackground(Theme.elevated)
                        }
                        ForEach(list) { t in row(t) }
                    } header: {
                        Label(g.name, systemImage: g.symbol)
                    }
                }

                let loose = liveTags.filter { t in !liveGroups.contains { $0.id == t.groupId } }
                if !loose.isEmpty {
                    Section("Other") { ForEach(loose) { t in row(t) } }
                }

                Section {
                } footer: {
                    Text("Tap the pin to keep a tag on: it is added to every new entry until you turn it off — handy during a trip.")
                }
            }
            .scrollContentBackground(.hidden)
            .searchable(text: $search, placement: .navigationBarDrawer(displayMode: .always), prompt: "Find or create a tag")
            .navigationTitle("Tags")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }.fontWeight(.bold)
                }
                if !selected.isEmpty {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("Clear") { withAnimation { selected = [] } }
                    }
                }
            }
            .onSubmit(of: .search) { if canCreate { create() } }
        }
        .onAppear { newGroupId = newGroupId ?? liveGroups.first?.id }
    }

    private func row(_ t: Tag) -> some View {
        let on = selected.contains(t.id)
        let pinned = active.contains(t.id)
        return HStack(spacing: 12) {
            Button {
                Haptics.select()
                withAnimation(Theme.Motion.snappy) {
                    if on { selected.removeAll { $0 == t.id } } else { selected.append(t.id) }
                }
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: on ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(on ? Theme.accent : Theme.textTertiary)
                        .contentTransition(.symbolEffect(.replace))
                    Text("#\(t.name)").foregroundStyle(Theme.textPrimary)
                    Spacer()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("#\(t.name)")
            .accessibilityAddTraits(on ? .isSelected : [])

            Button {
                Haptics.select()
                ActiveTags.toggle(t.id)
                active = ActiveTags.ids
                if !pinned, !on { selected.append(t.id) }
            } label: {
                Image(systemName: pinned ? "pin.fill" : "pin")
                    .foregroundStyle(pinned ? Theme.accent : Theme.textTertiary)
                    .frame(width: 32, height: 32)
                    .contentTransition(.symbolEffect(.replace))
            }
            .buttonStyle(.borderless)
            .accessibilityLabel(pinned ? "Unpin #\(t.name)" : "Pin #\(t.name)")
            .accessibilityHint("A pinned tag is added to every new entry")
        }
        .listRowBackground(Theme.elevated)
    }

    private func create() {
        guard canCreate else { return }
        let t = Tag(name: newName, groupId: newGroupId ?? liveGroups.first?.id)
        context.insert(t)
        try? context.save()
        Haptics.success()
        selected.append(t.id)
        search = ""
    }
}
