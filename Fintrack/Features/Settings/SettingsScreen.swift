import SwiftUI
import SwiftData
import UniformTypeIdentifiers

struct SettingsScreen: View {
    @AppStorage("privacyMode") private var privacy = false
    @AppStorage("exportDesign") private var exportDesign = true
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toasts

    @State private var exportURL: URL?
    @State private var importing = false
    @State private var pendingRestore: Backup.File?
    @State private var restoreError: String?

    var body: some View {
        PageList {
            Section(caps: "Data") {
                NavigationLink { AccountsSettings() } label: { Label("Accounts", symbol: "creditcard") }
                NavigationLink { CategoriesSettings() } label: { Label("Categories", symbol: "square.grid.2x2") }
                NavigationLink { PeopleSettings() } label: { Label("People & groups", symbol: "person.2") }
                NavigationLink { TagsSettings() } label: { Label("Tags", symbol: "number") }
                NavigationLink { ImportScreen() } label: { Label("Import spreadsheet", symbol: "tablecells") }
            }
            Section(caps: "Quick entry") {
                NavigationLink { ShortcutsSettings() } label: { Label("Siri & Back Tap", symbol: "hand.tap") }
                NavigationLink { BankSettings() } label: { Label("Bank SMS & email", symbol: "bell.badge") }
            }
            Section {
                Toggle(isOn: $privacy.animation()) { Label("Privacy mode", symbol: "eye.slash") }
            } header: {
                BoxHeading(title: "Privacy")
            } footer: {
                Footnote("Shows ₹••• in place of your account balances, total balance and income. What you spend and your dues stay visible. The eye on your balance in Profile does the same.")
            }
            Section {
                NavigationLink { ExportScreen() } label: { Label("Export entries", symbol: "arrow.up.doc") }
                Toggle(isOn: $exportDesign.animation()) { Label("Fintrack design", symbol: "seal") }
            } header: {
                BoxHeading(title: "Export", trailing: "Excel · PDF · CSV")
            } footer: {
                Footnote("Excel and PDF files carry the logo, the black header and the look of the app. Turn it off for plain files. CSV is plain text, so it never has a design.")
            }
            Section {
                Button { export() } label: { Label("Export backup", symbol: "square.and.arrow.up") }
                Button { importing = true } label: { Label("Restore from backup", symbol: "arrow.clockwise.icloud") }
            } header: {
                BoxHeading(title: "Backup")
            } footer: {
                Footnote("A single JSON file (fintrack-backup-v2.json) with every account, category, person, group, tag and entry. Save it to Files or iCloud Drive. Older v1 backups still restore.")
            }
            Section {
                HStack(spacing: 16) {
                    LogoTile(size: 54)
                    VStack(alignment: .leading, spacing: 5) {
                        Wordmark(size: 16)
                        Text("Version \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0") · Offline · No ads")
                            .font(.caption).foregroundStyle(Theme.textSecondary)
                    }
                }
                .bareRow(bottom: 12)
            }
        }
        .navigationTitle("settings")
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
            toasts.show("Export failed", symbol: "exclamationmark")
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
    @AppStorage("privacyMode") private var privacy = false
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @State private var editing: Account?
    @State private var adding = false

    var body: some View {
        PageList {
            Section(caps: "Active") {
                ForEach(accounts.filter { $0.archivedAt == nil }) { a in
                    Button { editing = a } label: { row(a) }
                }
            }
            let archived = accounts.filter { $0.archivedAt != nil }
            if !archived.isEmpty {
                Section(caps: "Archived") {
                    ForEach(archived) { a in Button { editing = a } label: { row(a) }.opacity(0.6) }
                }
            }
        }
        .navigationTitle("accounts")
        .toolbar { BarButton(symbol: "plus", label: "Add account") { adding = true } }
        .sheet(item: $editing) { a in AccountEditor(account: a, nextOrder: accounts.count) }
        .sheet(isPresented: $adding) { AccountEditor(account: nil, nextOrder: accounts.count) }
    }

    private func row(_ a: Account) -> some View {
        HStack(spacing: 12) {
            SymbolBadge(symbol: a.kind.symbol, size: 38)
            VStack(alignment: .leading, spacing: 3) {
                Text(a.name).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.textPrimary)
                Text("Opening balance \(Money.text(a.openingBalance, hidden: privacy))").font(.caption).foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption.weight(.semibold)).foregroundStyle(Theme.textTertiary)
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
        SheetPage(title: account == nil ? "New account" : "Edit account", action: "Save",
                  enabled: !name.trimmingCharacters(in: .whitespaces).isEmpty, perform: save) {
            SheetForm {
                SegmentSwitch(options: AccountKind.pickable, selection: $kind, symbol: { $0.symbol }) { $0.title }
                    .bareRow(bottom: 12)
                FieldBox(prompt: "Account name", text: $name)
                    .bareRow(bottom: 6)
                if kind == .bank {
                    PickRow(title: "Bank", options: Seed.banks + ["Other"], selection: $bank) { $0 }
                    .onChange(of: bank) { _, b in if name.isEmpty || Seed.banks.contains(where: { "\($0) Bank" == name }) { name = b == "Other" ? "" : "\(b) Bank" } }
                }
                HStack {
                    Text("Opening balance")
                    Spacer()
                    TextField("0", text: $opening, prompt: Text("0").foregroundStyle(Theme.textTertiary)).keyboardType(.numbersAndPunctuation).multilineTextAlignment(.trailing)
                        .fontWeight(.semibold)
                }
                if let account {
                    Button(account.archivedAt == nil ? "Archive account" : "Unarchive account") {
                        account.archivedAt = account.archivedAt == nil ? .now : nil
                        try? context.save()
                        dismiss()
                    }
                    .foregroundStyle(account.archivedAt == nil ? Theme.danger : Theme.accent)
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
    @State private var editMode: EditMode = .inactive
    /// The categories whose sub-categories are showing.
    @State private var open: Set<UUID> = []

    var body: some View {
        let roots = categories.filter { $0.side == side && $0.parentId == nil }
        let active = roots.filter { $0.archivedAt == nil }
        PageList {
            SegmentSwitch(options: [CategorySide.debit, .credit], selection: $side,
                          symbol: { ($0 == .debit ? EntryKind.debit : .credit).symbol }) { $0 == .debit ? "Debit" : "Credit" }
                .bareRow()

            Section {
                ForEach(lines(active)) { line in
                    switch line {
                    case .category(let c): row(c)
                    case .sub(let s):
                        Text(s.name)
                            .font(.subheadline)
                            .padding(.leading, 46)
                            .swipeActions { Button("Archive") { archive(s) }.tint(Theme.Swipe.remove) }
                    case .add(let c):
                        Button { addingSubTo = c } label: { Label("Add sub-category", systemImage: "plus").foregroundStyle(Theme.textSecondary) }
                            .font(.subheadline)
                            .padding(.leading, 46)
                    }
                }
                // Not while a category is open: the rows under it would stay behind.
                .onMove(perform: open.isEmpty || editMode.isEditing ? { from, to in move(active, from: from, to: to) } : nil)
            } footer: {
                Footnote("Quick Add sorts by how often you use each category. Swipe right to pin one to the front; drag to reorder.")
            }

            let archived = roots.filter { $0.archivedAt != nil }
            if !archived.isEmpty {
                Section(caps: "Archived") {
                    ForEach(archived) { c in
                        HStack(spacing: 12) { CategoryBadge(icon: c.icon, size: 30); Text(c.name); Spacer() }
                            .opacity(0.6)
                            .swipeActions { Button("Restore") { c.archivedAt = nil; try? context.save() }.tint(Theme.Swipe.plain) }
                    }
                }
            }
        }
        .navigationTitle("categories")
        .toolbar {
            ReorderButton(mode: $editMode)
            BarButton(symbol: "plus", label: "Add category") { adding = true }
        }
        .environment(\.editMode, $editMode)
        .sheet(isPresented: $adding) { CategoryEditor(side: side, parent: nil, nextOrder: roots.count) }
        .sheet(item: $editingCategory) { c in CategoryEditor(side: side, parent: nil, nextOrder: 0, editing: c) }
        .sheet(item: $addingSubTo) { p in
            CategoryEditor(side: side, parent: p, nextOrder: 99).presentationDetents([.height(250)])
        }
    }

    /// One row of the list. A list can only move things that are a single row, so what an
    /// open category shows are rows of their own, in line with its name.
    private enum Line: Identifiable {
        case category(Category), sub(Category), add(Category)

        var id: String {
            switch self {
            case .category(let c), .sub(let c): c.id.uuidString
            case .add(let c): "add to \(c.id)"
            }
        }
    }

    private func lines(_ active: [Category]) -> [Line] {
        active.flatMap { c -> [Line] in
            guard open.contains(c.id), !editMode.isEditing else { return [.category(c)] }
            let subs = categories.filter { $0.parentId == c.id && $0.archivedAt == nil }
            return [.category(c)] + subs.map(Line.sub) + (side == .debit ? [.add(c)] : [])
        }
    }

    private func row(_ c: Category) -> some View {
        OpeningRow(isOpen: Binding(get: { open.contains(c.id) },
                                   set: { if $0 { open.insert(c.id) } else { open.remove(c.id) } })) {
            CategoryBadge(icon: c.icon, size: 34)
            Text(c.name).foregroundStyle(Theme.textPrimary)
            if c.pinned { Image(systemName: "pin.fill").font(.caption).foregroundStyle(Theme.textSecondary).accessibilityLabel("Pinned") }
        }
        .swipeActions(edge: .leading) {
            Button(c.pinned ? "Unpin" : "Pin") { c.pinned.toggle(); try? context.save() }.tint(Theme.Swipe.plain)
            Button("Edit") { editingCategory = c }.tint(Theme.Swipe.edit)
        }
        .contextMenu {
            Button { editingCategory = c } label: { Label("Edit icon and colour", systemImage: "paintbrush") }
        }
        .swipeActions(edge: .trailing) {
            Button("Archive") { archive(c) }.tint(Theme.Swipe.remove)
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
    @State private var color = 0xFF9F0A

    private let icons = CategoryIcon.choices

    /// Twelve hues that stay apart from each other, plus the category's own if it is another one.
    private var colors: [Int] {
        let base = [0xFF9F0A, 0xFFD60A, 0xA8D93B, 0x30D158, 0x2CC9B5, 0x64D2FF,
                    0x0A84FF, 0x5E5CE6, 0xBF5AF2, 0xFF5FB0, 0xFF453A, 0xAC8E68]
        guard let own = editing?.colorHex, !base.contains(own) else { return base }
        // Some stored colours are drawn as one of these; then it takes that one's place.
        if let twin = base.firstIndex(of: Palette.distinctCategory(own)) {
            var all = base
            all[twin] = own
            return all
        }
        return base + [own]
    }

    private var clean: String { name.trimmingCharacters(in: .whitespaces) }

    var body: some View {
        SheetPage(title: editing != nil ? "Edit category" : parent == nil ? "New category" : "New sub-category",
                  action: editing == nil ? "Add" : "Save", enabled: !clean.isEmpty, perform: save) {
            if let parent {
                FieldBox(prompt: "Sub-category of \(parent.name)", text: $name, startsFocused: true)
                    .padding(.horizontal, 20)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 24) {
                        // The category as Insights shows it, while it is being made.
                        HStack(spacing: 14) {
                            CategoryBadge(icon: icon, size: 56, tone: .category(color))
                                .id(icon)
                                .transition(.scale(scale: 0.6).combined(with: .opacity))
                            FieldBox(prompt: "Category name", text: $name)
                        }
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: "Colour in Insights")
                            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 6), spacing: 6) {
                                ForEach(colors, id: \.self) { swatch($0) }
                            }
                        }
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: "Icon")
                            IconGrid(symbols: icons, selection: $icon)
                        }
                    }
                    .padding(.horizontal, 20)
                    .padding(.bottom, 20)
                }
                .scrollDismissesKeyboard(.interactively)
            }
        }
        .onAppear {
            guard let editing else { return }
            name = editing.name; color = editing.colorHex
            icon = CategoryIcon.isSymbol(editing.icon) ? editing.icon : (CategoryIcon.symbol(forEmoji: editing.icon) ?? "tag")
        }
    }

    private func swatch(_ c: Int) -> some View {
        let t = Tone.category(c)
        return Button {
            Haptics.select()
            withAnimation(Theme.Motion.snappy) { color = c }
        } label: {
            t.color.frame(width: 34, height: 34)
                .overlay {
                    if color == c {
                        Image(systemName: "checkmark").font(.system(size: 14, weight: .heavy)).foregroundStyle(t.label)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .padding(4)
                .overlay { if color == c { Rectangle().strokeBorder(t.color, lineWidth: 1.5) } }
                .frame(maxWidth: .infinity, minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel("Colour \((colors.firstIndex(of: c) ?? 0) + 1)")
        .accessibilityAddTraits(color == c ? .isSelected : [])
    }

    private func save() {
        if let editing {
            // Sub-categories share their parent's icon and colour.
            editing.name = clean
            for c in allCategories where c.id == editing.id || c.parentId == editing.id {
                c.icon = icon; c.colorHex = color
            }
        } else {
            context.insert(Category(name: clean, side: side, icon: parent?.icon ?? icon, colorHex: parent?.colorHex ?? color,
                                    parentId: parent?.id, sortOrder: nextOrder))
        }
        try? context.save()
        Haptics.success()
        dismiss()
    }
}
