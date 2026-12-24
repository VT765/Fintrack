import SwiftUI

// The PDF: A4 pages drawn by SwiftUI, in the look of the app or plain. The export screen shows
// the same pages in small. Every part has a fixed height, so it is known beforehand what fits.

/// `Palette.Paper` as colours.
enum Paper {
    static let ink = Color(hex: Palette.Paper.ink), grey = Color(hex: Palette.Paper.grey), quiet = Color(hex: Palette.Paper.quiet)
    static let line = Color(hex: Palette.Paper.line), tile = Color(hex: Palette.Paper.tile)
    static let green = Color(hex: Palette.Paper.green), orange = Color(hex: Palette.Paper.orange)
    static let size = CGSize(width: 595, height: 842)
    static let margin: CGFloat = 40
}

/// The design of a report: with the logo, black header and serif of the app, or a plain document.
struct ReportLook {
    var branded: Bool
    func title(_ size: CGFloat) -> Font { .system(size: size, weight: .bold, design: branded ? .serif : .default) }
}

// MARK: - What goes on which page

struct ReportPlan {
    enum Table { case accounts, dues }
    /// A table, or as much of it as fits on a page.
    struct Slice { var table: Table, rows: Range<Int>, isStart: Bool, isEnd: Bool }
    struct Page {
        var hasSummary = false
        var slices: [Slice] = []
        var entries: Range<Int>?
    }

    var pages: [Page] = []

    // Heights in points. The views below use the same numbers.
    static let footer: CGFloat = 44, gap: CGFloat = 24, top: CGFloat = 28
    static let tableHead: CGFloat = 19, tableRow: CGFloat = 20, tableNote: CGFloat = 14
    static let entryRow: CGFloat = 27.7
    /// Room for the header line above the entries and the total below them.
    static let entryFrame: CGFloat = 66
    /// Their heading, when they share a page with a table.
    static let entryTitle: CGFloat = 16
    static func head(first: Bool, branded: Bool) -> CGFloat { first ? (branded ? 182 : 88) : 50 }

    init(_ r: ExportReport, branded: Bool) {
        func room(first: Bool) -> CGFloat { Paper.size.height - Self.footer - Self.head(first: first, branded: branded) }
        var page = Page(), left = room(first: true) - Self.top + Self.gap
        func next() { pages.append(page); page = Page(); left = room(first: false) }

        if r.options.summary {
            page.hasSummary = true
            left -= SummaryBlock.height(r, branded: branded) + Self.gap
        }
        let tables = (r.accounts.isEmpty ? [] : [(Table.accounts, r.accounts.count)]) + (r.dues.isEmpty ? [] : [(Table.dues, r.dues.count)])
        for (table, count) in tables {
            var start = 0
            // Under the rows comes the total, and under the accounts sometimes a note.
            let frame = Self.gap + Self.tableHead + Self.tableRow + (table == .accounts && r.accountsNote != nil ? Self.tableNote : 0)
            while start < count {
                let space = left - frame
                let fits = max(0, Int(space / Self.tableRow))
                if count - start <= fits {
                    page.slices.append(Slice(table: table, rows: start..<count, isStart: start == 0, isEnd: true))
                    left -= frame + CGFloat(count - start) * Self.tableRow
                    start = count
                } else {
                    // Not worth starting a table for one or two rows; at least one row goes with the total.
                    if fits >= 3 {
                        let end = min(start + fits, count - 1)
                        page.slices.append(Slice(table: table, rows: start..<end, isStart: start == 0, isEnd: false))
                        start = end
                    }
                    next()
                }
            }
        }

        // The summary keeps its page to itself. Under a table the entries go on, if a few of them fit.
        var start = 0
        while start < r.rows.count {
            let isShared = !page.slices.isEmpty
            let space = isShared ? left - Self.gap - Self.entryTitle : room(first: pages.isEmpty)
            let fits = Int((space - Self.entryFrame) / Self.entryRow)
            if !page.hasSummary, fits >= (isShared ? 5 : 1) {
                page.entries = start..<min(start + fits, r.rows.count)
                start += fits
            }
            next()
        }
    }
}

