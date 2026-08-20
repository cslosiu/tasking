import Foundation
import SwiftData

@Model
final class Project {
    @Attribute(.unique) var id: UUID
    var name: String
    var createdAt: Date

    var clientName: String
    var clientRemarks: String?
    /// Newline-separated staff names for reliable SwiftData persistence.
    var staffNamesRaw: String
    var dueDate: Date?
    var remarks: String?

    @Relationship(deleteRule: .cascade, inverse: \TaskItem.project)
    var tasks: [TaskItem]

    @Relationship(deleteRule: .cascade, inverse: \Milestone.project)
    var milestones: [Milestone]

    var staff: [String] {
        get {
            staffNamesRaw
                .split(separator: "\n", omittingEmptySubsequences: true)
                .map(String.init)
        }
        set {
            staffNamesRaw = newValue
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
                .joined(separator: "\n")
        }
    }

    var orderedMilestones: [Milestone] {
        milestones.sorted { lhs, rhs in
            if lhs.date != rhs.date {
                return lhs.date < rhs.date
            }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    init(
        id: UUID = UUID(),
        name: String,
        createdAt: Date = .now,
        clientName: String = "",
        clientRemarks: String? = nil,
        staff: [String] = [],
        dueDate: Date? = nil,
        remarks: String? = nil
    ) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.clientName = clientName
        self.clientRemarks = clientRemarks
        self.staffNamesRaw = staff
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: "\n")
        self.dueDate = dueDate
        self.remarks = remarks
        self.tasks = []
        self.milestones = []
    }

    func clampedMilestoneDate(_ date: Date) -> Date {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: date)
        guard let dueDate else { return day }
        let dueDay = calendar.startOfDay(for: dueDate)
        return min(day, dueDay)
    }

    func applyDueDate(_ newDueDate: Date?) {
        dueDate = newDueDate.map { Calendar.current.startOfDay(for: $0) }
        guard let dueDate else { return }
        for milestone in milestones where milestone.date > dueDate {
            milestone.date = dueDate
        }
    }

    func addMilestone(name: String, date: Date) -> Milestone {
        let milestone = Milestone(
            name: name,
            date: clampedMilestoneDate(date),
            project: self
        )
        milestones.append(milestone)
        return milestone
    }

    func addStaffMember(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var current = staff
        guard !current.contains(trimmed) else { return }
        current.append(trimmed)
        staff = current
    }

    func removeStaffMember(_ name: String) {
        staff = staff.filter { $0 != name }
        for task in tasks {
            task.assignees = task.assignees.filter { $0 != name }
        }
    }
}
