import SwiftUI
import SwiftData

/// Settings → Export entries: choose a format, a period and what goes in, see the file, share it.
struct ExportScreen: View {
    // Without a filter: SwiftUI can't tell that two filters are the same, so a navigation stack
    // that compares this page with itself would draw it over and over without end.
    @Query private var entries: [Entry]
    @Query(sort: \Account.sortOrder) private var accounts: [Account]
    @Query private var categories: [Category]
    @Query private var people: [Person]
    @Query private var groups: [PeopleGroup]
    @Query private var tags: [Tag]

    @AppStorage("exportDesign") private var branded = true
    @AppStorage("privacyMode") private var privacy = false
    @Environment(ToastCenter.self) private var toasts

    @State private var format: ExportFormat = .excel
    @State private var period: ExportPeriod = .lastMonth
    /// Set when the page appears; a default of "now" would make copies differ in the same way.
    @State private var customRange = Date.distantPast...Date.distantPast
    @State private var showCustom = false
    @State private var options = ExportOptions()
    @State private var source: ExportSource?
    @State private var report: ExportReport?
    @State private var making = false
    @State private var file: URL?

    var body: some View {
        PageList {
            SegmentSwitch(options: ExportFormat.allCases, selection: $format, symbol: { $0.symbol }) { $0.title }
                .bareRow(bottom: 12)
            if let report {
                ExportPreview(report: report, format: format, branded: branded).bareRow(bottom: 2)
            }
            Section {
                ChipSlider(options: ExportPeriod.allCases, selection: period, title: chip) { p in
                    period = p
                    if p == .custom { showCustom = true }
                }
                .bareRow()
            } header: {
                BoxHeading(title: "Period", trailing: report?.span.range)
            }
            Section {
                if format != .csv {
                    toggle("Summary", "Totals, categories, \(report?.stepsName ?? "weeks") and tags", $options.summary)
                    toggle("People and dues", "Who you paid for, and who owes you", $options.people)
                }
                toggle("Income and balances", "Turn off for a file you share", $options.income)
            } header: {
                BoxHeading(title: "What's inside")
            } footer: {
                Footnote(format == .csv ? "CSV is one plain table with every entry. It has no logo or colours." : "Your entries are always in.")
            }
        }
        .navigationTitle("export")
        .navigationBarTitleDisplayMode(.inline)
        .actionBar {
            MainButton(title: making ? "Making the file…" : "Export \(format.title)", detail: report?.countText ?? "") { make() }
                .disabled(making || report?.rows.isEmpty != false)
        }
        .onAppear(perform: start)
        .onChange(of: period) { build() }
        .onChange(of: customRange) { build() }
        .onChange(of: options) { build() }
        .onChange(of: format) { build() }
        .sheet(isPresented: $showCustom) {
            CustomRangeSheet(range: $customRange).presentationDetents([.medium])
        }
        .sheet(item: $file) { ShareSheet(items: [$0]) }
    }

    private func toggle(_ title: String, _ detail: String, _ on: Binding<Bool>) -> some View {
        Toggle(isOn: on) {
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                Text(detail).font(.caption).foregroundStyle(Theme.textSecondary)
            }
        }
    }

    private func chip(_ p: ExportPeriod) -> String {
        switch p {
        case .lastMonth, .thisMonth: ExportText.month(span(p).interval.start, year: false)
        case .financialYear: span(p).title
        case .all: "All"
        case .custom: "Custom"
        }
    }

    private func span(_ p: ExportPeriod) -> ExportSpan { p.span(first: source?.items.map(\.entry.date).min(), custom: customRange) }

    private func start() {
        guard source == nil else { return }
        customRange = (Calendar.current.date(byAdding: .month, value: -3, to: .now) ?? .now)...Date.now
        // A file is easy to pass on, so it starts out as private as the app is.
        if privacy { options.income = false }
        let group = Dictionary(groups.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a })
        source = ExportSource(
            items: entries.filter { $0.deletedAt == nil }.map { .init(entry: $0.ledger, note: $0.note, createdAt: $0.createdAt) },
            accounts: accounts.map { .init(id: $0.id, name: $0.name, kind: $0.kind.title, opening: $0.openingBalance, isArchived: $0.archivedAt != nil, isReal: $0.kind != .unassigned) },
            categories: Dictionary(categories.map { ($0.id, .init(name: $0.name, parentId: $0.parentId)) }, uniquingKeysWith: { a, _ in a }),
            people: Dictionary(people.map { ($0.id, .init(name: $0.name, group: $0.groupId.flatMap { group[$0] } ?? "")) }, uniquingKeysWith: { a, _ in a }),
            tags: Dictionary(tags.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a }))
        build()
        // In the first month there is no last month yet.
        if report?.rows.isEmpty == true { period = .thisMonth }
    }

    private func build() {
        guard let source else { return }
        var wanted = options
        // The CSV is always the whole table; these two switches aren't shown for it.
        if format == .csv { wanted.summary = false; wanted.people = true }
        let time = span(period)
        guard report?.span != time || report?.options != wanted else { return }
        let new = ExportReport(source, span: time, options: wanted)
        withAnimation(report == nil ? nil : Theme.Motion.fade) { report = new }
    }

    private func make() {
        guard let report, !making else { return }
        making = true
        Task {
            defer { making = false }
            do {
                file = try await ExportFile.make(format, report: report, branded: branded)
                Haptics.success()
            } catch {
                toasts.show("Export failed", symbol: "exclamationmark")
            }
        }
    }
}

