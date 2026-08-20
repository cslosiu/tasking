import SwiftUI
import SwiftData

@main
struct TaskingApp: App {
    private let modelContainer: ModelContainer

    init() {
        do {
            modelContainer = try Self.makeContainer()
        } catch {
            fatalError("Failed to create ModelContainer: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            ProjectListView()
        }
        .modelContainer(modelContainer)
    }

    private static func makeContainer() throws -> ModelContainer {
        let schema = Schema([
            Project.self,
            TaskItem.self,
            TaskDependency.self,
            Milestone.self
        ])
        let configuration = ModelConfiguration(
            "tasking",
            schema: schema,
            isStoredInMemoryOnly: false
        )

        do {
            return try ModelContainer(for: schema, configurations: [configuration])
        } catch {
            // Schema changed (e.g. new Project/Task fields). Recreate local store so the app can run.
            let storeURL = configuration.url
            try? FileManager.default.removeItem(at: storeURL)
            let related = [
                storeURL.appendingPathExtension("wal"),
                storeURL.appendingPathExtension("shm")
            ]
            for url in related {
                try? FileManager.default.removeItem(at: url)
            }
            return try ModelContainer(for: schema, configurations: [configuration])
        }
    }
}
