import Foundation

/// The Excel file, in two designs: with the logo, black header and look of the app, or plain.
/// Both have the same sheets and numbers. Totals are formulas, so they follow what the user changes or filters.
nonisolated struct ExportWorkbook {
    /// The pictures of the Fintrack design, drawn by `ExportArt`. nil makes a plain file.
    struct Art: Sendable { var logo: Data, logoSize: CGSize, rosette: Data }

    let report: ExportReport
    let art: Art?
    private let hasPaise: Bool

    nonisolated init(report: ExportReport, art: Art?) {
        self.report = report
        self.art = art
        hasPaise = report.hasPaise
    }

    nonisolated static func sheetNames(_ o: ExportOptions) -> [String] {
        (o.summary ? ["Summary"] : []) + ["Entries"] + (o.people ? ["Paid for", "Dues"] : []) + (o.income ? ["Accounts"] : [])
    }

    nonisolated func data() -> Data {
        let entries = entriesSheet()
        var sheets = report.options.summary ? [summarySheet(entries)] : []
        sheets.append(entries.sheet)
        if report.options.people { sheets += [paidForSheet(), duesSheet()] }
        if report.options.income { sheets.append(accountsSheet()) }
        return Workbook(title: report.fileName, author: branded ? "Fintrack" : "", sheets: sheets).data()
    }

    // MARK: Look

    private typealias P = Palette.Paper
    private var branded: Bool { art != nil }
    private var plain: CellStyle { CellStyle() }
    /// A row of a table: a hairline under it.
    private var row: CellStyle { branded ? plain.with { $0.bottom = .init(color: P.line) } : plain }
    private var grey: CellStyle { row.with { if branded { $0.color = P.grey } } }
    private var strong: CellStyle { row.with { $0.bold = branded } }
    private var band: CellStyle { plain.with { $0.fill = Palette.background } }

    private func sheetName(_ s: String) -> String { branded ? s.lowercased() : s }
    private func caps(_ s: String) -> String { branded ? s.uppercased() : s }

    /// ₹ with lakh and crore commas. The commas depend on the size of the number, and a preview on a
    /// phone only shows the ₹ when it is written this way.
    private func money(_ p: Paise) -> String {
        let rs = "[$₹-4009]", n = p.magnitude / 100, end = hasPaise ? "0.00" : "0"
        let digits = (n < 1_00_000 ? "#,##" : n < 1_00_00_000 ? #"##\,##\,##"# : #"##\,##\,##\,##"#) + end
        return p < 0 ? "\(rs)\(digits);-\(rs)\(digits)" : rs + digits
    }

    /// For a total that can change size: Excel picks the commas as it goes.
    private var liveMoney: String {
        let rs = "[$₹-4009]", end = hasPaise ? "0.00" : "0"
        return #"[>=10000000]\#(rs)##\,##\,##\,##\#(end);[>=100000]\#(rs)##\,##\,##\#(end);\#(rs)#,##\#(end)"#
    }

    // MARK: Tables

    private enum Kind { case text, date, money }
    private struct Column {
        var title: String, width: Double, kind: Kind = .text
        var isSummed = false
        /// Text colour in the Fintrack design.
        var color: Int? = nil, bold = false
    }
    private struct Table { var sheet: WorkbookSheet, first: Int, last: Int }

    /// Fintrack design: a black title, then the totals, then the header, all three always in view.
    /// Plain: the header in row 1, where other programs look for it, and the totals last.
    private func table(_ name: String, _ columns: [Column], _ rows: [[CellValue]]) -> Table {
        var s = WorkbookSheet(name: sheetName(name), widths: columns.map(\.width))
        let header = branded ? 2 : 0, first = header + 1, last = header + max(rows.count, 1)
        let edge = branded ? 1 : 0

        func totals(_ r: Int, _ label: String, _ style: CellStyle) {
            let sums = columns.indices.map { c in columns[c].isSummed ? rows.reduce(0) { $0 + Self.paise($1[c]) } : 0 }
            // A filter only makes a total of positive amounts smaller, so only large ones need room to change size.
            let live = sums.contains { $0.magnitude >= 1_00_000_00 } || rows.contains { $0.contains { Self.paise($0) < 0 } }
            for (c, column) in columns.enumerated() {
                if column.isSummed {
                    s.set(r, c, .formula("SUBTOTAL(109,\(WorkbookSheet.ref(first, c)):\(WorkbookSheet.ref(last, c)))", .money(sums[c])),
                          style.with { $0.format = live && sums[c] >= 0 ? liveMoney : money(sums[c]) })
                } else {
                    s.set(r, c, c == 0 ? .text(label) : .blank, c == 0 ? style.with { $0.indent = edge } : style)
                }
            }
        }

        if branded {
            s.showsGrid = false
            s.tab = P.ink
            for c in columns.indices { s.set(0, c, .blank, band) }
            s.set(0, 0, .text(name.lowercased()), band.with { $0.font = "Times New Roman"; $0.size = 20; $0.bold = true; $0.color = 0xFFFFFF; $0.indent = 1 })
            s.set(0, min(3, columns.count - 1), .text(report.span.title.uppercased()), band.with { $0.size = 9; $0.bold = true; $0.color = Palette.textSecondary })
            totals(1, "Total shown", plain.with { $0.bold = true; $0.fill = P.tile })
            s.height(0, 38); s.height(1, 24); s.height(2, 22)
        }
        for (c, column) in columns.enumerated() {
            s.set(header, c, .text(column.title), plain.with {
                $0.bold = true
                $0.align = column.kind == .money ? .right : .left
                if branded { $0.fill = P.ink; $0.color = 0xFFFFFF; $0.size = 9; $0.indent = c == 0 ? 1 : 0 } else { $0.bottom = .init() }
            })
        }
        for (i, values) in rows.enumerated() {
            if branded { s.height(first + i, 19) }
            for (c, column) in columns.enumerated() {
                let style = row.with {
                    if branded { $0.color = column.color; $0.bold = column.bold; if c == 0 { $0.indent = 1 } }
                    switch column.kind {
                    case .text: break
                    case .date: $0.format = "d mmm yyyy"; $0.align = .left
                    case .money:
                        let p = Self.paise(values[c])
                        $0.format = money(p)
                        if branded, p < 0 { $0.color = P.orange }
                    }
                }
                s.set(first + i, c, values[c], style)
            }
        }
        if !branded, columns.contains(where: \.isSummed) {
            totals(last + 1, "Total", plain.with { $0.bold = true; $0.top = .init() })
        }
        s.filter = (header, last, columns.count)
        s.frozenRows = first
        s.frozenColumns = 1
        s.landscape = true
        return Table(sheet: s, first: first, last: last)
    }

    private static func paise(_ v: CellValue) -> Paise {
        switch v {
        case .money(let p), .formula(_, .money(let p)): p
        default: 0
        }
    }

    private func part(_ p: Paise) -> CellValue { p == 0 ? .blank : .money(p) }
    private func words(_ s: String) -> CellValue { s.isEmpty ? .blank : .text(s) }

    // MARK: Entries

    private struct EntriesTable { var sheet: WorkbookSheet, columns: [String], first: Int, last: Int }

    private func entriesSheet() -> EntriesTable {
        let o = report.options, quiet = P.grey
        var columns = [Column(title: "Date", width: 14, kind: .date), Column(title: "Type", width: 10, color: quiet), Column(title: "Category", width: 19),
                       Column(title: "Sub-category", width: 19), Column(title: "Note", width: 25), Column(title: "Account", width: 13, color: quiet), Column(title: "To account", width: 12, color: quiet)]
        if o.people { columns.append(Column(title: "People", width: 34, color: quiet)) }
        columns += [Column(title: "Tags", width: 14, color: quiet), Column(title: "Amount", width: 14, kind: .money, bold: true),
                    Column(title: "My spending", width: 14, kind: .money, isSummed: true), Column(title: "My treats", width: 13, kind: .money, isSummed: true),
                    Column(title: "To get back", width: 14, kind: .money, isSummed: true)]
        if o.income { columns.append(Column(title: "Income", width: 14, kind: .money, isSummed: true, color: P.green)) }
        columns.append(Column(title: "Received back", width: 15, kind: .money, isSummed: true, color: P.green))

        let rows = report.rows.map { e -> [CellValue] in
            var out: [CellValue] = [.date(e.date), .text(e.type), words(e.category), words(e.sub), words(e.note), words(e.account), words(e.toAccount)]
            if o.people { out.append(words(e.people)) }
            out += [words(e.tags.joined(separator: ", ")), .money(e.amount), part(e.mine), part(e.treat), part(e.back)]
            if o.income { out.append(part(e.income)) }
            out.append(part(e.received))
            return out
        }
        let t = table("Entries", columns, rows)
        return EntriesTable(sheet: t.sheet, columns: columns.map(\.title), first: t.first, last: t.last)
    }

    // MARK: People and accounts

    private func paidForSheet() -> WorkbookSheet {
        let quiet = P.grey
        return table("Paid for", [Column(title: "Date", width: 14, kind: .date), Column(title: "Note", width: 25), Column(title: "Category", width: 19, color: quiet), Column(title: "Person", width: 18),
                                  Column(title: "Group", width: 13, color: quiet), Column(title: "How", width: 12, color: quiet), Column(title: "Their part", width: 14, kind: .money, isSummed: true, bold: true),
                                  Column(title: "Whole bill", width: 14, kind: .money, color: quiet)],
                     report.parts.map { [.date($0.date), words($0.note), words($0.category), .text($0.person), words($0.group), .text($0.how), .money($0.amount), .money($0.bill)] }).sheet
    }

    private func duesSheet() -> WorkbookSheet {
        let columns = [Column(title: "Person", width: 20), Column(title: "Group", width: 13, color: P.grey)]
            + ["Before", "I paid", "Paid back", "Closed"].map { Column(title: $0, width: 15, kind: .money, isSummed: true) } + [Column(title: "Owes me", width: 15, kind: .money, isSummed: true, bold: true)]
        let first = branded ? 4 : 2
        return table("Dues", columns, report.dues.enumerated().map { i, d in
            let n = first + i
            return [.text(d.name), words(d.group), part(d.before), part(d.paid), part(d.returned), part(d.closed), .formula("C\(n)+D\(n)-E\(n)-F\(n)", .money(d.now))]
        }).sheet
    }

    private func accountsSheet() -> WorkbookSheet {
        let columns = [Column(title: "Account", width: 20), Column(title: "Kind", width: 13, color: P.grey)]
            + ["Opening", "Money in", "Money out", "Moved in", "Moved out"].map { Column(title: $0, width: 15, kind: .money, isSummed: true) } + [Column(title: "Closing", width: 15, kind: .money, isSummed: true, bold: true)]
        let first = branded ? 4 : 2
        var t = table("Accounts", columns, report.accounts.enumerated().map { i, a in
            let n = first + i
            return [.text(a.name), .text(a.kind), part(a.opening), part(a.cameIn), part(a.wentOut), part(a.movedIn), part(a.movedOut), .formula("C\(n)+D\(n)-E\(n)+F\(n)-G\(n)", .money(a.closing))]
        })
        if let note = report.accountsNote { t.sheet.set(t.last + 3, 0, .text(note), plain.with { $0.color = P.grey; $0.indent = branded ? 1 : 0 }) }
        return t.sheet
    }

    // MARK: Summary

    private func summarySheet(_ entries: EntriesTable) -> WorkbookSheet {
        let r = report, left = branded ? 1 : 0
        var s = WorkbookSheet(name: sheetName("Summary"), widths: branded ? [3, 25, 17, 17, 17, 34, 3] : [25, 17, 17, 17, 34])
        var at: Int

        if let art {
            s.showsGrid = false
            s.tab = P.ink
            for (i, h) in [16.0, 30, 16, 36, 18, 18].enumerated() {
                s.height(i, h)
                for c in 0..<7 { s.set(i, c, .blank, band) }
            }
            s.set(3, 1, .text(r.span.heading), band.with { $0.font = "Times New Roman"; $0.size = 28; $0.bold = true; $0.color = 0xFFFFFF })
            s.set(4, 1, .text("\(r.span.range)  ·  \(r.countText)  ·  exported \(ExportText.day(r.exported, year: true, short: false))"), band.with { $0.color = Palette.textSecondary })
            s.images = [SheetImage(png: art.logo, name: "Fintrack", row: 1, column: 1, width: Int(art.logoSize.width * 1.12), height: Int(art.logoSize.height * 1.12)),
                        SheetImage(png: art.rosette, name: "Rosette", row: 0, column: 5, x: 72, y: 11, width: 158, height: 158)]
            at = 7
        } else {
            s.set(0, 0, .text("Expense report: \(r.span.title)"), plain.with { $0.bold = true; $0.size = 16 })
            s.set(1, 0, .text("\(r.span.range), \(r.countText)"), plain)
            s.height(0, 22)
            at = 3
        }

        // The big figures, each worked out from the entries sheet.
        let sheet = WorkbookSheet.quoted(entries.sheet.name)
        func column(_ title: String) -> String {
            let c = entries.columns.firstIndex(of: title) ?? 0
            return "\(sheet)!\(WorkbookSheet.ref(entries.first, c)):\(WorkbookSheet.ref(entries.last, c))"
        }
        func sum(_ title: String) -> String { "SUM(\(column(title)))" }
        func whole(_ type: String) -> String { "SUMIF(\(column("Type")),\"\(type)\",\(column("Amount")))" }
        let label = plain.with { $0.bold = true; if branded { $0.color = P.grey; $0.size = 8 } }
        func figures(_ items: [(title: String, formula: String, value: Paise, color: Int?)]) {
            for (i, f) in items.enumerated() {
                s.set(at, left + i, .text(caps(f.title)), label)
                s.set(at + 1, left + i, .formula(f.formula, .money(f.value)), plain.with {
                    $0.format = money(f.value); $0.align = .left; $0.size = 12
                    if branded { $0.size = 17; $0.bold = true; $0.color = f.color }
                })
            }
            if branded { s.height(at + 1, 28) }
            at += 3
        }
        figures([("Money out", whole("Debit"), r.moneyOut, nil), ("My spending", sum("My spending"), r.mine, nil),
                 ("My treats", sum("My treats"), r.treat, nil), ("To get back", sum("To get back"), r.back, nil)])
        figures(r.options.income
            ? [("Money in", whole("Credit"), r.income + r.received, P.green), ("Income", sum("Income"), r.income, nil), ("Received back", sum("Received back"), r.received, nil)]
            : [("Received back", sum("Received back"), r.received, P.green)])

        // Ranked lists.
        let edge = CellStyle.Edge(weight: branded ? .medium : .thin, color: P.ink)
        func block(_ title: String, _ heads: [String], bars: Bool = false) {
            let wide = bars ? 5 : heads.count + 1
            if branded { s.height(at, 20) }
            for c in 0..<wide { s.set(at, left + c, .blank, plain.with { $0.bottom = edge }) }
            s.set(at, left, .text(caps(title)), label.with { $0.bottom = edge })
            for (c, h) in heads.enumerated() {
                s.set(at, left + 1 + c, .text(h), plain.with { $0.bottom = edge; $0.align = .right; if branded { $0.color = P.grey; $0.size = 9 } else { $0.bold = true } })
            }
            at += 1
        }
        func amount(_ c: Int, _ p: Paise, _ style: CellStyle) { s.set(at, left + c, .money(p), style.with { $0.format = money(p) }) }
        func line(_ name: String) {
            if branded { s.height(at, 18) }
            s.set(at, left, .text(name), row)
        }

        if !r.categories.isEmpty {
            block("Where my money went", ["My spending", "Share", "Entries"], bars: true)
            let first = at, last = at + r.categories.count - 1, most = r.categories[0].amount
            let all = "\(WorkbookSheet.ref(first, left + 1, fixed: true)):\(WorkbookSheet.ref(last, left + 1, fixed: true))"
            for c in r.categories {
                let here = WorkbookSheet.ref(at, left + 1)
                line(c.name)
                amount(1, c.amount, strong)
                s.set(at, left + 2, .formula("\(here)/SUM(\(all))", .fraction(Double(c.amount) / Double(max(r.mine, 1)))), grey.with { $0.format = "0%" })
                s.set(at, left + 3, .number(c.count), grey)
                // A bar made of letters: unlike Excel's own bars it shows in every app and preview.
                let steps = max(1, Int((Double(c.amount) / Double(max(most, 1)) * 21).rounded()))
                s.set(at, left + 4, .formula("REPT(\"▬\",MAX(1,ROUND(\(here)/MAX(\(all))*21,0)))", .text(String(repeating: "▬", count: steps))),
                      row.with { $0.size = 9; $0.indent = 2; $0.color = branded ? P.ink : 0x808080 })
                at += 1
            }
            at += 1
        }
        block(r.stepsTitle, ["My spending"])
        for step in r.steps { line(step.name); amount(1, step.amount, strong); at += 1 }
        at += 1
        if !r.tags.isEmpty {
            block("Tags", ["My spending", "All money out", "Entries"])
            for t in r.tags { line(t.name); amount(1, t.mine, strong); amount(2, t.all, grey); s.set(at, left + 3, .number(t.count), grey); at += 1 }
        }
        return s
    }
}