// MARK: - Preview

/// The start of the file in small, with its name.
private struct ExportPreview: View {
    let report: ExportReport
    let format: ExportFormat
    let branded: Bool

    private static let height: CGFloat = 148

    var body: some View {
        let plan = format == .pdf ? ReportPlan(report, branded: branded) : nil
        VStack(spacing: 0) {
            Group {
                if report.rows.isEmpty {
                    Text("Nothing in this period.").font(.subheadline).foregroundStyle(Theme.textSecondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    GeometryReader { g in picture(plan, width: g.size.width) }
                }
            }
            .frame(height: Self.height)
            .clipped()
            Theme.separator.frame(height: 1)
            HStack {
                Text("\(report.fileName).\(format.fileExtension)").font(.footnote.weight(.semibold)).lineLimit(1).truncationMode(.middle)
                Spacer()
                Text(size(plan)).font(.footnote).foregroundStyle(Theme.textSecondary).fixedSize()
            }
            .padding(.horizontal, 14)
            .frame(height: 42)
            .fitsBox()
        }
        .background(Theme.surface)
        .overlay(Rectangle().strokeBorder(Theme.separator))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("File: \(report.fileName), \(format.title), \(size(plan))")
    }

    private func size(_ plan: ReportPlan?) -> String {
        func count(_ n: Int, _ one: String) -> String { n == 1 ? "1 \(one)" : "\(n) \(one)s" }
        return switch format {
        case .excel: count(ExportWorkbook.sheetNames(report.options).count, "sheet")
        case .pdf: count(plan?.pages.count ?? 0, "page")
        case .csv: "1 table"
        }
    }

    @ViewBuilder private func picture(_ plan: ReportPlan?, width: CGFloat) -> some View {
        switch format {
        case .excel:
            SheetPicture(report: report, branded: branded)
                .shrunk(from: SheetPicture.size, toWidth: width - 48, height: Self.height)
                .padding(.top, 16).frame(maxWidth: .infinity)
        case .pdf:
            if let plan {
                HStack(alignment: .top, spacing: 14) {
                    ForEach(0..<min(2, plan.pages.count), id: \.self) { i in
                        ReportPage(report: report, look: ReportLook(branded: branded), plan: plan, number: i)
                            .shrunk(from: Paper.size, toWidth: 156, height: Self.height)
                    }
                }
                .padding(.top, 16).frame(maxWidth: .infinity)
            }
        case .csv:
            CSVPicture(report: report).padding(.horizontal, 20).padding(.vertical, 16)
        }
    }
}

private extension View {
    /// Laid out at `size`, drawn smaller, cut off at `height`.
    func shrunk(from size: CGSize, toWidth width: CGFloat, height: CGFloat) -> some View {
        frame(width: size.width, height: size.height)
            .scaleEffect(width / size.width, anchor: .topLeading)
            .frame(width: width, height: height, alignment: .topLeading)
            .clipped()
    }
}

private struct CSVPicture: View {
    let report: ExportReport
    var body: some View {
        // The first lines of the real file, without the mark at its start.
        let lines = String(decoding: ExportCSV.data(report).prefix(3000), as: UTF8.self).dropFirst().split(whereSeparator: \.isNewline).prefix(9)
        VStack(alignment: .leading, spacing: 7) {
            ForEach(Array(lines.enumerated()), id: \.offset) { i, l in
                Text(l).fontWeight(i == 0 ? .bold : .regular).foregroundStyle(i == 0 ? Theme.textPrimary : Theme.textSecondary)
            }
        }
        .font(.system(size: 11, design: .monospaced)).lineLimit(1)
        .fixedSize(horizontal: true, vertical: false)
        .frame(maxWidth: 0, alignment: .leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .mask(alignment: .leading) {
            LinearGradient(stops: [.init(color: .black, location: 0.75), .init(color: .clear, location: 1)], startPoint: .leading, endPoint: .trailing)
        }
    }
}

/// The first sheet as a spreadsheet app shows it, with the sheet names under it.
private struct SheetPicture: View {
    static let size = CGSize(width: 560, height: 370)
    let report: ExportReport
    let branded: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if branded { band } else {
                Text(report.options.summary ? "Expense report: \(report.span.title)" : "Entries").font(.system(size: 17, weight: .bold)).lineLimit(1)
                    .padding(.horizontal, 22).padding(.top, 18).padding(.bottom, report.options.summary ? 0 : 12)
            }
            if report.options.summary { summary } else { entries }
            Spacer(minLength: 0)
        }
        .foregroundStyle(Paper.ink)
        .frame(width: Self.size.width, height: Self.size.height, alignment: .top)
        .background(.white)
        .environment(\.colorScheme, .light)
        .dynamicTypeSize(.large)
    }

