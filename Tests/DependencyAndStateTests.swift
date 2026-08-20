import XCTest
import SwiftData
@testable import tasking

final class DependencyAndStateTests: XCTestCase {
    private var container: ModelContainer!
    private var context: ModelContext!

    override func setUpWithError() throws {
        let schema = Schema([Project.self, TaskItem.self, TaskDependency.self, Milestone.self])
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        container = try ModelContainer(for: schema, configurations: [configuration])
        context = ModelContext(container)
    }

    override func tearDownWithError() throws {
        container = nil
        context = nil
    }

    func testStartBlockedUntilPrerequisiteDone() throws {
        let project = Project(name: "P1")
        let taskA = TaskItem(project: project, title: "A")
        let taskB = TaskItem(project: project, title: "B")
        context.insert(project)
        context.insert(taskA)
        context.insert(taskB)

        let edge = TaskDependency(prerequisite: taskA, dependent: taskB)
        context.insert(edge)

        var service = TaskStateService()
        XCTAssertThrowsError(try service.start(taskB))
        XCTAssertEqual(taskB.status, .blocked)

        taskA.status = .done
        XCTAssertNoThrow(try service.start(taskB))
        XCTAssertEqual(taskB.status, .inProgress)
    }

    func testRevertDoneToInProgressBlocksDependentTasks() throws {
        let project = Project(name: "P1")
        let taskA = TaskItem(project: project, title: "A", status: .done)
        let taskB = TaskItem(project: project, title: "B", status: .inProgress)
        context.insert(project)
        context.insert(taskA)
        context.insert(taskB)
        context.insert(TaskDependency(prerequisite: taskA, dependent: taskB))

        var service = TaskStateService()
        XCTAssertNoThrow(try service.revertToInProgress(taskA))
        XCTAssertEqual(taskA.status, .inProgress)
        XCTAssertEqual(taskB.status, .blocked)
    }

    func testCycleValidationRejectsReverseEdge() throws {
        let project = Project(name: "P1")
        let taskA = TaskItem(project: project, title: "A")
        let taskB = TaskItem(project: project, title: "B")
        context.insert(project)
        context.insert(taskA)
        context.insert(taskB)

        let validator = DependencyValidator()
        let firstEdge = try validator.createDependency(prerequisite: taskA, dependent: taskB)
        context.insert(firstEdge)

        XCTAssertThrowsError(
            try validator.validateCanCreate(prerequisite: taskB, dependent: taskA)
        ) { error in
            XCTAssertEqual(error as? DependencyValidationError, .circularDependency)
        }
    }

    func testMultiDependencyRequiresAllDone() throws {
        let project = Project(name: "P1")
        let taskH = TaskItem(project: project, title: "H")
        let taskJ = TaskItem(project: project, title: "J")
        let taskK = TaskItem(project: project, title: "K")
        let taskL = TaskItem(project: project, title: "L")
        context.insert(project)
        context.insert(taskH)
        context.insert(taskJ)
        context.insert(taskK)
        context.insert(taskL)

        context.insert(TaskDependency(prerequisite: taskJ, dependent: taskH))
        context.insert(TaskDependency(prerequisite: taskK, dependent: taskH))
        context.insert(TaskDependency(prerequisite: taskL, dependent: taskH))

        var service = TaskStateService()
        XCTAssertFalse(service.canStart(taskH))
        taskJ.status = .done
        taskK.status = .done
        XCTAssertFalse(service.canStart(taskH))
        taskL.status = .done
        XCTAssertTrue(service.canStart(taskH))
    }

    func testMilestoneCannotExceedProjectDueDate() throws {
        let project = Project(name: "P1")
        context.insert(project)
        project.applyDueDate(Calendar.current.startOfDay(for: .now))

        let later = Calendar.current.date(byAdding: .day, value: 5, to: .now) ?? .now
        let milestone = project.addMilestone(name: "Kickoff", date: later)
        context.insert(milestone)

        XCTAssertEqual(
            Calendar.current.startOfDay(for: milestone.date),
            Calendar.current.startOfDay(for: project.dueDate!)
        )
    }
}
