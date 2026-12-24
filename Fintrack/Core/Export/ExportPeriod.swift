import Foundation

/// The time an exported file covers.
nonisolated enum ExportPeriod: String, CaseIterable, Sendable {
    case lastMonth, thisMonth, financialYear, all, custom

    /// `first` is the date of the oldest entry: where "All" begins.
    nonisolated func span(now: Date = .now, calendar: Calendar = .current, first: Date?, custom: ClosedRange<Date>) -> ExportSpan {
        let today = calendar.startOfDay(for: now)
        func month(_ offset: Int) -> DateInterval {
            let day = calendar.date(byAdding: .month, value: offset, to: today) ?? today
            return calendar.dateInterval(of: .month, for: day) ?? DateInterval(start: today, duration: 86_400)
        }
        func interval(_ from: Date, _ through: Date) -> DateInterval {
            let start = calendar.startOfDay(for: from), last = calendar.startOfDay(for: max(from, through))
            return DateInterval(start: start, end: calendar.date(byAdding: .day, value: 1, to: last) ?? last)
        }
        switch self {
        case .lastMonth: return ExportSpan(month(-1), now: now, calendar: calendar) { ExportText.month($0.start) }
        case .thisMonth: return ExportSpan(month(0), now: now, calendar: calendar) { ExportText.month($0.start) }
        case .financialYear:
            // April to March.
            let parts = calendar.dateComponents([.year, .month], from: today)
            let year = (parts.year ?? 2000) - ((parts.month ?? 1) < 4 ? 1 : 0)
            let start = calendar.date(from: DateComponents(year: year, month: 4, day: 1)) ?? today
            let end = calendar.date(byAdding: .year, value: 1, to: start) ?? today
            return ExportSpan(DateInterval(start: start, end: end), now: now, calendar: calendar) { _ in
                "FY \(year)–\(String(format: "%02d", (year + 1) % 100))"
            }
        case .all: return ExportSpan(interval(first ?? today, today), now: now, calendar: calendar) { _ in "All entries" }
        case .custom:
            return ExportSpan(interval(custom.lowerBound, custom.upperBound), now: now, calendar: calendar) {
                ExportText.range($0.start, $0.end.addingTimeInterval(-1), short: true, calendar: calendar)
            }
        }
    }
}

/// A stretch of days with the names a file gives it.
nonisolated struct ExportSpan: Equatable, Sendable {
    /// The end is the first moment after the last day.
    var interval: DateInterval
    /// "November 2026"
    var title: String
    /// The title the way the app writes headings: "november 2026", but "FY 2026–27".
    var heading: String { title.hasPrefix("FY") ? title : title.lowercased() }
    /// "1 – 30 November 2026". A period that is still running stops at today.
    var range: String

    nonisolated init(_ interval: DateInterval, now: Date, calendar: Calendar, title: (DateInterval) -> String) {
        self.interval = interval
        self.title = title(interval)
        let last = max(interval.start, min(interval.end.addingTimeInterval(-1), now))
        range = ExportText.range(interval.start, last, short: false, calendar: calendar)
    }
}

/// Dates written the way the files show them.
nonisolated enum ExportText {
    private static let locale = Locale(identifier: "en_IN")

    nonisolated static func month(_ d: Date, year: Bool = true) -> String {
        year ? d.formatted(.dateTime.month(.wide).year().locale(locale)) : d.formatted(.dateTime.month(.wide).locale(locale))
    }

    nonisolated static func day(_ d: Date, year: Bool, short: Bool = true) -> String {
        let base = Date.FormatStyle(locale: locale).day().month(short ? .abbreviated : .wide)
        return d.formatted(year ? base.year() : base)
    }

    /// "1 – 30 November 2026", "1 April – 24 December 2026", "5 Nov 2025 – 2 Jan 2026"
    nonisolated static func range(_ a: Date, _ b: Date, short: Bool, calendar: Calendar) -> String {
        let end = day(b, year: true, short: short)
        if calendar.isDate(a, inSameDayAs: b) { return end }
        if calendar.isDate(a, equalTo: b, toGranularity: .month) { return "\(calendar.component(.day, from: a)) – \(end)" }
        return "\(day(a, year: !calendar.isDate(a, equalTo: b, toGranularity: .year), short: short)) – \(end)"
    }
}
