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
    @State private var selectedSlice: Double?
    @State private var appeared = false

    private struct Slice: Identifiable {
        let id: UUID
        let name: String
        let icon: String
        let color: Color
        let amount: Paise
    }

    private static let uncategorised = UUID(uuidString: "00000000-0000-0000-0000-000000000000")!
    private static let writtenOff = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

    var body: some View {
        let all = entries.ledger
        let ranged = Ledger.inRange(all, period.interval(custom: customRange))
        let slices = makeSlices(ranged)
        let total = slices.reduce(0) { $0 + $1.amount }

        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach([Period.week, .month, .quarter, .year, .custom]) { p in
                                PillChip(title: p.title, selected: period == p) {
                                    period = p
                                    if p == .custom { showCustom = true }
                                }
                            }
                        }
                    }

                    Picker("Count", selection: $scope) {
                        ForEach(InsightScope.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    totalsCard(ranged)
                    donutCard(slices: slices, total: total)
                    trendCard(all)
                    tagsCard(ranged)
                    peopleCard(ranged, all: all)
                    incomeCard(ranged)
                }
                .padding(16)
            }
            .background(Theme.background)
            .navigationTitle("Insights")
            .animation(Theme.Motion.spring, value: period)
            .animation(Theme.Motion.spring, value: scope)
            .sheet(isPresented: $showCustom) {
                CustomRangeSheet(range: $customRange)
                    .presentationDetents([.medium])
                    .presentationBackground(Theme.surface)
            }
            .onAppear { withAnimation(.easeOut(duration: 0.8)) { appeared = true } }
        }
    }

    private func makeSlices(_ ranged: [LedgerEntry]) -> [Slice] {
        let byId = Dictionary(categories.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        func key(_ e: LedgerEntry) -> UUID {
            if e.kind == .writeOff { return Self.writtenOff }
            guard let id = e.categoryId, let c = byId[id] else { return Self.uncategorised }
            return c.parentId.flatMap { byId[$0]?.id } ?? c.id
        }
        let totals = scope == .mine ? Ledger.spending(ranged, by: key) : Ledger.moneyOut(ranged, by: key)
        return totals.map { id, amount in
            if id == Self.writtenOff {
                return Slice(id: id, name: "Written off", icon: "checkmark.circle", color: Theme.textTertiary, amount: amount)
            }
            let c = byId[id]
            return Slice(id: id, name: c?.name ?? "Uncategorised", icon: c?.icon ?? CategoryIcon.fallback,
                         color: Theme.category(c?.colorHex ?? 0x8E8E93), amount: amount)
        }
        .sorted { $0.amount > $1.amount }
    }

    // MARK: Three totals

    private func totalsCard(_ ranged: [LedgerEntry]) -> some View {
        let mine = Ledger.mySpending(ranged)
        let others = Ledger.spentOnOthers(ranged)
        let back = Ledger.paidToGetBack(ranged)
        let out = Ledger.totalOut(ranged)
        return Card {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .firstTextBaseline) {
                    SectionHeader(title: "Money out")
                    AmountText(paise: out, size: 20, weight: .bold)
                }
                HStack(spacing: 10) {
                    tile("My spending", mine, Theme.color(for: .mine))
                    tile("Spent on others", others, Theme.color(for: .treat))
                    tile("To get back", back, Theme.color(for: .paysBack))
                }
                GeometryReader { geo in
                    let sum = max(mine + others + back, 1)
                    let w = geo.size.width - 8
                    HStack(spacing: 4) {
                        Capsule().fill(Theme.color(for: .mine))
                            .frame(width: max(mine > 0 ? 6 : 0, w * CGFloat(mine) / CGFloat(sum) * (appeared ? 1 : 0)))
                        Capsule().fill(Theme.color(for: .treat))
                            .frame(width: max(others > 0 ? 6 : 0, w * CGFloat(others) / CGFloat(sum) * (appeared ? 1 : 0)))
                        Capsule().fill(Theme.color(for: .paysBack))
                            .frame(width: max(back > 0 ? 6 : 0, w * CGFloat(back) / CGFloat(sum) * (appeared ? 1 : 0)))
                        Spacer(minLength: 0)
                    }
                }
                .frame(height: 10)
                Text("Only “My spending” is your own cost. Treats are money you chose to spend on others; “to get back” is money others owe you for this period.")
                    .font(.caption).foregroundStyle(Theme.textTertiary)
            }
        }
    }

    private func tile(_ title: String, _ value: Paise, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Circle().fill(tint).frame(width: 7, height: 7)
                Text(title).font(.caption2.weight(.semibold)).foregroundStyle(Theme.textSecondary).lineLimit(1)
            }
            AmountText(paise: value, size: 15, weight: .bold)
                .lineLimit(1).minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    // MARK: Donut

    private func donutCard(slices: [Slice], total: Paise) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 16) {
                SectionHeader(title: scope == .mine ? "Where my money went" : "Where all money went")
                if slices.isEmpty {
                    EmptyState(symbol: "chart.pie", title: "No spending yet", message: "Save a few entries to see your categories.")
                } else {
                    let highlighted = highlightedSlice(slices)
                    ZStack {
                        Chart(slices) { s in
                            SectorMark(angle: .value("Amount", appeared ? Double(s.amount) : 0.0001),
                                       innerRadius: .ratio(0.64), angularInset: 2)
                                .cornerRadius(5)
                                .foregroundStyle(s.color)
                                .opacity(highlighted == nil || highlighted?.id == s.id ? 1 : 0.35)
                        }
                        .chartAngleSelection(value: $selectedSlice)
                        .frame(height: 220)

                        VStack(spacing: 4) {
                            Group {
                                if let h = highlighted { CategoryLabel(icon: h.icon, name: h.name, tint: h.color) } else { Text(scope.title) }
                            }
                                .font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                            AmountText(paise: highlighted?.amount ?? total, size: 24, weight: .bold)
                        }
                        .frame(width: 130)
                    }
                    VStack(spacing: 10) {
                        ForEach(slices.prefix(6)) { s in
                            HStack(spacing: 10) {
                                CategoryBadge(icon: s.icon, color: 0, size: 30, tint: s.color)
                                Text(s.name).font(.subheadline)
                                Spacer()
                                Text(total > 0 ? "\(Int((Double(s.amount) / Double(total) * 100).rounded()))%" : "")
                                    .font(.caption.weight(.semibold)).foregroundStyle(Theme.textSecondary)
                                AmountText(paise: s.amount, size: 15, weight: .semibold)
                                    .frame(minWidth: 80, alignment: .trailing)
                            }
                        }
                    }
                }
            }
        }
    }

    private func highlightedSlice(_ slices: [Slice]) -> Slice? {
        guard let selectedSlice else { return nil }
        var running = 0.0
        for s in slices {
            running += Double(s.amount)
            if selectedSlice <= running { return s }
        }
        return nil
    }

    // MARK: Trend

    private struct MonthPoint: Identifiable {
        let id: Date
        let label: String
        let spending: Paise
    }

    private func trendCard(_ all: [LedgerEntry]) -> some View {
        let cal = Calendar.current
        let points: [MonthPoint] = (0..<6).reversed().compactMap { back in
            guard let ref = cal.date(byAdding: .month, value: -back, to: .now),
                  let m = cal.dateInterval(of: .month, for: ref) else { return nil }
            let r = Ledger.inRange(all, m)
            return MonthPoint(id: m.start, label: m.start.formatted(.dateTime.month(.abbreviated)),
                              spending: scope == .mine ? Ledger.mySpending(r) : Ledger.totalOut(r))
        }
        let avg = points.isEmpty ? 0 : points.reduce(0) { $0 + $1.spending } / points.count
        return Card {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: "Monthly trend", trailing: "avg \(Money.compact(avg))")
                Chart {
                    ForEach(points) { p in
                        BarMark(x: .value("Month", p.label), y: .value("Spent", appeared ? Double(p.spending) / 100 : 0))
                            .foregroundStyle(Theme.brandGradient)
                            .cornerRadius(6)
                    }
                    if avg > 0 {
                        RuleMark(y: .value("Average", Double(avg) / 100))
                            .foregroundStyle(Theme.coin.opacity(0.6))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [4, 4]))
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { v in
                        AxisGridLine().foregroundStyle(Theme.separator)
                        AxisValueLabel { if let d = v.as(Double.self) { Text(Money.compact(Paise(d * 100))) } }
                    }
                }
                .frame(height: 180)
            }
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
                SectionHeader(title: "By tag", trailing: "total · my share")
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
        return VStack(alignment: .leading, spacing: 8) {
            Label(name, systemImage: symbol).font(.caption.weight(.bold)).foregroundStyle(Theme.textSecondary)
            ForEach(sorted) { t in
                let v = totals[t.id] ?? Ledger.TagTotals()
                NavigationLink {
                    HistoryList(title: "#\(t.name)", fixedTagId: t.id)
                } label: {
                    HStack(spacing: 10) {
                        Text("#\(t.name)").font(.subheadline.weight(.semibold)).lineLimit(1)
                        Text("\(v.count)").font(.caption2.weight(.bold)).foregroundStyle(Theme.textTertiary)
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            AmountText(paise: v.moneyOut, size: 15, weight: .bold)
                            if v.mine != v.moneyOut {
                                Text("mine \(Money.format(v.mine))").font(.caption2).foregroundStyle(Theme.textSecondary)
                            }
                            if v.income > 0 {
                                Text("in \(Money.format(v.income))").font(.caption2).foregroundStyle(Theme.green)
                            }
                        }
                        Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(Theme.textTertiary)
                    }
                    .contentShape(Rectangle())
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
                SectionHeader(title: "Paid for others", trailing: "paid · still owed")
                if rows.isEmpty {
                    Text("Nothing paid for anyone else in this period.")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
                ForEach(rows.prefix(8), id: \.person.id) { r in
                    NavigationLink {
                        PersonDetail(person: r.person)
                    } label: {
                        HStack(spacing: 10) {
                            Avatar(name: r.person.name, kind: r.person.kind, size: 30)
                            Text(r.person.name).font(.subheadline.weight(.semibold)).lineLimit(1)
                            Spacer()
                            VStack(alignment: .trailing, spacing: 1) {
                                AmountText(paise: r.paid, size: 15, weight: .bold)
                                Text(r.pending > 0 ? "owes \(Money.format(r.pending))" : "settled")
                                    .font(.caption2).foregroundStyle(r.pending > 0 ? Theme.green : Theme.textTertiary)
                            }
                            Image(systemName: "chevron.right").font(.caption2.weight(.bold)).foregroundStyle(Theme.textTertiary)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: Income vs expense

    private func incomeCard(_ ranged: [LedgerEntry]) -> some View {
        let income = Ledger.income(ranged)
        let out = Ledger.totalOut(ranged)
        let net = income - out
        return Card {
            VStack(alignment: .leading, spacing: 14) {
                SectionHeader(title: "Income vs money out")
                Chart {
                    BarMark(x: .value("Amount", appeared ? Double(income) / 100 : 0), y: .value("Type", "Income"))
                        .foregroundStyle(Theme.green).cornerRadius(6)
                    BarMark(x: .value("Amount", appeared ? Double(out) / 100 : 0), y: .value("Type", "Money out"))
                        .foregroundStyle(Theme.red.opacity(0.85)).cornerRadius(6)
                }
                .chartXAxis(.hidden)
                .frame(height: 90)
                HStack {
                    legend("Income", income, Theme.green)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 2) {
                        Text(net >= 0 ? "Saved" : "Overspent").font(.caption).foregroundStyle(Theme.textSecondary)
                        AmountText(paise: abs(net), size: 17, weight: .bold, color: net >= 0 ? Theme.green : Theme.red)
                    }
                }
            }
        }
    }

    private func legend(_ title: String, _ value: Paise, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 5) {
                Circle().fill(tint).frame(width: 7, height: 7)
                Text(title).font(.caption).foregroundStyle(Theme.textSecondary)
            }
            AmountText(paise: value, size: 17, weight: .bold)
        }
    }
}
