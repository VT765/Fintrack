import SwiftUI
import SwiftData
import UserNotifications

@main
struct FintrackApp: App {
    let container = Store.container
    @State private var toasts = ToastCenter()

    init() {
        UNUserNotificationCenter.current().delegate = NotificationRouter.shared
        Theme.styleNavigationTitles()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(toasts)
                .preferredColorScheme(.dark)
                .tint(Theme.accent)
                .toggleStyle(BoxSwitchStyle())
        }
        .modelContainer(container)
    }
}
