import Foundation
import Observation
import SwiftData

/// One file being imported: which sheet, which row holds the headings, what each
/// column means, and the drafts that come out. Changing any setting re-reads the rows;
/// choices made on single rows (skip, include, category) are kept.
@Observable
final class ImportSession {
    let fileName: String
    let sheets: [Sheet]
    private let categories: [ImportName]
    private let accounts: [ImportName]
    private let existing: [ImportExisting]

    var sheetIndex = 0 { didSet { guessLayout() } }
    var headerRow = 0 { didSet { columns = ImportMapper.guessColumns(header); recompute() } }
    var columns: [ImportColumn] = [] { didSet { recompute() } }
    var positiveIsIncome = false { didSet { recompute() } }
    var defaultAccountId: UUID? { didSet { recompute() } }
    let defaultDebitCategoryId: UUID?
    let defaultCreditCategoryId: UUID?

    private(set) var drafts: [ImportDraft] = []
    private(set) var skipped: [ImportSkip] = []

    /// Row choices, by spreadsheet row number.
    private var includeOverride: [Int: Bool] = [:]
    private var categoryOverride: [Int: UUID] = [:]

    init(fileName: String, sheets: [Sheet], categories: [Category], accounts: [Account],
         existing: [Entry], defaultAccountId: UUID?) {
        self.fileName = fileName
        self.sheets = sheets
        self.categories = categories.filter { $0.archivedAt == nil }
            .map { ImportName(id: $0.id, name: $0.name, side: $0.side, parentId: $0.parentId) }
        self.accounts = accounts.filter { $0.archivedAt == nil }.map { ImportName(id: $0.id, name: $0.name) }
        self.existing = existing.filter { $0.deletedAt == nil && ($0.kind == .debit || $0.kind == .credit) }
            .map { ImportExisting(kind: $0.kind, amount: $0.amount, date: $0.date, note: $0.note) }
        let roots = categories.filter { $0.parentId == nil && $0.archivedAt == nil }
        defaultDebitCategoryId = roots.first { $0.side == .debit && $0.name == "Other" }?.id
            ?? roots.first { $0.side == .debit }?.id
        defaultCreditCategoryId = roots.first { $0.side == .credit && $0.name == "Other Income" }?.id
            ?? roots.first { $0.side == .credit }?.id
        self.defaultAccountId = defaultAccountId
        // Open on the first sheet that has rows.
        sheetIndex = sheets.firstIndex { $0.rows.count > 1 } ?? 0
        guessLayout()
        if let bank = Self.bankAccount(named: fileName, preamble: Array(rows.prefix(headerRow)), accounts: accounts) {
            self.defaultAccountId = bank
        }
    }

    /// A statement usually names its bank in the file name or the lines above the
    /// headings ("HDFC BANK Ltd."). If one of my bank accounts matches, use it.
    private static func bankAccount(named fileName: String, preamble: [[SheetCell]], accounts: [Account]) -> UUID? {
        let text = ([fileName] + preamble.flatMap { $0.map(\.text) }).joined(separator: " ").lowercased()
        let banks = accounts.filter { $0.archivedAt == nil && $0.kind == .bank }
        return banks.first { a in
            let first = a.name.split(separator: " ").first.map { String($0).lowercased() } ?? ""
            let keys = [a.bankCode?.lowercased(), first, a.name.lowercased()].compactMap { $0 }.filter { $0.count >= 3 }
            return keys.contains { key in
                text.range(of: "\\b\(NSRegularExpression.escapedPattern(for: key))\\b", options: .regularExpression) != nil
            }
        }?.id
    }

    var sheet: Sheet { sheets[sheetIndex] }
    var rows: [[SheetCell]] { sheet.rows }
    var header: [SheetCell] { rows.indices.contains(headerRow) ? rows[headerRow] : [] }

    /// How many columns to offer: the widest of the heading row and the first data rows.
    var columnCount: Int {
        let sample = rows.dropFirst(headerRow).prefix(20).map(\.count).max() ?? 0
        return max(header.count, sample)
    }

    func title(ofColumn i: Int) -> String {
        let t = header.indices.contains(i) ? header[i].text : ""
        return t.isEmpty ? "Column \(columnLetter(i))" : t
    }

    /// The first non-empty values under a column, to help choose what it is.
    func sample(ofColumn i: Int) -> String {
        rows.dropFirst(headerRow + 1)
            .compactMap { $0.indices.contains(i) && !$0[i].isEmpty ? $0[i].text : nil }
            .prefix(2)
            .joined(separator: " · ")
    }

    func columnLetter(_ i: Int) -> String {
        var n = i + 1
        var s = ""
        while n > 0 {
            let r = (n - 1) % 26
            s = String(UnicodeScalar(UInt8(65 + r))) + s
            n = (n - 1) / 26
        }
        return s
    }

    func setColumn(_ i: Int, to kind: ImportColumn) {
        var c = columns
        while c.count <= i { c.append(.ignore) }
        // One column per meaning: picking Date here clears it elsewhere.
        if kind != .ignore, let other = c.firstIndex(of: kind), other != i { c[other] = .ignore }
        c[i] = kind
        columns = c
    }

    func column(_ i: Int) -> ImportColumn { columns.indices.contains(i) ? columns[i] : .ignore }