struct ReportPage: View {
    let report: ExportReport
    let look: ReportLook
    let plan: ReportPlan
    let number: Int

    var body: some View {
        let page = plan.pages[number]
        VStack(spacing: 0) {
            header(page)
            VStack(alignment: .leading, spacing: 0) {
                if page.hasSummary { SummaryBlock(report: report, look: look) }
                ForEach(Array(page.slices.enumerated()), id: \.offset) { i, slice in
                    ReportTable(report: report, look: look, slice: slice).padding(.top, i > 0 || page.hasSummary ? ReportPlan.gap : 0)
                }
                if let rows = page.entries {
                    if !page.slices.isEmpty {
                        Heading(look: look, text: "Entries").frame(height: ReportPlan.entryTitle, alignment: .top).padding(.top, ReportPlan.gap)
                    }
                    EntryRows(report: report, look: look, rows: rows)
                }
            }
            .padding(.horizontal, Paper.margin)
            .padding(.top, page.entries == nil || !page.slices.isEmpty ? (number == 0 ? ReportPlan.top : ReportPlan.gap) : 16)
            Spacer(minLength: 0)
            footer
        }
        .foregroundStyle(Paper.ink)
        .frame(width: Paper.size.width, height: Paper.size.height)
        .background(.white)
        .environment(\.colorScheme, .light)
        .dynamicTypeSize(.large)
    }

    @ViewBuilder private func header(_ page: ReportPlan.Page) -> some View {
        if number == 0 {
            if look.branded { ReportBand(report: report) } else {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Expense report: \(report.span.title)").font(look.title(20)).lineLimit(1).minimumScaleFactor(0.6)
                    Text("\(report.span.range)  ·  \(report.countText)").font(.system(size: 10)).foregroundStyle(Paper.grey)
                }
                .padding(.horizontal, Paper.margin).padding(.top, 40)
                .frame(maxWidth: .infinity, alignment: .topLeading).frame(height: ReportPlan.head(first: true, branded: false), alignment: .top)
            }
        } else {
            let name = page.slices.isEmpty ? "Entries" : "Accounts and dues"
            HStack {
                Text(look.branded ? name.lowercased() : name).font(look.title(look.branded ? 17 : 14))
                Spacer()
                if look.branded {
                    Text(report.span.title.uppercased()).font(.system(size: 7.5, weight: .semibold)).tracking(1.2).foregroundStyle(Theme.textSecondary)
                }
            }
            .foregroundStyle(look.branded ? .white : Paper.ink)
            .padding(.horizontal, Paper.margin)
            .frame(height: ReportPlan.head(first: false, branded: look.branded), alignment: look.branded ? .center : .bottom)
            .background(look.branded ? Theme.background : .white)
        }
    }

    private var footer: some View {
        VStack(spacing: 9) {
            Hairline()
            HStack(spacing: 8) {
                let exported = "Exported \(ExportText.day(report.exported, year: true, short: false))"
                if look.branded {
                    Wordmark(size: 7.5, color: Paper.ink, rupeeColor: Paper.ink)
                    Text("Every rupee, on track.")
                } else { Text(exported) }
                Spacer()
                if look.branded { Text(exported); Text("·") }
                Text("Page \(number + 1) of \(plan.pages.count)")
            }
            .font(.system(size: 7.5)).foregroundStyle(Paper.grey)
        }
        .padding(.horizontal, Paper.margin)
        .frame(height: ReportPlan.footer, alignment: .top)
    }
}

// MARK: - Small parts

/// "₹1,20,500", or a dash for nothing.
private func amount(_ p: Paise) -> String { p == 0 ? "–" : Money.format(p) }

