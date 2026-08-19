import Foundation

enum DependencyValidationError: LocalizedError, Equatable {
    case sameTask
    case duplicateDependency
    case circularDependency

    var errorDescription: String? {
        switch self {
        case .sameTask:
            return "A task cannot depend on itself."
        case .duplicateDependency:
            return "This dependency already exists."
        case .circularDependency:
            return "This dependency creates a circular dependency."
        }
    }
}

struct DependencyValidator {
    func validateCanCreate(prerequisite: TaskItem, dependent: TaskItem) throws {
        if prerequisite.id == dependent.id {
            throw DependencyValidationError.sameTask
        }

        if dependent.dependenciesFrom.contains(where: { $0.prerequisite.id == prerequisite.id }) {
            throw DependencyValidationError.duplicateDependency
        }

        if hasPath(from: dependent, to: prerequisite) {
            throw DependencyValidationError.circularDependency
        }
    }

    @discardableResult
    func createDependency(prerequisite: TaskItem, dependent: TaskItem) throws -> TaskDependency {
        try validateCanCreate(prerequisite: prerequisite, dependent: dependent)
        return TaskDependency(prerequisite: prerequisite, dependent: dependent)
    }

    func hasPath(from source: TaskItem, to target: TaskItem) -> Bool {
        if source.id == target.id {
            return true
        }

        var visited = Set<UUID>()
        var queue: [TaskItem] = [source]

        while !queue.isEmpty {
            let current = queue.removeFirst()
            if !visited.insert(current.id).inserted {
                continue
            }

            let nextTasks = current.dependenciesTo.map(\.dependent)
            if nextTasks.contains(where: { $0.id == target.id }) {
                return true
            }
            queue.append(contentsOf: nextTasks)
        }

        return false
    }
}
