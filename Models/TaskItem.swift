import Foundation
import SwiftData

@Model
final class TaskItem {
    @Attribute(.unique) var id: UUID

    var project: Project
    var title: String
    var notes: String?
    private var statusRawValue: String
    var priority: Int
    var dueDate: Date?
    var createdAt: Date
    var startedAt: Date?
    var completedAt: Date?

    @Relationship(deleteRule: .cascade, inverse: \TaskDependency.dependent)
    var dependenciesFrom: [TaskDependency]

    @Relationship(deleteRule: .cascade, inverse: \TaskDependency.prerequisite)
    var dependenciesTo: [TaskDependency]

    var status: TaskStatus {
        get { TaskStatus(rawValue: statusRawValue) ?? .new }
        set { statusRawValue = newValue.rawValue }
    }

    init(
        id: UUID = UUID(),
        project: Project,
        title: String,
        notes: String? = nil,
        status: TaskStatus = .new,
        priority: Int = 0,
        dueDate: Date? = nil,
        createdAt: Date = .now,
        startedAt: Date? = nil,
        completedAt: Date? = nil
    ) {
        self.id = id
        self.project = project
        self.title = title
        self.notes = notes
        self.statusRawValue = status.rawValue
        self.priority = priority
        self.dueDate = dueDate
        self.createdAt = createdAt
        self.startedAt = startedAt
        self.completedAt = completedAt
        self.dependenciesFrom = []
        self.dependenciesTo = []
    }
}
