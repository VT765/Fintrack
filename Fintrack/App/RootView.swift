import SwiftUI

enum AppTab: Hashable, CaseIterable {
    case history, dues, add, insights, profile

    var title: String {
        switch self {
        case .history: "History"
        case .dues: "Dues"
        case .add: "Add"
        case .insights: "Insights"
        case .profile: "Profile"
        }
    }

    var symbol: String {
        switch self {
        case .history: "clock"
        case .dues: "person.2"
        case .add: "plus"
        case .insights: "chart.pie"
        case .profile: "person.crop.circle"
        }
    }
}

/// Lets Siri, Back Tap and other screens ask the app to show a tab.
@Observable
final class AppRouter {
    static let shared = AppRouter()
    var tab: AppTab = .add
    /// The bell list on the Add screen is open.
    var showBankInbox = false

    /// Back Tap / "Open keypad" shortcut: jump straight to the Add keypad.
    func openKeypad() {
        tab = .add
    }

    /// "Review in Fintrack" notification: the Add screen with its bell list open.
    func openBankInbox() {
        tab = .add
        showBankInbox = true
    }
}

struct RootView: View {
    @State private var router = AppRouter.shared
    @State private var showSplash = !ProcessInfo.processInfo.arguments.contains("-skipSplash")
    @State private var splashExit = false

    var body: some View {
        ZStack {
            // The bar floats over the screens; each screen keeps room for it at the
            // bottom, so lists scroll under the bar and stop just above it.
            ZStack(alignment: .bottom) {
                TabView(selection: $router.tab) {
                    Tab(value: AppTab.history) { HistoryScreen().barRoom() }
                    Tab(value: AppTab.dues) { DuesScreen().barRoom() }
                    Tab(value: AppTab.add) { QuickAddScreen(onSaved: {}).barRoom() }
                    Tab(value: AppTab.insights) { InsightsScreen().barRoom() }
                    Tab(value: AppTab.profile) { ProfileScreen().barRoom() }
                }
                FintrackTabBar(selection: $router.tab)
            }
            .overlay(alignment: .bottom) {
                ToastView().padding(.bottom, FintrackTabBar.room + 12)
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
        .background(Theme.background.ignoresSafeArea())
        .task { FintrackShortcuts.updateAppShortcutParameters() }
    }
}

extension View {
    /// Hides the system tab bar and keeps space at the bottom for the floating bar.
    func barRoom() -> some View {
        toolbar(.hidden, for: .tabBar)
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: FintrackTabBar.room) }
    }
}

/// Floating pill bar: History · Dues · Add · Insights · Profile. Line icons;
/// the selected tab is white and the rest grey. Add is a flat white circle
/// inside the pill (no glow, not raised).
struct FintrackTabBar: View {
    @Binding var selection: AppTab

    static let height: CGFloat = 58
    /// Space each screen keeps clear at the bottom: the pill plus its gap.
    static let room: CGFloat = height + 8

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                if tab == .add { addButton } else { item(tab) }
            }
        }
        .padding(.horizontal, 6)
        .frame(height: Self.height)
        .background(Theme.surface, in: Capsule())
        .overlay(Capsule().strokeBorder(Theme.separator, lineWidth: 1))
        .padding(.horizontal, 16)
        .padding(.bottom, 2)
    }

    private func item(_ tab: AppTab) -> some View {
        let on = selection == tab
        return Button {
            select(tab)
        } label: {
            VStack(spacing: 3) {
                Image(systemName: tab.symbol)
                    .symbolVariant(.none)
                    .font(.system(size: 18, weight: on ? .semibold : .regular))
                    .frame(height: 22)
                Text(tab.title).font(.system(size: 10, weight: on ? .semibold : .medium))
            }
            .foregroundStyle(on ? Theme.textPrimary : Theme.textSecondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
            .animation(Theme.Motion.snappy, value: on)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    private var addButton: some View {
        let on = selection == .add
        return Button {
            select(.add)
        } label: {
            Image(systemName: "plus")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(.black)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Color.white))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
        }
        .buttonStyle(KeyStyle(scale: 0.9))
        .accessibilityLabel("Add")
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    private func select(_ tab: AppTab) {
        guard tab != selection else { return }
        Haptics.select()
        selection = tab
    }
}
