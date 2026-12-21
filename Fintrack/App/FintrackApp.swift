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
                // Sizes follow the phone's screen and the user's text size
                // (see UIScale). The largest accessibility sizes are capped so
                // the keypad still fits.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .readsScreenScale()
                .tint(Theme.accent)
        }
        .modelContainer(container)
    }
}