private struct Hairline: View {
    var strong = false
    var body: some View { (strong ? Paper.ink : Paper.line).frame(height: strong ? 1 : 0.5) }
}

private struct Heading: View {
    let look: ReportLook, text: String
    var body: some View {
        if look.branded { Text(text.uppercased()).font(.system(size: 7.5, weight: .semibold)).tracking(1.2).foregroundStyle(Paper.grey) }
        else { Text(text).font(.system(size: 11, weight: .bold)) }
    }
}

/// The logo as files carry it: the coin and the wordmark, in white.
struct BrandMark: View {
    var size: CGFloat = 34
    var body: some View {
        HStack(spacing: size * 0.26) {
            Coin(angle: 34).frame(width: size, height: size)
            Wordmark(size: size * 0.44, color: .white, rupeeColor: .white)
        }
    }
}

/// The two rosettes of `Engraving`, already drawn: a page has no time to wait for a pen.
struct PrintedRosette: View {
    var opacity = 0.42, lineWidth: CGFloat = 0.5
    var body: some View {
        GeometryReader { g in
            ZStack {
                Rosette(lobes: 41, turns: 5, depth: 0.36).stroke(.white.opacity(opacity), lineWidth: lineWidth)
                Rosette(lobes: 23, turns: 4, depth: 0.5).stroke(.white.opacity(opacity), lineWidth: lineWidth).padding(g.size.width * 0.2)
            }
        }
    }
}

/// The black header of the first page.
private struct ReportBand: View {
    let report: ExportReport
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            BrandMark().padding(.leading, -3)
            Spacer()
            Text(report.span.heading).font(.system(size: 38, weight: .bold, design: .serif)).foregroundStyle(.white)
                .lineLimit(1).minimumScaleFactor(0.5).frame(maxWidth: 400, alignment: .leading)
            Text("\(report.span.range)  ·  \(report.countText)").font(.system(size: 9.5)).foregroundStyle(Theme.textSecondary).padding(.top, 5)
        }
        .padding(.horizontal, Paper.margin).padding(.top, 30).padding(.bottom, 24)
        .frame(width: Paper.size.width, height: ReportPlan.head(first: true, branded: true), alignment: .leading)
        .background(Theme.background)
        .overlay(alignment: .trailing) { PrintedRosette().frame(width: 270, height: 270).offset(x: 78) }
        .clipped()
    }
}

// MARK: - Summary

private struct SummaryBlock: View {
    let report: ExportReport, look: ReportLook

    private static let line: CGFloat = 19, listHead: CGFloat = 19
    private static func figures(_ branded: Bool) -> CGFloat { branded ? 98 : 80 }
    private static let sideGap: CGFloat = 22

    /// The eight largest categories; the others are one line.
    private static func ranks(_ r: ExportReport) -> [ExportReport.Slice] {
        guard r.categories.count > 9 else { return r.categories }
        let rest = r.categories[8...]
        return r.categories[..<8] + [.init(name: "\(rest.count) more", amount: rest.reduce(0) { $0 + $1.amount }, count: 0)]
    }
    private static func tagLines(_ r: ExportReport) -> Int { min(r.tags.count, max(3, 10 - r.steps.count)) }
    private static func steps(_ r: ExportReport) -> ArraySlice<ExportReport.Step> { r.steps.suffix(15) }

