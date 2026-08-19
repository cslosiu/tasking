import Foundation

enum TaskStatus: String, Codable, CaseIterable {
    case new
    case inProgress
    case done
    case blocked

    var displayName: String {
        switch self {
        case .new: return "New"
        case .inProgress: return "In Progress"
        case .done: return "Done"
        case .blocked: return "Blocked"
        }
    }
}
