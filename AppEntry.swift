import SwiftUI
import SwiftData

@main
struct TaskingApp: App {
    var body: some Scene {
        WindowGroup {
            ProjectListView()
        }
        .modelContainer(for: [Project.self, TaskItem.self, TaskDependency.self])
    }
}