    /// What's still missing before anything can be imported.
    var problem: String? {
        if !columns.contains(.date) { return "Choose which column has the date." }
        if !columns.contains(where: { $0 == .amount || $0 == .debit || $0 == .credit }) {
            return "Choose which column has the amount."
        }
        if defaultAccountId == nil { return "Choose an account." }
        return nil
    }

    /// A single signed Amount column with no Dr/Cr column: unsigned numbers need a direction.
    var needsDirection: Bool {
        columns.contains(.amount) && !columns.contains(.type)
    }

    // MARK: Results

    var included: [ImportDraft] { drafts.filter(\.include) }
    var duplicates: Int { drafts.filter(\.isDuplicate).count }
    var totalOut: Paise { included.filter { $0.kind == .debit }.reduce(0) { $0 + $1.amount } }
    var totalIn: Paise { included.filter { $0.kind == .credit }.reduce(0) { $0 + $1.amount } }

    func toggle(_ draft: ImportDraft) {
        includeOverride[draft.row] = !draft.include
        apply()
    }

    func setCategory(_ id: UUID, for draft: ImportDraft) {
        categoryOverride[draft.row] = id
        apply()
    }

    func includeDuplicates(_ on: Bool) {
        for d in drafts where d.isDuplicate { includeOverride[d.row] = on }
        apply()
    }

    private func guessLayout() {
        let h = ImportMapper.headerRow(in: sheet.rows)
        includeOverride = [:]
        categoryOverride = [:]
        if h == headerRow {
            columns = ImportMapper.guessColumns(header)
        } else {
            headerRow = h
        }
    }

    private var computed: [ImportDraft] = []

    private func recompute() {
        guard !sheets.isEmpty else { return }
        let options = ImportOptions(headerRow: headerRow, columns: columns, positiveIsIncome: positiveIsIncome,
                                    defaultAccountId: defaultAccountId,
                                    defaultDebitCategoryId: defaultDebitCategoryId,
                                    defaultCreditCategoryId: defaultCreditCategoryId)
        let result = ImportMapper.drafts(rows: rows, options: options, categories: categories,
                                         accounts: accounts, existing: existing)
        computed = result.drafts
        skipped = result.skipped
        apply()
    }

    private func apply() {
        drafts = computed.map { d in
            var d = d
            if let on = includeOverride[d.row] { d.include = on }
            if let c = categoryOverride[d.row], categories.contains(where: { $0.id == c && $0.side == (d.kind == .credit ? .credit : .debit) }) {
                d.categoryId = c
            }
            return d
        }
    }

    // MARK: Save

    /// Saves every included draft as an entry marked with one batch id. Debits are
    /// "for me"; credits are income. Pinned tags are not added: old rows aren't part
    /// of today's trip.
    func save(in context: ModelContext, categories: [UUID: Category]) -> (batch: UUID, count: Int) {
        let batch = UUID()
        var count = 0
        for d in included {
            guard let accountId = d.accountId ?? defaultAccountId else { continue }
            var ledger = LedgerEntry(id: UUID(), kind: d.kind, amount: d.amount, date: d.date, accountId: accountId)
            ledger.categoryId = d.categoryId
            if d.kind == .credit {
                ledger.creditType = .income
            } else {
                ledger.shares = [LedgerShare(personId: nil, amount: d.amount, mode: .mine)]
            }
            guard Validation.validate(ledger) == nil else { continue }

            let entry = Entry(kind: d.kind, amount: d.amount, date: d.date, accountId: accountId)
            entry.categoryId = d.categoryId
            entry.creditType = ledger.creditType
            entry.note = d.note
            entry.importBatchId = batch
            context.insert(entry)
            for s in ledger.shares {
                let share = Share(personId: s.personId, amount: s.amount, mode: s.mode)
                context.insert(share)
                share.entry = entry
            }
            if let id = d.categoryId, let c = categories[id] {
                c.usageCount += 1
                if let p = c.parentId, let parent = categories[p] { parent.usageCount += 1 }
            }
            count += 1
        }
        try? context.save()
        ImportHistory.remember(batch, fileName: fileName)
        return (batch, count)
    }
}

/// File names of past imports, so the list can say where entries came from.
/// The entries themselves carry the batch id (and travel in backups).
enum ImportHistory {
    private static let key = "importBatchNames"

    static func remember(_ batch: UUID, fileName: String) {
        var names = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
        names[batch.uuidString] = fileName
        UserDefaults.standard.set(names, forKey: key)
    }

    static func name(of batch: UUID) -> String {
        (UserDefaults.standard.dictionary(forKey: key) as? [String: String])?[batch.uuidString] ?? "Spreadsheet"
    }

    static func forget(_ batch: UUID) {
        var names = UserDefaults.standard.dictionary(forKey: key) as? [String: String] ?? [:]
        names[batch.uuidString] = nil
        UserDefaults.standard.set(names, forKey: key)
    }

    /// Deletes every entry from one import (including any later moved to Recently deleted).
    static func undo(_ batch: UUID, in context: ModelContext) -> Int {
        let descriptor = FetchDescriptor<Entry>(predicate: #Predicate { $0.importBatchId == batch })
        let entries = (try? context.fetch(descriptor)) ?? []
        for e in entries { context.delete(e) }
        try? context.save()
        forget(batch)
        return entries.count
    }
}
