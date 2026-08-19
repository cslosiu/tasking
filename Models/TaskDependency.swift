import Foundation
import SwiftData

@Model
final class TaskDependency {
    @Attribute(.unique) var id: UUID
    var prerequisite: TaskItem
    var dependent: TaskItem
    var createdAt: Date

    init(
        id: UUID = UUID(),
        prerequisite: TaskItem,
        dependent: TaskItem,
        createdAt: Date = .now
    ) {
        self.id = id
        self.prerequisite = prerequisite
        self.dependent = dependent
        self.createdAt = createdAt
    }
}
