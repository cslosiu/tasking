import Foundation
import SwiftData

@Model
final class Milestone {
    @Attribute(.unique) var id: UUID
    var name: String
    var date: Date
    var project: Project?

    init(
        id: UUID = UUID(),
        name: String,
        date: Date,
        project: Project? = nil
    ) {
        self.id = id
        self.name = name
        self.date = date
        self.project = project
    }
}
