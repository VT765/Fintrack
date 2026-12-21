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
            // Same layout as History → Filters: each group is a heading with its
            // tags as wrapping chips, so many tags fit on one screen.
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if canCreate { createRow }

                    if !selectedTags.isEmpty {
                        group("Selected", symbol: "checkmark.circle") { ForEach(selectedTags) { chip($0) } }
                    }

                    ForEach(liveGroups) { g in
                        let list = liveTags.filter { $0.groupId == g.id }
                        if !list.isEmpty || search.isEmpty {
                            group(g.name, symbol: g.symbol) {
                                if list.isEmpty {
                                    Text("No tags yet. Type a name above to add one.")
                                        .font(.subheadline).foregroundStyle(Theme.textTertiary)
                                }
                                ForEach(list) { chip($0) }
                            }
                        }
                    }

                    let loose = liveTags.filter { t in !liveGroups.contains { $0.id == t.groupId } }
                    if !loose.isEmpty {
                        group("Other", symbol: "number") { ForEach(loose) { chip($0) } }
                    }

                    if !search.isEmpty, liveTags.isEmpty, !canCreate {
                        Text("No match").font(.subheadline).foregroundStyle(Theme.textTertiary)
                    }

                    Text("Tap a tag to add it. Hold a tag to pin it: a pinned tag shows a pin and is added to every new entry until you unpin it — handy during a trip.")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
                .padding(20)
            }
            .scrollDismissesKeyboard(.interactively)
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

    private var selectedTags: [Tag] {
        selected.compactMap { id in tags.first { $0.id == id && $0.archivedAt == nil } }
    }

    private var createRow: some View {
        HStack {
            Button(action: create) {
                Label("Create #\(newName)", systemImage: "plus.circle.fill")
                    .font(.body.weight(.semibold))
                    .foregroundStyle(Theme.textPrimary)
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
        .padding(14)
        .background(Theme.elevated, in: RoundedRectangle(cornerRadius: Theme.Radius.small, style: .continuous))
    }

    private func group<C: View>(_ title: String, symbol: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.caption.weight(.bold)).foregroundStyle(Theme.textSecondary)
                SectionHeader(title: title)
            }
            FlowLayout(spacing: 8) { content() }
        }
    }

    /// A tag chip: tap to add or remove it, hold to pin or unpin it.
    private func chip(_ t: Tag) -> some View {
        let on = selected.contains(t.id)
        let pinned = active.contains(t.id)
        return PillChip(title: "#\(t.name)", symbol: pinned ? "pin.fill" : nil, selected: on) {
            withAnimation(Theme.Motion.snappy) {
                if on { selected.removeAll { $0 == t.id } } else { selected.append(t.id) }
            }
        }
        .contextMenu {
            Button { togglePin(t) } label: {
                Label(pinned ? "Unpin" : "Pin to every new entry", systemImage: pinned ? "pin.slash" : "pin")
            }
        }
        .accessibilityLabel(pinned ? "#\(t.name), pinned" : "#\(t.name)")
        .accessibilityAddTraits(on ? .isSelected : [])
        .accessibilityAction(named: pinned ? "Unpin" : "Pin") { togglePin(t) }
    }

    private func togglePin(_ t: Tag) {
        Haptics.select()
        let wasPinned = active.contains(t.id)
        ActiveTags.toggle(t.id)
        active = ActiveTags.ids
        if !wasPinned, !selected.contains(t.id) { selected.append(t.id) }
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
