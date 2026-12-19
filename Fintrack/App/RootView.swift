import SwiftUI

struct RootView: View {
    @State private var selection: AppTab = .launch

    var body: some View {
        TabView(selection: $selection) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                Tab(tab.title, systemImage: tab.systemImage, value: tab) {
                    screen(for: tab)
                        .accessibilityIdentifier("screen.\(tab.rawValue)")
                }
            }
        }
        .tint(Theme.textPrimary)
        .sensoryFeedback(.selection, trigger: selection)
    }

    @ViewBuilder
    private func screen(for tab: AppTab) -> some View {
        switch tab {
        case .history: HistoryScreen()
        case .home: QuickAddScreen()
        case .dues: DuesScreen()
        case .insights: InsightsScreen()
        case .profile: ProfileScreen()
        }
    }
}

#Preview {
    RootView()
        .preferredColorScheme(.dark)
}
