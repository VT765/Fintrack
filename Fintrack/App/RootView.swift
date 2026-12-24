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
    /// Goes up each time a saved amount reaches the History tab, which nods to it.
    private(set) var landings = 0
    /// How many pages on screen have a button pinned right over the tab bar.
    var pinnedBars = 0

    func amountLanded() { landings += 1 }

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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
                // Rows fade out behind the bar instead of showing around its edges. Nothing
                // scrolls on Add, where this would only dim the lowest keys, and a button pinned
                // over the bar has a fade of its own.
                Color.clear.frame(height: FintrackTabBar.room + 28)
                    .background(LinearGradient(stops: [.init(color: Theme.background.opacity(0), location: 0),
                                                       .init(color: Theme.background.opacity(0.9), location: 0.55),
                                                       .init(color: Theme.background, location: 0.8)],
                                               startPoint: .top, endPoint: .bottom), ignoresSafeAreaEdges: .bottom)
                    .opacity(router.tab == .add || router.pinnedBars > 0 ? 0 : 1)
                    .allowsHitTesting(false)
                FintrackTabBar(selection: $router.tab, landings: router.landings)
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
                .scaleEffect(splashExit && !reduceMotion ? 1.3 : 1)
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
    /// Hides the system tab bar and keeps space at the bottom for the floating bar. Pages opened
    /// inside the tab don't get that space; they learn from `barRoom` how much to keep.
    func barRoom() -> some View {
        toolbar(.hidden, for: .tabBar)
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: FintrackTabBar.room) }
            .environment(\.barRoom, FintrackTabBar.room)
    }
}

/// Floating bar: History · Dues · Add · Insights · Profile. A short white bar marks the
/// chosen tab and slides between tabs. Add is a key set into the bar.
struct FintrackTabBar: View {
    @Binding var selection: AppTab
    var landings = 0

    static let height: CGFloat = 64
    /// Space each screen keeps clear at the bottom: the bar plus its gap.
    static let room: CGFloat = height + 8

    @Namespace private var marker
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var bounces: [AppTab: Int] = [:]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                if tab == .add { addButton } else { item(tab) }
            }
        }
        .padding(.horizontal, 6)
        .frame(height: Self.height)
        .background(Theme.surface)
        .overlay(Rectangle().strokeBorder(Theme.outline).allowsHitTesting(false))
        .padding(.horizontal, 16)
        .padding(.bottom, 2)
        .animation(reduceMotion ? Theme.Motion.fade : Theme.Motion.spring, value: selection)
        .onChange(of: landings) { bounces[.history, default: 0] += 1 }
    }

    private func item(_ tab: AppTab) -> some View {
        let on = selection == tab
        return Button {
            select(tab)
        } label: {
            VStack(spacing: 5) {
                Image(systemName: tab.symbol)
                    .symbolVariant(on ? .fill : .none)
                    .font(.system(size: 19, weight: .regular))
                    .frame(height: 23)
                    .symbolEffect(.bounce, options: .speed(1.3), value: bounces[tab, default: 0])
                Text(tab.title).font(.system(size: 9, weight: .semibold)).tracking(1).textCase(.uppercase)
            }
            .foregroundStyle(on ? Theme.accent : Theme.textSecondary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .top) {
                if on {
                    Theme.accent.frame(width: 30, height: 3)
                        .matchedGeometryEffect(id: "marker", in: marker)
                }
            }
            .contentShape(Rectangle())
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
                .font(.system(size: 21, weight: .semibold))
                .rotationEffect(.degrees(on || reduceMotion ? 0 : -90))
                .frame(width: 46, height: 46)
        }
        .buttonStyle(BlockStyle())
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityLabel("Add")
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    private func select(_ tab: AppTab) {
        guard tab != selection else { return }
        Haptics.select()
        bounces[tab, default: 0] += 1
        // Only the bar animates; the screens themselves switch at once.
        selection = tab
    }
}
