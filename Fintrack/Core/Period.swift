import Foundation

/// Time windows for History and Insights.
enum Period: String, CaseIterable, Identifiable, Sendable {
    case today, week, month, quarter, year, all, custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .today: "Today"
        case .week: "Week"
        case .month: "Month"
        case .quarter: "Quarter"
        case .year: "Year"
        case .all: "All"
        case .custom: "Custom"
        }
    }

    nonisolated func interval(now: Date = .now, calendar: Calendar = .current,
                              custom: ClosedRange<Date>? = nil) -> DateInterval? {
        switch self {
        case .today: return calendar.dateInterval(of: .day, for: now)
        case .week: return calendar.dateInterval(of: .weekOfYear, for: now)
        case .month: return calendar.dateInterval(of: .month, for: now)
        case .quarter:
            guard let month = calendar.dateInterval(of: .month, for: now) else { return nil }
            let m = calendar.component(.month, from: now)
            let startMonth = ((m - 1) / 3) * 3 + 1
            var comps = calendar.dateComponents([.year], from: month.start)
            comps.month = startMonth
            comps.day = 1
            guard let start = calendar.date(from: comps),
                  let end = calendar.date(byAdding: .month, value: 3, to: start) else { return nil }
            return DateInterval(start: start, end: end)
        case .year: return calendar.dateInterval(of: .year, for: now)
        case .all: return nil
        case .custom:
            guard let custom else { return nil }
            let start = calendar.startOfDay(for: custom.lowerBound)
            let endDay = calendar.startOfDay(for: custom.upperBound)
            let end = calendar.date(byAdding: .day, value: 1, to: endDay) ?? endDay
            return DateInterval(start: start, end: end)
        }
    }
}
