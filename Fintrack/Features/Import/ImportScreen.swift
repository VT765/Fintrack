import SwiftUI
import SwiftData
import UniformTypeIdentifiers

/// Settings › Import spreadsheet: pick a file, then match columns and check rows.
/// Also lists past imports, each of which can be undone as a whole.
struct ImportScreen: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toasts
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @Query(filter: #Predicate<Entry> { $0.importBatchId != nil }) private var imported: [Entry]

    @State private var picking = false
    @State private var session: ImportSession?
    @State private var readError: String?
    @State private var confirmUndo: PastImport?

    static let fileTypes: [UTType] = [
        UTType("org.openxmlformats.spreadsheetml.sheet") ?? .spreadsheet,
        .commaSeparatedText, .tabSeparatedText, .plainText,
    ]

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    Image(systemName: "tablecells")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.bottom, 4)
                    Text("Bring in a bank statement or your old expense sheet")
                        .font(.headline)
                    Text("Excel (.xlsx) or CSV. You match the columns and check every row before anything is saved.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(.vertical, 6)
                Button { picking = true } label: {
                    Label("Choose a file", systemImage: "doc.badge.plus")
                }
            }

            if !pastImports.isEmpty {
                Section {
                    ForEach(pastImports) { past in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(past.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                                Text("\(past.count) entries · \(past.range)")
                                    .font(.caption).foregroundStyle(Theme.textSecondary)
                            }
                            Spacer()
                            Button("Undo") { confirmUndo = past }
                                .buttonStyle(.bordered)
                                .tint(Theme.red)
                                .accessibilityLabel("Undo import of \(past.name)")
                        }
                    }
                } header: {
                    Text("Past imports")
                } footer: {
                    Text("Undo deletes every entry that came from that file.")
                }
            }

            Section("What Fintrack reads") {
                info("calendar", "Dates", "Day first, like 21/12/2025 or 21-Dec-25. Excel dates too.")
                info("indianrupeesign", "Amounts", "₹, Rs, INR, lakh commas, Dr / Cr, −minus and (brackets).")
                info("square.grid.2x2", "Categories", "From a Category column, or words like Swiggy, Uber, Amazon.")
                info("doc.on.doc", "Duplicates", "Rows matching an entry you already have are left out.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Import")
        .navigationBarTitleDisplayMode(.inline)
        .fileImporter(isPresented: $picking, allowedContentTypes: Self.fileTypes) { result in
            open(result)
        }
        .navigationDestination(isPresented: Binding(get: { session != nil }, set: { if !$0 { session = nil } })) {
            if let session {
                ImportReviewView(session: session) { batch, count in
                    self.session = nil
                    Haptics.success()
                    toasts.show("Imported \(count) \(count == 1 ? "entry" : "entries")", actionTitle: "Undo") {
                        _ = ImportHistory.undo(batch, in: context)
                    }
                }
            }
        }
        .alert("Can't read this file", isPresented: Binding(get: { readError != nil }, set: { if !$0 { readError = nil } })) {
            Button("OK") {}
        } message: { Text(readError ?? "") }
        .confirmationDialog("Undo this import?", isPresented: Binding(get: { confirmUndo != nil }, set: { if !$0 { confirmUndo = nil } }),
                            titleVisibility: .visible, presenting: confirmUndo) { past in
            Button("Delete \(past.count) entries", role: .destructive) {
                let n = ImportHistory.undo(past.id, in: context)
                Haptics.success()
                toasts.show("Removed \(n) imported \(n == 1 ? "entry" : "entries")")
            }
        } message: { past in
            Text("Every entry from \(past.name) is deleted for good. Entries you added yourself stay.")
        }
    }

    private func info(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Image(systemName: symbol)
                .frame(width: 22)
                .foregroundStyle(Theme.textSecondary)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail).font(.caption).foregroundStyle(Theme.textSecondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func open(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            let sheets = try SheetReader.read(data, fileName: url.lastPathComponent)
            guard sheets.contains(where: { $0.rows.count > 1 }) else { throw SheetReadError.empty }
            let entries = (try? context.fetch(FetchDescriptor<Entry>())) ?? []
            let lastAccount = UserDefaults.standard.string(forKey: "lastAccountId").flatMap(UUID.init(uuidString:))
            let live = accounts.filter { $0.archivedAt == nil }
            let account = live.first { $0.id == lastAccount }?.id ?? live.first?.id
            session = ImportSession(fileName: url.lastPathComponent, sheets: sheets, categories: categories,
                                    accounts: accounts, existing: entries, defaultAccountId: account)
        } catch SheetReadError.notASpreadsheet {
            readError = "Fintrack reads .xlsx and .csv files. Old .xls or Numbers files: export them as .xlsx or CSV first."
        } catch SheetReadError.empty {
            readError = "This file has no rows to import."
        } catch SheetReadError.damaged {
            readError = "The file looks damaged. Try exporting it again."
        } catch {
            readError = error.localizedDescription
        }
    }

    // MARK: Past imports

    struct PastImport: Identifiable {
        let id: UUID
        let name: String
        let count: Int
        let range: String
        let importedAt: Date
    }

    private var pastImports: [PastImport] {
        let groups = Dictionary(grouping: imported.filter { $0.deletedAt == nil }) { $0.importBatchId! }
        return groups.map { id, entries in
            let dates = entries.map(\.date)
            let lo = dates.min() ?? .now, hi = dates.max() ?? .now
            let f = Date.FormatStyle().day().month(.abbreviated).year(.twoDigits)
            let range = Calendar.current.isDate(lo, inSameDayAs: hi) ? lo.formatted(f) : "\(lo.formatted(f)) – \(hi.formatted(f))"
            return PastImport(id: id, name: ImportHistory.name(of: id), count: entries.count, range: range,
                              importedAt: entries.map(\.createdAt).min() ?? .now)
        }
        .sorted { $0.importedAt > $1.importedAt }
    }
}

