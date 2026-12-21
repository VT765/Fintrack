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
                .tint(Theme.accent)
        }
        .modelContainer(container)
    }
}
