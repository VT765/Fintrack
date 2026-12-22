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
    /// The group the small + was tapped in, while its name alert is open.
    @State private var addingTo: TagGroup?
    @State private var showAddTag = false
    @State private var draftName = ""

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
        SheetPage(title: "Tags", action: "Done", perform: { dismiss() }) {
            VStack(spacing: 0) {
                FieldBox(prompt: "Find or create a tag", text: $search, symbol: "magnifyingglass")
                    .submitLabel(.done)
                    .onSubmit { if canCreate { create() } }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 4)
                // Same layout as History → Filters: each group is a heading with its
                // tags as wrapping chips, so many tags fit on one screen.
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        if canCreate { createRow }

                        if !selectedTags.isEmpty {
                            group("Selected", symbol: "checkmark") { ForEach(selectedTags) { chip($0) } }
                        }

                        ForEach(liveGroups) { g in
                            let list = liveTags.filter { $0.groupId == g.id }
                            if !list.isEmpty || search.isEmpty {
                                group(g.name, symbol: g.symbol) {
                                    ForEach(list) { chip($0) }
                                    addChip(g)
                                }
                            }
                        }

                        let loose = liveTags.filter { t in !liveGroups.contains { $0.id == t.groupId } }
                        if !loose.isEmpty {
                            group("Other", symbol: "number") { ForEach(loose) { chip($0) } }
                        }

                        if !search.isEmpty, liveTags.isEmpty, !canCreate {
                            Text("No match").font(.subheadline).foregroundStyle(Theme.textSecondary)
                        }

                        Text("Tap a tag to add it, or + to make a new one. Hold a tag to pin it: a pinned tag shows a pin and is added to every new entry until you unpin it — handy during a trip.")
                            .font(.footnote).foregroundStyle(Theme.textSecondary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 20)
                    .padding(.vertical, 16)
                    .animation(Theme.Motion.snappy, value: canCreate)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        } extra: {
            if !selected.isEmpty {
                Button { Haptics.select(); withAnimation(Theme.Motion.snappy) { selected = [] } } label: {
                    Text("Clear").caps(.caption, weight: .bold).foregroundStyle(Theme.accent)
                        .frame(minHeight: 44).padding(.horizontal, 8).contentShape(Rectangle())
                }
                .buttonStyle(PressableStyle())
            }
        }
        .alert("New tag in \(addingTo?.name ?? "")", isPresented: $showAddTag) {
            TextField("Name, e.g. Goa", text: $draftName)
                .textInputAutocapitalization(.words)
            Button("Cancel", role: .cancel) { draftName = "" }
            Button("Add") { addTag() }
        } message: {
            Text("It's added to this entry too.")
        }
        .onAppear { newGroupId = newGroupId ?? liveGroups.first?.id }
    }

    private var selectedTags: [Tag] {
        selected.compactMap { id in tags.first { $0.id == id && $0.archivedAt == nil } }
    }

    private var createRow: some View {
        HStack(spacing: 10) {
            Button(action: create) {
                HStack(spacing: 8) {
                    Image(systemName: "plus").font(.subheadline.weight(.bold))
                    Text("Create #\(newName)").font(.subheadline.weight(.bold)).lineLimit(1)
                }
                .padding(.horizontal, 14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 43)
            }
            .buttonStyle(BlockStyle())
            Menu {
                ForEach(liveGroups) { g in
                    Button { newGroupId = g.id } label: { Label(g.name, systemImage: g.id == newGroupId ? "checkmark" : g.symbol) }
                }
            } label: {
                HStack(spacing: 6) {
                    Text("in \(liveGroups.first { $0.id == newGroupId }?.name ?? "Group")").font(.subheadline.weight(.semibold)).lineLimit(1)
                    Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.semibold)).foregroundStyle(Theme.textTertiary)
                }
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 12)
                .frame(height: 46)
                .overlay(Rectangle().strokeBorder(Theme.outline))
                .contentShape(Rectangle())
            }
        }
        .transition(.opacity)
    }

    private func group<C: View>(_ title: String, symbol: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: symbol).font(.caption.weight(.medium)).foregroundStyle(Theme.textSecondary)
                SectionHeader(title: title)
            }
            FlowLayout(spacing: 9) { content() }
        }
    }

    /// A tag chip: tap to add or remove it, hold to pin or unpin it.
    private func chip(_ t: Tag) -> some View {
        let on = selected.contains(t.id)
        let pinned = active.contains(t.id)
        return Chip(title: "#\(t.name)", symbol: pinned ? "pin.fill" : nil, selected: on) {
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

    /// The small + at the end of a group's tags.
    private func addChip(_ g: TagGroup) -> some View {
        Button {
            Haptics.select()
            draftName = ""
            addingTo = g
            showAddTag = true
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 36, height: 36)
                .overlay(Rectangle().strokeBorder(Theme.textTertiary, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
                .contentShape(Rectangle().inset(by: -4))
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("New tag in \(g.name)")
    }

    /// Creates the tag typed in the + alert (or picks it if it already
    /// exists) and adds it to the entry.
    private func addTag() {
        let name = draftName.trimmingCharacters(in: .whitespaces).trimmingCharacters(in: CharacterSet(charactersIn: "#"))
        draftName = ""
        guard !name.isEmpty, let g = addingTo else { return }
        if let existing = tags.first(where: { $0.archivedAt == nil && $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            if !selected.contains(existing.id) { selected.append(existing.id) }
            Haptics.select()
            return
        }
        let t = Tag(name: name, groupId: g.id)
        context.insert(t)
        try? context.save()
        Haptics.success()
        withAnimation(Theme.Motion.snappy) { selected.append(t.id) }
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
