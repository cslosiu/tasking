import Foundation

enum TaskStateError: LocalizedError, Equatable {
    case unmetPrerequisites([String])
    case invalidTransition(from: TaskStatus, to: TaskStatus)

    var errorDescription: String? {
        switch self {
        case .unmetPrerequisites(let tasks):
            return "Cannot start task, pending prerequisites: \(tasks.joined(separator: ", "))"
        case .invalidTransition(let from, let to):
            return "Invalid transition from \(from.rawValue) to \(to.rawValue)."
        }
    }
}

struct TaskStateService {
    func unmetPrerequisites(for task: TaskItem) -> [TaskItem] {
        task.dependenciesFrom
            .map(\.prerequisite)
            .filter { $0.status != .done }
    }

    func canStart(_ task: TaskItem) -> Bool {
        unmetPrerequisites(for: task).isEmpty
    }

    mutating func start(_ task: TaskItem, at date: Date = .now) throws {
        guard task.status == .new || task.status == .blocked else {
            throw TaskStateError.invalidTransition(from: task.status, to: .inProgress)
        }

        let unmet = unmetPrerequisites(for: task)
        if !unmet.isEmpty {
            task.status = .blocked
            throw TaskStateError.unmetPrerequisites(unmet.map(\.title))
        }

        task.status = .inProgress
        task.startedAt = date
    }

    mutating func complete(_ task: TaskItem, at date: Date = .now) throws {
        guard task.status == .inProgress else {
            throw TaskStateError.invalidTransition(from: task.status, to: .done)
        }

        task.status = .done
        task.completedAt = date
    }

    mutating func refreshBlockedState(_ task: TaskItem) {
        guard task.status == .new || task.status == .blocked else { return }
        task.status = canStart(task) ? .new : .blocked
    }

    mutating func refreshAllBlockedStates(in tasks: [TaskItem]) {
        var incomingCount: [UUID: Int] = [:]
        var outgoing: [UUID: [TaskItem]] = [:]

        for task in tasks {
            incomingCount[task.id] = task.dependenciesFrom.count
            outgoing[task.id] = []
        }

        for task in tasks {
            for dependency in task.dependenciesFrom {
                outgoing[dependency.prerequisite.id, default: []].append(task)
            }
        }

        var queue = tasks.filter { incomingCount[$0.id, default: 0] == 0 }
        var visited = Set<UUID>()

        while !queue.isEmpty {
            let current = queue.removeFirst()
            guard visited.insert(current.id).inserted else { continue }

            refreshBlockedState(current)

            for next in outgoing[current.id, default: []] {
                incomingCount[next.id, default: 1] -= 1
                if incomingCount[next.id, default: 0] == 0 {
                    queue.append(next)
                }
            }
        }

        for task in tasks where !visited.contains(task.id) {
            refreshBlockedState(task)
        }
    }

    mutating func revertToInProgress(_ task: TaskItem) throws {
        guard task.status == .done else {
            throw TaskStateError.invalidTransition(from: task.status, to: .inProgress)
        }

        task.status = .inProgress
        task.completedAt = nil
        refreshDependentsAfterPrerequisiteChange(from: task)
    }

    mutating func refreshDependentsAfterPrerequisiteChange(from task: TaskItem) {
        var queue: [TaskItem] = task.dependenciesTo.map(\.dependent)
        var visited = Set<UUID>()

        while !queue.isEmpty {
            let current = queue.removeFirst()
            if !visited.insert(current.id).inserted {
                continue
            }

            if current.status == .new || current.status == .blocked {
                refreshBlockedState(current)
            } else if current.status == .inProgress, !canStart(current) {
                current.status = .blocked
            }

            queue.append(contentsOf: current.dependenciesTo.map(\.dependent))
        }
    }
}