    static func height(_ r: ExportReport, branded: Bool) -> CGFloat {
        let left = listHead + CGFloat(ranks(r).count) * line
        var right = listHead + CGFloat(steps(r).count) * line
        if !r.tags.isEmpty { right += sideGap + listHead + CGFloat(tagLines(r) + (tagLines(r) < r.tags.count ? 1 : 0)) * line }
        return figures(branded) + ReportPlan.gap + max(left, right)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: ReportPlan.gap) {
            HStack(alignment: .top, spacing: 28) {
                moneyOut.frame(width: 330, alignment: .leading)
                moneyIn
            }
            .frame(height: Self.figures(look.branded), alignment: .top)
            HStack(alignment: .top, spacing: 28) {
                categories.frame(width: 330)
                VStack(alignment: .leading, spacing: Self.sideGap) {
                    steps
                    if !report.tags.isEmpty { tags }
                }
            }
        }
        .frame(height: Self.height(report, branded: look.branded), alignment: .top)
    }

    private func big(_ title: String, _ p: Paise, _ color: Color = Paper.ink) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Heading(look: look, text: title)
            Text(Money.format(p)).font(look.title(30)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.5)
        }
    }

    private func figure(_ p: Paise, _ name: String, _ dot: Color? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                if let dot, look.branded { Circle().fill(dot).frame(width: 5, height: 5) }
                Text(Money.format(p)).font(.system(size: 11, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            Text(name).font(.system(size: 8.5)).foregroundStyle(Paper.grey)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var moneyOut: some View {
        VStack(alignment: .leading, spacing: 10) {
            big("Money out", report.moneyOut)
            if look.branded { bar }
            HStack(alignment: .top, spacing: 0) {
                figure(report.mine, "My spending", Paper.ink)
                figure(report.treat, "My treats", Paper.quiet)
                figure(report.back, "To get back", Paper.green)
            }
        }
    }

    private var bar: some View {
        let parts = [(report.mine, Paper.ink), (report.treat, Paper.quiet), (report.back, Paper.green)].filter { $0.0 > 0 }
        let all = CGFloat(max(parts.reduce(0) { $0 + $1.0 }, 1))
        return GeometryReader { g in
            let room = g.size.width - 2 * CGFloat(max(parts.count - 1, 0))
            HStack(spacing: 2) {
                ForEach(Array(parts.enumerated()), id: \.offset) { _, p in p.1.frame(width: max(2, room * CGFloat(p.0) / all)) }
            }
        }
        .frame(height: 7).background(Paper.tile).clipped()
    }

    @ViewBuilder private var moneyIn: some View {
        let color = look.branded ? Paper.green : Paper.ink
        if report.options.income {
            VStack(alignment: .leading, spacing: look.branded ? 27 : 10) {
                big("Money in", report.income + report.received, color)
                HStack(alignment: .top, spacing: 0) {
                    figure(report.income, "Income")
                    figure(report.received, "Received back")
                }
            }
        } else {
            big("Received back", report.received, color)
        }
    }

    private func list<Rows: View, Extra: View>(_ title: String, @ViewBuilder rows: () -> Rows, @ViewBuilder extra: () -> Extra = { EmptyView() }) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack { Heading(look: look, text: title); Spacer(minLength: 0); extra() }.frame(height: 12)
            Hairline(strong: true).padding(.top, 3).padding(.bottom, 3)
            rows()
        }
        .font(.system(size: 8.5)).lineLimit(1)
    }

    private var categories: some View {
        let ranks = Self.ranks(report), most = CGFloat(max(ranks.map(\.amount).max() ?? 1, 1))
        return list("Where my money went") {
            ForEach(Array(ranks.enumerated()), id: \.offset) { i, r in
                HStack(spacing: 8) {
                    Text(r.name).frame(width: 96, alignment: .leading)
                    GeometryReader { g in
                        (look.branded && i < 8 ? Paper.ink : Paper.quiet).frame(width: max(2, g.size.width * CGFloat(r.amount) / most), height: 5)
                            .frame(maxHeight: .infinity)
                    }
                    Text(Money.format(r.amount)).fontWeight(.semibold).frame(width: 58, alignment: .trailing).minimumScaleFactor(0.7)
                    Text((Double(r.amount) / Double(max(report.mine, 1))).formatted(.percent.precision(.fractionLength(0)))).foregroundStyle(Paper.grey).frame(width: 26, alignment: .trailing)
                }
                .frame(height: Self.line)
            }
        }
    }

    private var steps: some View {
        list(report.stepsTitle) {
            ForEach(Array(Self.steps(report).enumerated()), id: \.offset) { _, w in
                HStack { Text(w.name); Spacer(); Text(amount(w.amount)).fontWeight(.semibold) }.frame(height: Self.line)
            }
        }
    }

    private var tags: some View {
        let shown = Self.tagLines(report)
        return list("Tags") {
            ForEach(report.tags.prefix(shown), id: \.name) { t in
                HStack(spacing: 8) {
                    Text(t.name)
                    Spacer(minLength: 0)
                    Text(amount(t.all)).foregroundStyle(Paper.grey).fixedSize()
                    Text(amount(t.mine)).fontWeight(.semibold).fixedSize().frame(minWidth: 44, alignment: .trailing)
                }
                .frame(height: Self.line)
            }
            if shown < report.tags.count { Text("and \(report.tags.count - shown) more").foregroundStyle(Paper.grey).frame(height: Self.line) }
        } extra: {
            Text("All  /  mine").font(.system(size: 7.5)).foregroundStyle(Paper.grey)
        }
    }
}