    private var band: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 0) {
                if report.options.summary { BrandMark(size: 26).padding(.leading, -2).padding(.bottom, 14) }
                Text(report.options.summary ? report.span.heading : "entries").font(.system(size: 25, weight: .bold, design: .serif)).lineLimit(1).minimumScaleFactor(0.6)
                if report.options.summary {
                    Text("\(report.span.range)  ·  \(report.countText)").font(.system(size: 9)).foregroundStyle(Theme.textSecondary).padding(.top, 2)
                }
            }
            Spacer()
            if report.options.summary { PrintedRosette(opacity: 0.5, lineWidth: 0.6).frame(width: 96, height: 96) }
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 22).padding(.vertical, 12)
        .background(Theme.background)
    }

    private var summary: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 0) {
                ForEach([("Money out", report.moneyOut), ("My spending", report.mine), ("My treats", report.treat), ("To get back", report.back)], id: \.0) { title, p in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(branded ? title.uppercased() : title).font(.system(size: 8, weight: .semibold)).foregroundStyle(Paper.grey)
                        Text(Money.format(p)).font(.system(size: 16, weight: .bold)).lineLimit(1).minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.vertical, 14)
            Paper.ink.frame(height: branded ? 2 : 1)
            let most = Double(max(report.categories.first?.amount ?? 1, 1))
            ForEach(report.categories.prefix(9), id: \.name) { c in
                HStack(spacing: 0) {
                    Text(c.name).frame(width: 130, alignment: .leading)
                    Text(Money.format(c.amount)).fontWeight(.semibold).frame(width: 80, alignment: .trailing)
                    Text((Double(c.amount) / Double(max(report.mine, 1))).formatted(.percent.precision(.fractionLength(0)))).foregroundStyle(Paper.grey).frame(width: 60, alignment: .trailing)
                    (branded ? Paper.ink : Paper.quiet).frame(width: max(2, CGFloat(Double(c.amount) / most) * 200), height: 3).padding(.leading, 30)
                    Spacer(minLength: 0)
                }
                .font(.system(size: 10)).lineLimit(1).frame(height: 20)
                Paper.line.frame(height: 1)
            }
        }
        .padding(.horizontal, 22)
    }

    private var entries: some View {
        VStack(spacing: 0) {
            line("Date", "Type", "Category", "Note", "Account", "Amount").fontWeight(.bold)
                .foregroundStyle(branded ? .white : Paper.ink).background(branded ? Paper.ink : .white)
            Paper.ink.frame(height: 1)
            ForEach(Array(report.rows.prefix(14).enumerated()), id: \.offset) { _, e in
                line(ExportText.day(e.date, year: true), e.type, e.category, e.note, e.account, Money.format(e.amount))
                Paper.line.frame(height: 1)
            }
        }
    }

    private func line(_ a: String, _ b: String, _ c: String, _ d: String, _ e: String, _ f: String) -> some View {
        HStack(spacing: 8) {
            Text(a).frame(width: 66, alignment: .leading)
            Text(b).frame(width: 52, alignment: .leading)
            Text(c).frame(width: 104, alignment: .leading)
            Text(d).frame(maxWidth: .infinity, alignment: .leading)
            Text(e).frame(width: 76, alignment: .leading)
            Text(f).frame(width: 62, alignment: .trailing)
        }
        .font(.system(size: 10)).lineLimit(1).padding(.horizontal, 22).frame(height: 20)
    }
}
