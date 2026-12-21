import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsScreen: View {
    @AppStorage("privacyMode") private var privacy = false
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toasts

    @State private var exportURL: URL?
    @State private var importing = false
    @State private var pendingRestore: Backup.File?
    @State private var restoreError: String?

    var body: some View {
        List {
            Section("Data") {
                NavigationLink { AccountsSettings() } label: { Label("Accounts", systemImage: "creditcard") }
                NavigationLink { CategoriesSettings() } label: { Label("Categories", systemImage: "square.grid.2x2") }
                NavigationLink { PeopleSettings() } label: { Label("People & groups", systemImage: "person.2") }
                NavigationLink { TagsSettings() } label: { Label("Tags", systemImage: "number") }
                NavigationLink { ImportScreen() } label: { Label("Import spreadsheet", systemImage: "tablecells") }
            }
            Section("Quick entry") {
                NavigationLink { ShortcutsSettings() } label: { Label("Siri & Back Tap", systemImage: "hand.tap") }
                NavigationLink { BankSettings() } label: { Label("Bank SMS & email", systemImage: "bell.badge") }
            }
            Section {
                Toggle(isOn: $privacy.animation()) { Label("Privacy mode", systemImage: "eye.slash") }
            } footer: {
                Text("Masks every amount as ₹••• until you turn it off.")
            }
            Section {
                Button { export() } label: { Label("Export backup", systemImage: "square.and.arrow.up") }
                Button { importing = true } label: { Label("Restore from backup", systemImage: "arrow.clockwise.icloud") }
            } header: {
                Text("Backup")
            } footer: {
                Text("A single JSON file (fintrack-backup-v2.json) with every account, category, person, group, tag and entry. Save it to Files or iCloud Drive. Older v1 backups still restore.")
            }
            Section {
                HStack(spacing: 14) {
                    LogoTile(size: 52)
                    VStack(alignment: .leading, spacing: 2) {
                        Wordmark(size: 15)
                        Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0") · Offline · No ads")
                            .scaledFont(12).foregroundStyle(Theme.textSecondary)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Settings")
        .sheet(item: $exportURL) { url in
            ShareSheet(items: [url])
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            do {
                let url = try result.get()
                let ok = url.startAccessingSecurityScopedResource()
                defer { if ok { url.stopAccessingSecurityScopedResource() } }
                pendingRestore = try Backup.decode(Data(contentsOf: url))
            } catch {
                restoreError = "That file isn't a Fintrack backup."
            }
        }
        .alert("Restore this backup?", isPresented: Binding(get: { pendingRestore != nil }, set: { if !$0 { pendingRestore = nil } }),
               presenting: pendingRestore) { file in
            Button("Replace my data", role: .destructive) { restore(file) }
            Button("Cancel", role: .cancel) {}
        } message: { file in
            Text(Backup.summary(file) + "\n\nA safety copy of your current data is saved first.")
        }
        .alert("Can't restore", isPresented: Binding(get: { restoreError != nil }, set: { if !$0 { restoreError = nil } })) {
            Button("OK") {}
        } message: { Text(restoreError ?? "") }
    }

    private func export() {
        do {
            exportURL = try Backup.writeTemp(Backup.make(context))
        } catch {
            toasts.show("Export failed", symbol: "exclamationmark.triangle.fill")
        }
    }

    private func restore(_ file: Backup.File) {
        do {
            _ = try Backup.writeSafetyCopy(Backup.make(context))
            try Backup.replace(context, with: file)
            Haptics.success()
            toasts.show("Backup restored")
        } catch {
            restoreError = "Restore failed: \(error.localizedDescription)"
        }
    }
}

extension URL: @retroactive Identifiable { public var id: String { absoluteString } }

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }
    func updateUIViewController(_ vc: UIActivityViewController, context: Context) {}
}

// MARK: - Accounts

struct AccountsSettings: View {
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @State private var editing: Account?
    @State private var adding = false

    var body: some View {
        List {
            Section("Active") {
                ForEach(accounts.filter { $0.archivedAt == nil }) { a in
                    Button { editing = a } label: { row(a) }
                }
            }
            let archived = accounts.filter { $0.archivedAt != nil }
            if !archived.isEmpty {
                Section("Archived") {
                    ForEach(archived) { a in Button { editing = a } label: { row(a) }.opacity(0.6) }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Accounts")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { adding = true } label: { Image(systemName: "plus") }.accessibilityLabel("Add account")
            }
        }
        .sheet(item: $editing) { a in AccountEditor(account: a, nextOrder: accounts.count).presentationBackground(Theme.surface) }
        .sheet(isPresented: $adding) { AccountEditor(account: nil, nextOrder: accounts.count).presentationBackground(Theme.surface) }
    }

    private func row(_ a: Account) -> some View {
        HStack {
            Label(a.name, systemImage: a.kind.symbol).foregroundStyle(Theme.textPrimary)
            Spacer()
            Text("Opening \(Money.format(a.openingBalance))").scaledFont(12).foregroundStyle(Theme.textSecondary)
        }
    }
}

struct AccountEditor: View {
    let account: Account?
    let nextOrder: Int
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var name = ""
    @State private var kind: AccountKind = .bank
    @State private var bank = "HDFC"
    @State private var opening = ""

    var body: some View {
        NavigationStack {
            Form {
                Picker("Type", selection: $kind) {
                    ForEach(AccountKind.pickable, id: \.self) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .listRowBackground(Color.clear)
                if kind == .bank {
                    Picker("Bank", selection: $bank) {
                        ForEach(Seed.banks, id: \.self) { Text($0).tag($0) }
                        Text("Other").tag("Other")
                    }
                    .onChange(of: bank) { _, b in if name.isEmpty || Seed.banks.contains(where: { "\($0) Bank" == name }) { name = b == "Other" ? "" : "\(b) Bank" } }
                }
                TextField("Account name", text: $name)
                HStack {
                    Text("Opening balance")
                    Spacer()
                    TextField("0", text: $opening).keyboardType(.numbersAndPunctuation).multilineTextAlignment(.trailing)
                }
                if let account {
                    Button(account.archivedAt == nil ? "Archive account" : "Unarchive account", role: account.archivedAt == nil ? .destructive : nil) {
                        account.archivedAt = account.archivedAt == nil ? .now : nil
                        try? context.save()
                        dismiss()
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(account == nil ? "New account" : "Edit account")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).fontWeight(.bold).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
        .onAppear {
            if let a = account {
                name = a.name; kind = a.kind; bank = a.bankCode ?? "Other"
                opening = a.openingBalance == 0 ? "" : signedExpression(a.openingBalance)
            }
        }
    }

    private func signedExpression(_ p: Paise) -> String {
        (p < 0 ? "-" : "") + Calculator(paise: abs(p)).expression
    }

    private func parsedOpening() -> Paise {
        let t = opening.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: ",", with: "")
        let negative = t.hasPrefix("-") || t.hasPrefix("−")
        let body = negative ? String(t.dropFirst()) : t
        let p = Calculator(expression: body).paise ?? 0
        return negative ? -p : p
    }

    private func save() {
        let a = account ?? Account(name: name, kind: kind, sortOrder: nextOrder)
        if account == nil { context.insert(a) }
        a.name = name.trimmingCharacters(in: .whitespaces)
        a.kind = kind
        a.bankCode = kind == .bank && bank != "Other" ? bank : nil
        a.openingBalance = parsedOpening()
        try? context.save()
        Haptics.success()
        dismiss()
    }
}

// MARK: - Categories

struct CategoriesSettings: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @State private var side: CategorySide = .debit
    @State private var adding = false
    @State private var addingSubTo: Category?
    @State private var editingCategory: Category?

    var body: some View {
        let roots = categories.filter { $0.side == side && $0.parentId == nil }
        List {
            Picker("Side", selection: $side) {
                Text("Debit").tag(CategorySide.debit)
                Text("Credit").tag(CategorySide.credit)
            }
            .pickerStyle(.segmented)
            .listRowBackground(Color.clear)

            Section {
                ForEach(roots.filter { $0.archivedAt == nil }) { c in
                    DisclosureGroup {
                        ForEach(categories.filter { $0.parentId == c.id && $0.archivedAt == nil }) { s in
                            Text(s.name).swipeActions { Button("Archive") { archive(s) }.tint(Theme.orange) }
                        }
                        if side == .debit {
                            Button { addingSubTo = c } label: { Label("Add sub-category", systemImage: "plus") }
                        }
                    } label: {
                        HStack(spacing: 12) {
                            CategoryBadge(icon: c.icon, color: c.colorHex, size: 34)
                            Text(c.name)
                            Spacer()
                            if c.pinned { Image(systemName: "pin.fill").scaledFont(12).foregroundStyle(Theme.accent) }
                        }
                    }
                    .swipeActions(edge: .leading) {
                        Button(c.pinned ? "Unpin" : "Pin") { c.pinned.toggle(); try? context.save() }.tint(Theme.accent)
                        Button("Edit") { editingCategory = c }.tint(Theme.textTertiary)
                    }
                    .contextMenu {
                        Button { editingCategory = c } label: { Label("Edit icon and colour", systemImage: "paintbrush") }
                    }
                    .swipeActions(edge: .trailing) {
                        Button("Archive") { archive(c) }.tint(Theme.orange)
                    }
                }
                .onMove { from, to in move(roots.filter { $0.archivedAt == nil }, from: from, to: to) }
            } footer: {
                Text("Quick Add sorts by how often you use each category. Swipe right to pin one to the front; drag to reorder.")
            }

            let archived = roots.filter { $0.archivedAt != nil }
            if !archived.isEmpty {
                Section("Archived") {
                    ForEach(archived) { c in
                        HStack(spacing: 12) { CategoryBadge(icon: c.icon, color: c.colorHex, size: 30); Text(c.name); Spacer() }
                            .opacity(0.6)
                            .swipeActions { Button("Restore") { c.archivedAt = nil; try? context.save() }.tint(Theme.green) }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Categories")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { EditButton() }
            ToolbarItem(placement: .topBarTrailing) {
                Button { adding = true } label: { Image(systemName: "plus") }.accessibilityLabel("Add category")
            }
        }
        .sheet(isPresented: $adding) {
            CategoryEditor(side: side, parent: nil, nextOrder: roots.count).presentationBackground(Theme.surface)
        }
        .sheet(item: $editingCategory) { c in
            CategoryEditor(side: side, parent: nil, nextOrder: 0, editing: c).presentationBackground(Theme.surface)
        }
        .sheet(item: $addingSubTo) { p in
            CategoryEditor(side: side, parent: p, nextOrder: 99).presentationBackground(Theme.surface)
        }
    }

    private func archive(_ c: Category) {
        Haptics.warning()
        c.archivedAt = .now
        try? context.save()
    }

    private func move(_ list: [Category], from: IndexSet, to: Int) {
        var items = list
        items.move(fromOffsets: from, toOffset: to)
        for (i, c) in items.enumerated() { c.sortOrder = i }
        try? context.save()
    }
}

struct CategoryEditor: View {
    let side: CategorySide
    let parent: Category?
    let nextOrder: Int
    /// An existing top-level category to edit (name, icon, colour); nil makes a new one.
    var editing: Category? = nil
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var allCategories: [Category]
    @State private var name = ""
    @State private var icon = "tag"
    @State private var color = 0xCFBA94

    private let icons = CategoryIcon.choices
    private let colors = [0xCFBA94, 0x6DB892, 0x0A84FF, 0x5E5CE6, 0xBF5AF2, 0xFF375F, 0xFF453A, 0xFF9F0A, 0xFFD60A, 0x64D2FF, 0xAC8E68, 0xF2E8D5]

    var body: some View {
        NavigationStack {
            Form {
                TextField(parent == nil ? "Category name" : "Sub-category of \(parent!.name)", text: $name)
                if parent == nil {
                    Section("Icon") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 10) {
                            ForEach(icons, id: \.self) { i in
                                CategoryGlyph(icon: i, tint: icon == i ? Theme.categoryIcon(color) : Theme.textSecondary, size: 20)
                                    .frame(width: 44, height: 44)
                                    .background(icon == i ? Theme.categoryIcon(color, opacity: 0.18) : .clear, in: RoundedRectangle(cornerRadius: 12))
                                    .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(icon == i ? Theme.categoryIcon(color) : .clear, lineWidth: 1.5))
                                    .contentShape(Rectangle())
                                    .onTapGesture { icon = i; Haptics.select() }
                                    .accessibilityLabel(i.replacingOccurrences(of: ".", with: " "))
                                    .accessibilityAddTraits(icon == i ? [.isButton, .isSelected] : .isButton)
                            }
                        }
                    }
                    Section("Colour") {
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 10) {
                            ForEach(colors, id: \.self) { c in
                                Circle().fill(Theme.category(c)).frame(width: 32, height: 32)
                                    .overlay(Circle().strokeBorder(.white, lineWidth: color == c ? 3 : 0))
                                    .onTapGesture { color = c; Haptics.select() }
                            }
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .navigationTitle(editing != nil ? "Edit category" : parent == nil ? "New category" : "New sub-category")
            .onAppear {
                guard let editing else { return }
                name = editing.name; color = editing.colorHex
                icon = CategoryIcon.isSymbol(editing.icon) ? editing.icon : (CategoryIcon.symbol(forEmoji: editing.icon) ?? "tag")
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(editing == nil ? "Add" : "Save") {
                        if let editing {
                            // Sub-categories share their parent's icon and colour.
                            editing.name = name.trimmingCharacters(in: .whitespaces)
                            for c in allCategories where c.id == editing.id || c.parentId == editing.id {
                                c.icon = icon; c.colorHex = color
                            }
                            try? context.save()
                            Haptics.success()
                            dismiss()
                            return
                        }
                        let c = Category(name: name.trimmingCharacters(in: .whitespaces), side: side,
                                         icon: parent?.icon ?? icon, colorHex: parent?.colorHex ?? color,
                                         parentId: parent?.id, sortOrder: nextOrder)
                        context.insert(c)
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
