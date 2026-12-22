import SwiftUI
import SwiftData
import Charts

/// What the charts count: only my own share, or every rupee that left my accounts.
enum InsightScope: String, CaseIterable, Identifiable {
    case mine, all
    var id: Self { self }
    var title: String { self == .mine ? "My spending" : "All money out" }
}

struct InsightsScreen: View {
    @Query(filter: #Predicate<Entry> { $0.deletedAt == nil }) private var entries: [Entry]
    @Query private var categories: [Category]
    @Query(sort: \Person.name) private var people: [Person]
    @Query(sort: \Tag.name) private var tags: [Tag]
    @Query(sort: \TagGroup.sortOrder) private var tagGroups: [TagGroup]

    @State private var period: Period = .month
    @State private var scope: InsightScope = .mine
    @State private var customRange: ClosedRange<Date> = Calendar.current.date(byAdding: .month, value: -3, to: .now)!...Date.now
    @State private var showCustom = false
    @AppStorage("privacyMode") private var privacy = false

    private static let uncategorised = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    private static let writtenOff = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

    var body: some View {
        let all = entries.ledger
        let ranged = Ledger.inRange(all, period.interval(custom: customRange))

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    ChipSlider(options: [Period.week, .month, .quarter, .year, .custom], selection: period) { p in
                        p == .custom && period == .custom ? rangeLabel : p.title
                    } onSelect: { p in
                        period = p
                        if p == .custom { showCustom = true }
                    }
                    SegmentSwitch(options: InsightScope.allCases, selection: $scope) { $0.title }

                    totalsCard(ranged).arrives(0)
                    CategoryBreakdown(title: scope == .mine ? "Where my money went" : "Where all money went",
                                      wholeTitle: scope.title, slices: makeSlices(ranged)).arrives(1)
                    TrendCard(points: monthPoints(all)).arrives(2)
                    tagsCard(ranged).arrives(3)
                    peopleCard(ranged, all: all).arrives(4)
                    incomeCard(ranged).arrives(5)
                }
                .padding([.horizontal, .bottom], 16)
            }
            .background(Theme.background)
            .navigationTitle("insights")
            .animation(Theme.Motion.spring, value: period)
            .animation(Theme.Motion.spring, value: scope)
            .sheet(isPresented: $showCustom) {
                CustomRangeSheet(range: $customRange).presentationDetents([.medium])
            }
        }
    }

    private var rangeLabel: String {
        let f = Date.FormatStyle().day().month(.abbreviated)
        return "\(customRange.lowerBound.formatted(f)) – \(customRange.upperBound.formatted(f))"
    }

    private func makeSlices(_ ranged: [LedgerEntry]) -> [CategorySlice] {
        let byId = Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        func key(_ e: LedgerEntry) -> UUID {
            if e.kind == .writeOff { return Self.writtenOff }
            guard let id = e.categoryId, let c = byId[id] else { return Self.uncategorised }
            return c.parentId.flatMap { byId[$0]?.id } ?? c.id
        }
        let totals = scope == .mine ? Ledger.spending(ranged, by: key) : Ledger.moneyOut(ranged, by: key)
        return totals.map { id, amount in
            if id == Self.writtenOff {
                return CategorySlice(id: id, name: "Written off", icon: "checkmark.circle", tone: .neutral, amount: amount)
            }
            let c = byId[id]
            return CategorySlice(id: id, name: c?.name ?? "Uncategorised", icon: c?.icon ?? CategoryIcon.fallback,
                                 tone: .category(c?.colorHex ?? 0x8E8E93), amount: amount)
        }
        .sorted { $0.amount > $1.amount }
    }

    // MARK: Three totals

    private func totalsCard(_ ranged: [LedgerEntry]) -> some View {
        let mine = Ledger.mySpending(ranged)
        let others = Ledger.spentOnOthers(ranged)
        let back = Ledger.paidToGetBack(ranged)
        return Card(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                headline("Money out", Ledger.totalOut(ranged))
                SplitBar(parts: [.init(value: mine, tone: .main), .init(value: others, tone: .quiet), .init(value: back, tone: .credit)], height: 6)
                StatRow(stats: [.init(title: "My spending", value: mine, tone: .main),
                                .init(title: "My treats", value: others, tone: .quiet),
                                .init(title: "To get back", value: back, tone: .credit)])
                Text("Only “My spending” is your own cost. Treats are money you chose to spend on others; “to get back” is money others owe you for this period.")
                    .font(.caption).foregroundStyle(Theme.textSecondary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .overlay(alignment: .top) { Theme.separator.frame(height: 1) }
            }
        }
    }

    /// A card's big number and what it is.
    private func headline(_ title: String, _ value: Paise, color: Color = Theme.textPrimary, isPrivate: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).caps().foregroundStyle(Theme.textSecondary)
            AmountText(paise: value, size: 38, color: color, hero: true, isPrivate: isPrivate)
        }
        .padding(16)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    // MARK: Six months

    private func monthPoints(_ all: [LedgerEntry]) -> [MonthPoint] {
        let cal = Calendar.current
        return (0..<6).reversed().compactMap { back in
            guard let ref = cal.date(byAdding: .month, value: -back, to: .now),
                  let m = cal.dateInterval(of: .month, for: ref) else { return nil }
            let r = Ledger.inRange(all, m)
            return MonthPoint(id: m.start, spending: scope == .mine ? Ledger.mySpending(r) : Ledger.totalOut(r))
        }
    }

    // MARK: Tags

    private func tagsCard(_ ranged: [LedgerEntry]) -> some View {
        let totals = Ledger.byTag(ranged)
        let byGroup = Dictionary(grouping: tags.filter { totals[$0.id] != nil }) { $0.groupId }
        let groups = tagGroups.filter { byGroup[$0.id] != nil }
        let loose = tags.filter { t in totals[t.id] != nil && !tagGroups.contains { $0.id == t.groupId } }
        return Card {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: "By tag", trailing: totals.isEmpty ? nil : "total")
                if totals.isEmpty {
                    Text("Add #tags to entries (trips, events, projects) to see what each one cost in total and your own share of it.")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                } else {
                    ForEach(groups) { g in
                        tagGroup(g.name, symbol: g.symbol, tags: byGroup[g.id] ?? [], totals: totals)
                    }
                    if !loose.isEmpty { tagGroup("Other", symbol: "number", tags: loose, totals: totals) }
                }
            }
        }
    }

    private func tagGroup(_ name: String, symbol: String, tags: [Tag], totals: [UUID: Ledger.TagTotals]) -> some View {
        let sorted = tags.sorted { (totals[$0.id]?.moneyOut ?? 0) > (totals[$1.id]?.moneyOut ?? 0) }
        let largest = totals.values.map(\.moneyOut).max() ?? 0
        return VStack(alignment: .leading, spacing: 8) {
            Label(name, systemImage: symbol).font(.footnote.weight(.semibold)).foregroundStyle(Theme.textPrimary)
            ForEach(sorted) { t in
                let v = totals[t.id] ?? Ledger.TagTotals()
                NavigationLink {
                    HistoryList(title: "#\(t.name)", fixedTagId: t.id)
                } label: {
                    HStack(spacing: 12) {
                        SymbolBadge(symbol: "number", size: 34)
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text(t.name).font(.subheadline.weight(.medium)).lineLimit(1)
                                Text("\(v.count)").font(.caption2.weight(.semibold)).foregroundStyle(Theme.textSecondary)
                                Spacer(minLength: 8)
                                AmountText(paise: v.moneyOut, size: 15, weight: .bold)
                            }
                            RankBar(share: Double(v.moneyOut) / Double(max(largest, 1)), tone: .neutral)
                            if v.mine != v.moneyOut || v.income > 0 {
                                HStack(spacing: 10) {
                                    if v.mine != v.moneyOut { Text("My share \(Money.format(v.mine))").foregroundStyle(Theme.textSecondary) }
                                    if v.income > 0 { Text("Money in \(Money.text(v.income, hidden: privacy))").foregroundStyle(Theme.credit) }
                                }
                                .font(.caption2)
                            }
                        }
                        Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(Theme.textTertiary)
                    }
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                    .accessibilityElement(children: .combine)
                }
                .buttonStyle(.plain)
            }
        }
    }

    // MARK: People

    private func peopleCard(_ ranged: [LedgerEntry], all: [LedgerEntry]) -> some View {
        let rows: [(person: Person, paid: Paise, pending: Paise)] = people
            .map { ($0, Ledger.paidFor(person: $0.id, entries: ranged), Ledger.due(person: $0.id, entries: all)) }
            .filter { $0.1 > 0 }
            .sorted { $0.1 > $1.1 }
        return Card {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: "Paid for others", trailing: rows.isEmpty ? nil : "paid · still owed")
                if rows.isEmpty {
                    Text("Nothing paid for anyone else in this period.")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
                ForEach(rows.prefix(8), id: \.person.id) { r in
                    NavigationLink {
                        PersonDetail(person: r.person)
                    } label: {
                        HStack(spacing: 10) {
                            Avatar(name: r.person.name, kind: r.person.kind, size: 34)
                            Text(r.person.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 1) {
                                AmountText(paise: r.paid, size: 15, weight: .bold)
                                Text(r.pending > 0 ? "owes \(Money.format(r.pending))" : "settled")
                                    .font(.caption2).foregroundStyle(r.pending > 0 ? Theme.credit : Theme.textSecondary)
                            }
                            Image(systemName: "chevron.right").font(.caption2.weight(.semibold)).foregroundStyle(Theme.textTertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Income and money out

    /// What came in as a bar: how much of it went out, and how much stayed. When more
    /// went out, the bar is what went out, and the end of it is what wasn't covered.
    /// Privacy mode also takes away the parts of the bar, the colors and the wording:
    /// with money out visible, each of them would tell what came in.
    private func incomeCard(_ ranged: [LedgerEntry]) -> some View {
        let income = Ledger.income(ranged)
        let out = Ledger.totalOut(ranged)
        let net = income - out
        let saved = net >= 0
        return Card(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                if privacy {
                    headline("Left over", net, isPrivate: true)
                    StatRow(stats: [.init(title: "Income", value: income, isPrivate: true),
                                    .init(title: "Money out", value: out)])
                } else {
                    headline(saved ? "Saved" : "Spent more than came in", abs(net), color: saved ? Theme.credit : Theme.attention)
                    if income > 0 || out > 0 {
                        SplitBar(parts: saved ? [.init(value: out, tone: .main), .init(value: net, tone: .credit)]
                                              : [.init(value: income, tone: .credit), .init(value: -net, tone: .attention)], height: 6)
                    }
                    StatRow(stats: [.init(title: "Income", value: income, tone: saved ? nil : .credit, color: income > 0 ? Theme.credit : Theme.textPrimary),
                                    .init(title: "Money out", value: out, tone: saved ? .main : nil)])
                }
            }
        }
    }
}

// MARK: - Categories

/// One category's part of the period's spending.
struct CategorySlice: Identifiable, Equatable {
    let id: UUID
    let name: String
    let icon: String
    let tone: Tone
    let amount: Paise
}

/// A ring for the overall split and a ranked list to compare. Touching either one
/// picks the same category in both. It holds the selection itself, so moving a
/// finger round the ring doesn't add up every entry again.
private struct CategoryBreakdown: View {
    let title: String
    let wholeTitle: String
    /// Largest first.
    let slices: [CategorySlice]

    /// More parts than this can't be told apart on a ring; the rest become one "Other".
    private static let ringParts = 6
    private static let otherId = UUID(uuidString: "00000000-0000-0000-0000-000000000002")!

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var angle: Double?
    @State private var picked: UUID?
    @State private var showAll = false
    @State private var drawn = false

    private var total: Paise { slices.reduce(0) { $0 + $1.amount } }

    private var ring: [CategorySlice] {
        guard slices.count > Self.ringParts else { return slices }
        let rest = slices.dropFirst(Self.ringParts - 1).reduce(0) { $0 + $1.amount }
        return slices.prefix(Self.ringParts - 1)
            + [CategorySlice(id: Self.otherId, name: "Other", icon: "ellipsis", tone: .neutral, amount: rest)]
    }

    private var pickedSlice: CategorySlice? { picked.flatMap { id in (slices + ring).first { $0.id == id } } }

    /// The part of the ring to light up: a small category's part is "Other".
    private var litId: UUID? {
        guard let id = pickedSlice?.id else { return nil }
        return ring.contains { $0.id == id } ? id : Self.otherId
    }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 16) {
                SectionHeader(title: title)
                if slices.isEmpty {
                    EmptyState(symbol: "chart.pie", title: "No spending yet", message: "Save a few entries to see your categories.")
                } else {
                    donut
                    VStack(spacing: 14) {
                        ForEach(showAll ? slices : Array(slices.prefix(Self.ringParts))) { row($0) }
                    }
                    if slices.count > Self.ringParts {
                        Button {
                            Haptics.select()
                            withAnimation(Theme.Motion.spring) { showAll.toggle() }
                        } label: {
                            HStack(spacing: 6) {
                                Text(showAll ? "Show fewer" : "Show all \(slices.count) categories")
                                Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                                    .rotationEffect(.degrees(showAll ? 180 : 0))
                            }
                        }
                        .buttonStyle(OutlineStyle())
                    }
                }
            }
        }
        .onChange(of: slices.map(\.id)) { if pickedSlice == nil { picked = nil } }
    }

    private var donut: some View {
        ZStack {
            Chart(ring) { s in
                SectorMark(angle: .value("Amount", drawn ? Double(s.amount) : 0.0001),
                           innerRadius: .ratio(litId == s.id ? 0.7 : 0.72),
                           outerRadius: .ratio(litId == s.id ? 1 : 0.95), angularInset: 1)
                    .foregroundStyle(s.tone.color)
                    .opacity(litId == nil || litId == s.id ? 1 : 0.3)
                    .accessibilityLabel(s.name)
            }
            .chartLegend(.hidden)
            .chartAngleSelection(value: $angle)
            .frame(height: 232)
            // A fine dial inside the ring, like the one behind the amount on Add.
            .background {
                Circle().stroke(Theme.outline, style: StrokeStyle(lineWidth: 5, dash: [1, 6]))
                    .frame(width: 150, height: 150)
            }
            .onChange(of: angle) {
                guard let angle, let hit = slice(at: angle), hit.id != picked else { return }
                Haptics.select()
                withAnimation(Theme.Motion.snappy) { picked = hit.id }
            }

            Button {
                withAnimation(Theme.Motion.snappy) { picked = nil }
            } label: {
                VStack(spacing: 3) {
                    if let p = pickedSlice {
                        CategoryLabel(icon: p.icon, name: p.name, tint: p.tone.color)
                    } else {
                        Text(wholeTitle)
                    }
                    AmountText(paise: pickedSlice?.amount ?? total, size: 25, hero: true)
                    Text(pickedSlice.map { percent($0.amount) } ?? "\(slices.count) categor\(slices.count == 1 ? "y" : "ies")")
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: 118, height: 100)
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .allowsHitTesting(picked != nil)
            .accessibilityHint(picked == nil ? "" : "Shows the total again")
        }
        .onFirstSight {
            if reduceMotion { drawn = true } else { withAnimation(.smooth(duration: 0.9)) { drawn = true } }
        }
    }

    private func row(_ s: CategorySlice) -> some View {
        let on = picked == s.id
        return Button {
            Haptics.select()
            withAnimation(Theme.Motion.snappy) { picked = on ? nil : s.id }
        } label: {
            HStack(spacing: 12) {
                CategoryBadge(icon: s.icon, size: 36, tone: s.tone)
                VStack(spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(s.name).font(.subheadline.weight(on ? .bold : .medium)).lineLimit(1)
                        Spacer(minLength: 8)
                        Text(percent(s.amount)).font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
                        AmountText(paise: s.amount, size: 15, weight: .bold)
                    }
                    RankBar(share: Double(s.amount) / Double(max(slices.first?.amount ?? 1, 1)), tone: s.tone)
                }
            }
            .contentShape(Rectangle())
            .opacity(picked == nil || on ? 1 : 0.5)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
    }

    private func percent(_ amount: Paise) -> String {
        guard total > 0 else { return "" }
        let p = Double(amount) / Double(total) * 100
        return p > 0 && p < 1 ? "<1%" : "\(Int(p.rounded()))%"
    }

    private func slice(at angle: Double) -> CategorySlice? {
        var running = 0.0
        for s in ring {
            running += Double(s.amount)
            if angle <= running { return s }
        }
        return nil
    }
}

// MARK: - Six months

struct MonthPoint: Identifiable, Equatable {
    /// The first moment of the month.
    let id: Date
    let spending: Paise
    var label: String { id.formatted(.dateTime.month(.abbreviated)) }
}

/// Spending in the last six months. This month is lit; tap another to read it.
private struct TrendCard: View {
    let points: [MonthPoint]

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var touched: String?
    @State private var picked: String?
    @State private var drawn = false

    private var average: Paise { points.isEmpty ? 0 : points.reduce(0) { $0 + $1.spending } / points.count }
    private var shown: MonthPoint? { points.first { $0.label == picked } ?? points.last }

    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: "Last six months")
                HStack(alignment: .lastTextBaseline) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(shown.map { $0.id.formatted(.dateTime.month(.wide)) } ?? "")
                            .font(.caption.weight(.medium)).foregroundStyle(Theme.textSecondary)
                            .contentTransition(.opacity)
                        AmountText(paise: shown?.spending ?? 0, size: 27, hero: true)
                    }
                    .accessibilityElement(children: .combine)
                    Spacer()
                    if average > 0 {
                        HStack(spacing: 6) {
                            Line().stroke(Theme.textSecondary, style: Self.dash).frame(width: 18, height: 2)
                            Text("Average \(Money.compact(average))")
                                .font(.caption.weight(.medium)).foregroundStyle(Theme.textSecondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                Chart {
                    ForEach(points) { p in
                        BarMark(x: .value("Month", p.label), y: .value("Spent", drawn ? Double(p.spending) / 100 : 0), width: .fixed(28))
                            .foregroundStyle(Tone.main.color)
                            .cornerRadius(0)
                            .opacity(p.id == shown?.id ? 1 : 0.3)
                            .accessibilityLabel(p.id.formatted(.dateTime.month(.wide)))
                            .accessibilityValue(Money.format(p.spending))
                    }
                    if average > 0 {
                        RuleMark(y: .value("Average", Double(average) / 100))
                            .foregroundStyle(Theme.textSecondary)
                            .lineStyle(Self.dash)
                            .accessibilityHidden(true)
                    }
                }
                .chartXSelection(value: $touched)
                .chartXAxis {
                    AxisMarks { v in
                        AxisValueLabel {
                            let label = v.as(String.self) ?? ""
                            Text(label).font(.caption2.weight(label == shown?.label ? .bold : .medium))
                                .foregroundStyle(label == shown?.label ? Theme.textPrimary : Theme.textSecondary)
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { v in
                        AxisGridLine(stroke: StrokeStyle(lineWidth: 1)).foregroundStyle(Theme.separator)
                        AxisValueLabel {
                            if let d = v.as(Double.self) {
                                Text(Money.compact(Paise(d * 100))).font(.caption2).foregroundStyle(Theme.textSecondary)
                            }
                        }
                    }
                }
                .frame(height: 180)
                .onChange(of: touched) {
                    guard let touched, touched != shown?.label else { return }
                    Haptics.select()
                    withAnimation(Theme.Motion.snappy) { picked = touched }
                }
                .onFirstSight {
                    if reduceMotion { drawn = true } else { withAnimation(Theme.Motion.grow) { drawn = true } }
                }
            }
        }
    }

    private static let dash = StrokeStyle(lineWidth: 1.5, dash: [6, 4])

    private nonisolated struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { $0.move(to: CGPoint(x: rect.minX, y: rect.midY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) }
        }
    }
}
