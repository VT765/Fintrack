import SwiftUI
import SwiftData

@main
struct FintrackApp: App {
    let container = Store.container
    @State private var toasts = ToastCenter()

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
