import SwiftUI
import SwiftData

@main
struct FintrackApp: App {
    let container: ModelContainer
    @State private var toasts = ToastCenter()

    init() {
        do {
            let schema = Schema(versionedSchema: FintrackSchemaV1.self)
            let inMemory = ProcessInfo.processInfo.arguments.contains("-uiTesting")
            let config = ModelConfiguration(schema: schema, isStoredInMemoryOnly: inMemory)
            container = try ModelContainer(for: schema, migrationPlan: FintrackMigrationPlan.self, configurations: config)
        } catch {
            fatalError("Could not open the Fintrack store: \(error)")
        }
        Seed.runIfNeeded(container.mainContext)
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
