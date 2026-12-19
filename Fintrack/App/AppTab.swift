/// The five bottom tabs, in display order.
enum AppTab: String, CaseIterable, Hashable {
    case history
    case home
    case dues
    case insights
    case profile

    /// The tab the app opens on.
    static let launch: AppTab = .home

    var title: String {
        switch self {
        case .history: "History"
        case .home: "Home"
        case .dues: "Dues"
        case .insights: "Insights"
        case .profile: "Profile"
        }
    }

    var systemImage: String {
        switch self {
        case .history: "list.bullet"
        case .home: "house.fill"
        case .dues: "arrow.left.arrow.right"
        case .insights: "chart.line.uptrend.xyaxis"
        case .profile: "person.crop.circle.fill"
        }
    }
}