// MARK: - Review

/// Match columns, check rows, then import.
struct ImportReviewView: View {
    @Bindable var session: ImportSession
    let onDone: (UUID, Int) -> Void

    @Environment(\.modelContext) private var context
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query(sort: \Category.sortOrder) private var categories: [Category]
    @State private var showSkipped = false

    var body: some View {
        let lookup = Lookup(accounts: accounts, categories: categories, people: [])
        List {
            Section("File") {
                LabeledContent {
                    Text("\(session.sheet.rows.count) rows").foregroundStyle(Theme.textSecondary)
                } label: {
                    Label(session.fileName, systemImage: "doc.text").lineLimit(1)
                }
                if session.sheets.count > 1 {
                    Picker("Sheet", selection: $session.sheetIndex) {
                        ForEach(session.sheets.indices, id: \.self) { i in
                            Text(session.sheets[i].name).tag(i)
                        }
                    }
                }
                Stepper(value: $session.headerRow, in: 0...max(0, session.rows.count - 1)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Headings on row \(session.headerRow + 1)")
                        Text(session.header.map(\.text).filter { !$0.isEmpty }.prefix(4).joined(separator: " · "))
                            .font(.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
                    }
                }
            }

            Section {
                ForEach(0..<session.columnCount, id: \.self) { i in
                    columnRow(i)
                }
            } header: {
                Text("Columns")
            } footer: {
                Text("Guessed from the headings. Tap a column to change what it holds.")
            }

            Section {
                Picker("Account", selection: $session.defaultAccountId) {
                    ForEach(accounts.filter { $0.archivedAt == nil }) { a in
                        Text(a.name).tag(Optional(a.id))
                    }
                }
                if session.needsDirection {
                    Picker("Plain numbers are", selection: $session.positiveIsIncome) {
                        Text("Money out").tag(false)
                        Text("Money in").tag(true)
                    }
                }
            } header: {
                Text("Defaults")
            } footer: {
                Text(session.needsDirection
                     ? "The account is used when a row doesn't name one. Numbers with −, Dr or (brackets) are always money out; Cr is money in."
                     : "Used when a row doesn't name an account.")
            }

            if let problem = session.problem {
                Section {
                    Label(problem, systemImage: "exclamationmark.triangle.fill")
                        .foregroundStyle(Theme.textPrimary)
                }
            } else {
                summary
                preview(lookup)
                if !session.skipped.isEmpty {
                    Section {
                        DisclosureGroup(isExpanded: $showSkipped) {
                            ForEach(session.skipped) { s in
                                Text("Row \(s.row) · \(s.reason)")
                                    .font(.subheadline).foregroundStyle(Theme.textSecondary)
                            }
                        } label: {
                            Text("\(session.skipped.count) \(session.skipped.count == 1 ? "row" : "rows") can't be read")
                        }
                    } footer: {
                        Text("Totals, blank lines and rows without a date or amount are left out.")
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Check & import")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { importButton }
    }

    // MARK: Parts

    private func columnRow(_ i: Int) -> some View {
        let current = session.column(i)
        return Menu {
            Picker("This column is", selection: Binding(get: { session.column(i) }, set: { session.setColumn(i, to: $0) })) {
                ForEach(ImportColumn.allCases) { c in
                    Text(c.title).tag(c)
                }
            }
        } label: {
            HStack(spacing: 12) {
                Text(session.columnLetter(i))
                    .font(.caption.weight(.bold).monospaced())
                    .foregroundStyle(Theme.textSecondary)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Text(session.title(ofColumn: i)).font(.subheadline.weight(.semibold)).lineLimit(1)
                    let sample = session.sample(ofColumn: i)
                    if !sample.isEmpty {
                        Text(sample).font(.caption).foregroundStyle(Theme.textSecondary).lineLimit(1)
                    }
                }
                .foregroundStyle(Theme.textPrimary)
                Spacer(minLength: 8)
                HStack(spacing: 4) {
                    Text(current == .ignore ? "Skip" : current.title)
                    Image(systemName: "chevron.up.chevron.down").font(.caption2)
                }
                .font(.subheadline.weight(current == .ignore ? .regular : .semibold))
                .foregroundStyle(current == .ignore ? Theme.textTertiary : Theme.textPrimary)
            }
        }
        .accessibilityLabel("Column \(session.columnLetter(i)), \(session.title(ofColumn: i)): \(current.title)")
    }

    private var summary: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                Text("\(session.included.count) \(session.included.count == 1 ? "entry" : "entries") to import")
                    .font(.title3.weight(.bold))
                HStack(spacing: 18) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Money out").font(.caption).foregroundStyle(Theme.textSecondary)
                        AmountText(paise: session.totalOut, size: 17)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Money in").font(.caption).foregroundStyle(Theme.textSecondary)
                        AmountText(paise: session.totalIn, size: 17, color: Theme.credit)
                    }
                }
            }
            .padding(.vertical, 4)
            if session.duplicates > 0 {
                Toggle(isOn: Binding(get: { session.drafts.filter(\.isDuplicate).allSatisfy(\.include) },
                                     set: { session.includeDuplicates($0) })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Include \(session.duplicates) already saved")
                        Text("Same day, amount and note as an entry you have.")
                            .font(.caption).foregroundStyle(Theme.textSecondary)
                    }
                }
            }
        }
    }

    private func preview(_ lookup: Lookup) -> some View {
        Section {
            ForEach(session.drafts) { d in
                let side: CategorySide = d.kind == .credit ? .credit : .debit
                DraftRow(draft: d, lookup: lookup, defaultAccountId: session.defaultAccountId,
                         choices: categories.filter { $0.side == side && $0.parentId == nil && $0.archivedAt == nil },
                         onCategory: { session.setCategory($0, for: d) })
                    .contentShape(Rectangle())
                    .onTapGesture {
                        Haptics.tap()
                        session.toggle(d)
                    }
                    .accessibilityAction(named: d.include ? "Leave out" : "Include") { session.toggle(d) }
            }
        } header: {
            Text("Rows")
        } footer: {
            Text("Tap a row to leave it out. Tap its icon to change the category. Expenses are saved as yours; change Paid for later if you need to.")
        }
    }

    private var importButton: some View {
        let count = session.included.count
        let enabled = session.problem == nil && count > 0
        return Button {
            let byId = Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
            let result = session.save(in: context, categories: byId)
            onDone(result.batch, result.count)
        } label: {
            Text(count > 0 ? "Import \(count) \(count == 1 ? "entry" : "entries")" : "Nothing to import")
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 16)
                .foregroundStyle(enabled ? Color.black : Theme.textTertiary)
                .background(enabled ? Theme.accent : Theme.elevated, in: Capsule())
        }
        .disabled(!enabled)
        .padding(.horizontal, 20)
        .padding(.top, 8)
        .padding(.bottom, 8)
        .background(Theme.background.opacity(0.92))
    }
}

