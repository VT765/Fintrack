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
        case .history: "list.bullet.rectangle.portrait"
        case .dues: "arrow.left.arrow.right.circle"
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

    /// Back Tap / "Open keypad" shortcut: jump straight to the Add keypad.
    func openKeypad() {
        tab = .add
    }
}

struct RootView: View {
    @State private var router = AppRouter.shared
    @State private var showSplash = !ProcessInfo.processInfo.arguments.contains("-skipSplash")
    @State private var splashExit = false

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                TabView(selection: $router.tab) {
                    Tab(value: AppTab.history) { HistoryScreen().toolbar(.hidden, for: .tabBar) }
                    Tab(value: AppTab.dues) { DuesScreen().toolbar(.hidden, for: .tabBar) }
                    Tab(value: AppTab.add) { QuickAddScreen(onSaved: {}).toolbar(.hidden, for: .tabBar) }
                    Tab(value: AppTab.insights) { InsightsScreen().toolbar(.hidden, for: .tabBar) }
                    Tab(value: AppTab.profile) { ProfileScreen().toolbar(.hidden, for: .tabBar) }
                }
                FintrackTabBar(selection: $router.tab)
            }
            .overlay(alignment: .bottom) {
                ToastView().padding(.bottom, 96)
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

/// Custom bottom bar: History · Dues · Add (large, raised) · Insights · Profile.
struct FintrackTabBar: View {
    @Binding var selection: AppTab

    var body: some View {
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { tab in
                if tab == .add { addButton } else { item(tab) }
            }
        }
        .padding(.horizontal, 8)
        .padding(.top, 8)
        .padding(.bottom, 4)
        .background {
            Rectangle()
                .fill(Theme.surface)
                .overlay(alignment: .top) { Rectangle().fill(Theme.separator).frame(height: 1) }
                .ignoresSafeArea(edges: .bottom)
        }
    }

    private func item(_ tab: AppTab) -> some View {
        let on = selection == tab
        return Button {
            select(tab)
        } label: {
            VStack(spacing: 4) {
                Image(systemName: tab.symbol)
                    .symbolVariant(on ? .fill : .none)
                    .font(.system(size: 21, weight: on ? .semibold : .regular))
                    .frame(height: 26)
                Text(tab.title).font(.system(size: 11, weight: on ? .semibold : .medium))
            }
            .foregroundStyle(on ? Theme.textPrimary : Theme.textSecondary)
            .frame(maxWidth: .infinity)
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
            VStack(spacing: 4) {
                Image(systemName: "plus")
                    .font(.system(size: 26, weight: .bold))
                    .foregroundStyle(.black)
                    .frame(width: 60, height: 60)
                    .background(Circle().fill(Color.white))
                    .overlay(Circle().strokeBorder(Theme.background, lineWidth: 4).padding(-4))
                    .shadow(color: .white.opacity(on ? 0.25 : 0.12), radius: on ? 14 : 8)
                    .scaleEffect(on ? 1.04 : 1)
                    .padding(.top, -26)
                Text("Add").font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(on ? Theme.textPrimary : Theme.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .contentShape(Rectangle())
            .animation(Theme.Motion.bouncy, value: on)
        }
        .buttonStyle(KeyStyle(scale: 0.92))
        .accessibilityLabel("Add")
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    private func select(_ tab: AppTab) {
        guard tab != selection else { return }
        Haptics.select()
        selection = tab
    }
}