// MARK: - Accounts and dues

private struct ReportTable: View {
    let report: ExportReport, look: ReportLook, slice: ReportPlan.Slice

    private var isAccounts: Bool { slice.table == .accounts }

    private var columns: [String] {
        isAccounts ? ["Opening", "Money in", "Money out", "Moved in", "Moved out", "Closing"]
            // "Closed" only when something was written off.
            : ["Before", "I paid", "Paid back"] + (hasClosed ? ["Closed"] : []) + ["Owes me"]
    }
    private var hasClosed: Bool { report.dues.contains { $0.closed != 0 } }
    private var rows: [(name: String, values: [Paise])] {
        isAccounts ? report.accounts.map { ($0.name, [$0.opening, $0.cameIn, $0.wentOut, $0.movedIn, $0.movedOut, $0.closing]) }
            : report.dues.map { ($0.name, [$0.before, $0.paid, $0.returned] + (hasClosed ? [$0.closed] : []) + [$0.now]) }
    }

    var body: some View {
        let rows = rows
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                Heading(look: look, text: (isAccounts ? "Accounts" : "Dues") + (slice.isStart ? "" : ", continued")).lineLimit(1).fixedSize().frame(width: 110, alignment: .leading)
                ForEach(columns, id: \.self) { Text($0).font(.system(size: 8)).foregroundStyle(Paper.grey).frame(maxWidth: .infinity, alignment: .trailing) }
            }
            .frame(height: ReportPlan.tableHead - 6, alignment: .top)
            Hairline(strong: true).padding(.bottom, 5)
            ForEach(slice.rows, id: \.self) { i in
                line(rows[i].name, rows[i].values, isTotal: false)
                Hairline()
            }
            if slice.isEnd {
                line("Total", columns.indices.map { c in rows.reduce(0) { $0 + $1.values[c] } }, isTotal: true)
                if isAccounts, let note = report.accountsNote {
                    Text(note).font(.system(size: 7.5)).foregroundStyle(Paper.grey).frame(maxWidth: .infinity, alignment: .leading).frame(height: ReportPlan.tableNote)
                }
            }
        }
        .lineLimit(1)
    }

    private func line(_ name: String, _ values: [Paise], isTotal: Bool) -> some View {
        HStack(spacing: 0) {
            Text(name).minimumScaleFactor(0.8).frame(width: 106, alignment: .leading).padding(.trailing, 4)
            ForEach(Array(values.enumerated()), id: \.offset) { i, p in
                Text(amount(p)).fontWeight(isTotal || i == values.count - 1 ? .bold : .regular).minimumScaleFactor(0.7)
                    .foregroundStyle(p == 0 ? Paper.quiet : p < 0 && look.branded ? Paper.orange : Paper.ink)
                    .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .font(.system(size: 8.5, weight: isTotal ? .bold : .regular))
        .frame(height: ReportPlan.tableRow - 0.5)
    }
}

// MARK: - Entries

private struct EntryRows: View {
    let report: ExportReport, look: ReportLook, rows: Range<Int>

    /// With entries from more than one year, dates say which.
    private var hasYears: Bool {
        guard let a = report.rows.first?.date, let b = report.rows.last?.date else { return false }
        return !Calendar.current.isDate(a, equalTo: b, toGranularity: .year)
    }

    var body: some View {
        VStack(spacing: 0) {
            line(Text("Date"), Text("Details"), Text("Paid for"), Text("Amount"), Text("My spending"))
                .font(.system(size: 8, weight: .semibold)).foregroundStyle(Paper.grey).frame(height: 18, alignment: .top)
            Hairline(strong: true)
            ForEach(rows, id: \.self) { i in
                row(report.rows[i], isNewDay: i == rows.lowerBound || !Calendar.current.isDate(report.rows[i - 1].date, inSameDayAs: report.rows[i].date))
                Hairline()
            }
            if rows.upperBound == report.rows.count {
                line(Text("Total"), Text(report.countText), Text(""), Text("\(Money.format(report.moneyOut)) out"), Text(Money.format(report.mine)))
                    .font(.system(size: 9, weight: .bold)).frame(height: 28)
            }
        }
    }

    private func line(_ date: some View, _ details: some View, _ people: some View, _ amount: some View, _ mine: some View) -> some View {
        HStack(spacing: 0) {
            date.frame(width: hasYears ? 66 : 54, alignment: .leading)
            details.frame(maxWidth: .infinity, alignment: .leading)
            if report.options.people { people.frame(width: 124, alignment: .leading).padding(.leading, 8) }
            amount.frame(width: 78, alignment: .trailing)
            mine.frame(width: 72, alignment: .trailing)
        }
        .lineLimit(1).minimumScaleFactor(0.6)
    }

    private func row(_ e: ExportReport.Row, isNewDay: Bool) -> some View {
        let kind = e.sub.isEmpty ? e.category : e.sub, comesIn = e.kind == .credit
        let place = e.toAccount.isEmpty ? e.account : "\(e.account) → \(e.toAccount)"
        let title = !e.note.isEmpty ? e.note : !kind.isEmpty ? kind : e.type
        let under = (e.note.isEmpty ? [] : [kind]) + [place] + e.tags.map { "#" + $0 }
        return line(
            Text(isNewDay ? ExportText.day(e.date, year: hasYears) : "").foregroundStyle(Paper.grey),
            VStack(alignment: .leading, spacing: 1.5) {
                Text(title.replacingOccurrences(of: "\n", with: " ")).fontWeight(.semibold).minimumScaleFactor(1)
                Text(under.filter { !$0.isEmpty }.joined(separator: "  ·  ")).font(.system(size: 7.5)).foregroundStyle(Paper.grey).minimumScaleFactor(1)
            }.padding(.trailing, 6),
            Text(who(e)).font(.system(size: 8)).foregroundStyle(Paper.grey).lineLimit(2).minimumScaleFactor(0.9),
            Text((comesIn ? "+" : "") + Money.format(e.amount)).fontWeight(.semibold)
                .foregroundStyle(e.kind == .transfer || e.kind == .writeOff ? Paper.grey : comesIn && look.branded ? Paper.green : Paper.ink),
            Text(amount(e.mine)).foregroundStyle(e.mine == 0 ? Paper.quiet : Paper.ink))
            .font(.system(size: 9)).frame(height: ReportPlan.entryRow - 0.5)
    }

    private func who(_ e: ExportReport.Row) -> String {
        switch e.kind {
        case .transfer: "Moved"
        case .writeOff: "\(e.people) · closed"
        case .credit: e.received > 0 ? "From \(e.people)" : "Income"
        case .debit: e.treat == e.amount ? "\(e.people) · my treat" : e.people
        }
    }
}