/// One row of the preview: tick, category, note, date and amount.
private struct DraftRow: View {
    let draft: ImportDraft
    let lookup: Lookup
    let defaultAccountId: UUID?
    let choices: [Category]
    let onCategory: (UUID) -> Void

    var body: some View {
        let category = draft.categoryId.flatMap { lookup.categories[$0] }
        HStack(spacing: 12) {
            Image(systemName: draft.include ? "checkmark.circle.fill" : "circle")
                .font(.title3)
                .foregroundStyle(draft.include ? Theme.accent : Theme.textTertiary)
            Menu {
                Section("Category") {
                    ForEach(choices) { c in
                        Button { onCategory(c.id) } label: {
                            if c.id == lookup.root(draft.categoryId)?.id {
                                Label("\(c.icon) \(c.name)", systemImage: "checkmark")
                            } else {
                                Text("\(c.icon) \(c.name)")
                            }
                        }
                    }
                }
            } label: {
                Text(category?.icon ?? "✨")
                    .font(.system(size: 18))
                    .frame(width: 36, height: 36)
                    .background(Theme.elevated, in: Circle())
                    .overlay(alignment: .bottomTrailing) {
                        Image(systemName: "chevron.down.circle.fill")
                            .font(.system(size: 12))
                            .foregroundStyle(Theme.textSecondary, Theme.background)
                            .offset(x: 3, y: 3)
                    }
            }
            .accessibilityLabel("Category: \(category?.name ?? "none"). Change")
            VStack(alignment: .leading, spacing: 2) {
                Text(draft.note.isEmpty ? (category?.name ?? "Entry") : draft.note)
                    .font(.subheadline.weight(.semibold))
                    .lineLimit(1)
                Text(detail(category))
                    .font(.caption)
                    .foregroundStyle(draft.isDuplicate ? Theme.textPrimary : Theme.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 8)
            AmountText(paise: draft.amount, sign: draft.kind == .credit ? .always : .none, size: 15,
                       color: draft.kind == .credit ? Theme.credit : Theme.textPrimary)
        }
        .opacity(draft.include ? 1 : 0.45)
        .accessibilityElement(children: .contain)
    }

    private func detail(_ category: Category?) -> String {
        var parts = [draft.date.formatted(.dateTime.day().month(.abbreviated).year(.twoDigits))]
        if let c = category { parts.append(c.name) }
        // The account only when the row names its own; otherwise every row would repeat it.
        if draft.accountId != defaultAccountId, let a = draft.accountId.flatMap({ lookup.accounts[$0] }) {
            parts.append(a.name)
        }
        if draft.isDuplicate { parts.insert("Already saved?", at: 0) }
        return parts.joined(separator: " · ")
    }
}
