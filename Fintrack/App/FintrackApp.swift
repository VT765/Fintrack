import SwiftUI
import SwiftData
import UserNotifications

@main
struct FintrackApp: App {
    let container = Store.container
    @State private var toasts = ToastCenter()

    init() {
        UNUserNotificationCenter.current().delegate = NotificationRouter.shared
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(toasts)
                .preferredColorScheme(.dark)
                // One step smaller than iOS's default text size, so the app
                // doesn't look zoomed. Smaller settings are still honoured.
                .dynamicTypeSize(...DynamicTypeSize.medium)
                .tint(Theme.accent)
        }
        .modelContainer(container)
    }
}
