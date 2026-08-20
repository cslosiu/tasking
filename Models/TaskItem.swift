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
    /// Newline-separated assignee names for reliable SwiftData persistence.
    var assigneeNamesRaw: String

    @Relationship(deleteRule: .cascade, inverse: \TaskDependency.dependent)
    var dependenciesFrom: [TaskDependency]

    @Relationship(deleteRule: .cascade, inverse: \TaskDependency.prerequisite)
    var dependenciesTo: [TaskDependency]

    var status: TaskStatus {
        get { TaskStatus(rawValue: statusRawValue) ?? .new }
        set { statusRawValue = newValue.rawValue }
    }

    var assignees: [String] {
        get {
            assigneeNamesRaw
                .split(separator: "\n", omittingEmptySubsequences: true)
                .map(String.init)
        }
        set {
            let allowed = Set(project.staff)
            assigneeNamesRaw = newValue
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty && allowed.contains($0) }
                .joined(separator: "\n")
        }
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
        completedAt: Date? = nil,
        assignees: [String] = []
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
        let allowed = Set(project.staff)
        self.assigneeNamesRaw = assignees
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && allowed.contains($0) }
            .joined(separator: "\n")
        self.dependenciesFrom = []
        self.dependenciesTo = []
    }

    func setAssignees(_ names: [String]) {
        assignees = names
    }

    func toggleAssignee(_ name: String) {
        guard project.staff.contains(name) else { return }
        var current = assignees
        if let index = current.firstIndex(of: name) {
            current.remove(at: index)
        } else {
            current.append(name)
        }
        assignees = current
    }
}
