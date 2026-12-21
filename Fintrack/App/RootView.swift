import SwiftUI

enum AppTab: Hashable {
    case history, home, dues, insights, profile
}

struct RootView: View {
    @State private var tab: AppTab = .home
    @State private var showSplash = !ProcessInfo.processInfo.arguments.contains("-skipSplash")
    @State private var splashExit = false

    var body: some View {
        ZStack {
            TabView(selection: $tab) {
                Tab("History", systemImage: "list.bullet.rectangle.portrait", value: AppTab.history) {
                    HistoryScreen()
                }
                Tab("Add", systemImage: "plus.circle.fill", value: AppTab.home) {
                    QuickAddScreen(onSaved: {})
                }
                Tab("Dues", systemImage: "arrow.left.arrow.right.circle", value: AppTab.dues) {
                    DuesScreen()
                }
                Tab("Insights", systemImage: "chart.pie", value: AppTab.insights) {
                    InsightsScreen()
                }
                Tab("Profile", systemImage: "person.crop.circle", value: AppTab.profile) {
                    ProfileScreen()
                }
            }
            .onChange(of: tab) { Haptics.select() }
            .overlay(alignment: .bottom) {
                ToastView().padding(.bottom, 92)
            }

            if showSplash {
                SplashView {
                    // Zoom through the logo into the app, then drop the splash from the tree.
                    withAnimation(.easeOut(duration: 0.45)) { splashExit = true }
                    Task {
                        try? await Task.sleep(for: .seconds(0.5))
                        showSplash = false
                    }
                }
                .scaleEffect(splashExit ? 1.3 : 1)
                .opacity(splashExit ? 0 : 1)
                .allowsHitTesting(!splashExit)
                .zIndex(1)
            }
        }
        .background(Theme.background)
    }
}
