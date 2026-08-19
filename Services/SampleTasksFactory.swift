import Foundation
import SwiftData

enum SampleTasksFactory {
    static func createOverseasBusinessTrip(in project: Project, context: ModelContext) {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: .now)

        func dayOffset(_ days: Int) -> Date {
            calendar.date(byAdding: .day, value: days, to: today) ?? today
        }

        let confirmDates = makeTask(
            project: project,
            title: "Confirm trip dates",
            notes: "Align travel window with the host office and internal stakeholders.",
            priority: 2,
            dueDate: dayOffset(2),
            createdAt: dayOffset(-7)
        )
        let bookFlights = makeTask(
            project: project,
            title: "Book flights",
            notes: "Reserve round-trip tickets to Tokyo with flexible change policy.",
            priority: 3,
            dueDate: dayOffset(5),
            createdAt: dayOffset(-6)
        )
        let applyVisa = makeTask(
            project: project,
            title: "Apply for business visa",
            notes: "Submit visa application using confirmed flight itinerary.",
            priority: 3,
            dueDate: dayOffset(10),
            createdAt: dayOffset(-5)
        )
        let bookHotel = makeTask(
            project: project,
            title: "Book hotel",
            notes: "Stay near client office; include breakfast and late checkout.",
            priority: 2,
            dueDate: dayOffset(8),
            createdAt: dayOffset(-5)
        )
        let prepareDeck = makeTask(
            project: project,
            title: "Prepare presentation deck",
            notes: "Finalize Q3 roadmap slides and demo script.",
            priority: 2,
            dueDate: dayOffset(12),
            createdAt: dayOffset(-4)
        )
        let scheduleMeetings = makeTask(
            project: project,
            title: "Schedule client meetings",
            notes: "Coordinate with local partner for 3 onsite sessions.",
            priority: 3,
            dueDate: dayOffset(14),
            createdAt: dayOffset(-3)
        )
        let orderCards = makeTask(
            project: project,
            title: "Order business cards",
            notes: "Print bilingual cards for client meetings.",
            priority: 1,
            dueDate: dayOffset(9),
            createdAt: dayOffset(-3)
        )
        let exchangeCurrency = makeTask(
            project: project,
            title: "Exchange currency",
            notes: "Prepare JPY cash for transport and incidentals.",
            priority: 1,
            dueDate: dayOffset(18),
            createdAt: dayOffset(-2)
        )
        let packLuggage = makeTask(
            project: project,
            title: "Pack luggage",
            notes: "Include adapters, meeting outfits, and printed handouts.",
            priority: 2,
            dueDate: dayOffset(20),
            createdAt: dayOffset(-1)
        )
        let airportTransfer = makeTask(
            project: project,
            title: "Arrange airport transfer",
            notes: "Book car service from Narita to hotel.",
            priority: 2,
            dueDate: dayOffset(21),
            createdAt: dayOffset(-1)
        )
        let attendMeetings = makeTask(
            project: project,
            title: "Attend client meetings",
            notes: "Execute onsite agenda and capture action items.",
            priority: 3,
            dueDate: dayOffset(24),
            createdAt: dayOffset(0)
        )
        let submitExpenses = makeTask(
            project: project,
            title: "Submit expense report",
            notes: "Upload receipts and trip summary within policy deadline.",
            priority: 2,
            dueDate: dayOffset(30),
            createdAt: dayOffset(0)
        )

        let allTasks = [
            confirmDates, bookFlights, applyVisa, bookHotel, prepareDeck,
            scheduleMeetings, orderCards, exchangeCurrency, packLuggage,
            airportTransfer, attendMeetings, submitExpenses
        ]
        allTasks.forEach { context.insert($0) }

        let dependencies: [(TaskItem, TaskItem)] = [
            (confirmDates, bookFlights),
            (bookFlights, applyVisa),
            (bookFlights, bookHotel),
            (confirmDates, prepareDeck),
            (bookHotel, scheduleMeetings),
            (prepareDeck, scheduleMeetings),
            (confirmDates, orderCards),
            (bookFlights, exchangeCurrency),
            (applyVisa, packLuggage),
            (bookFlights, packLuggage),
            (packLuggage, airportTransfer),
            (scheduleMeetings, attendMeetings),
            (airportTransfer, attendMeetings),
            (attendMeetings, submitExpenses)
        ]

        for (prerequisite, dependent) in dependencies {
            context.insert(TaskDependency(prerequisite: prerequisite, dependent: dependent))
        }

        var stateService = TaskStateService()
        stateService.refreshAllBlockedStates(in: allTasks)
    }

    private static func makeTask(
        project: Project,
        title: String,
        notes: String,
        priority: Int,
        dueDate: Date,
        createdAt: Date
    ) -> TaskItem {
        TaskItem(
            project: project,
            title: title,
            notes: notes,
            status: .new,
            priority: priority,
            dueDate: dueDate,
            createdAt: createdAt
        )
    }
}
