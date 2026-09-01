import SwiftUI
import SwiftData

struct TaskDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Bindable var task: TaskItem

    @State private var showingDependencyEditor = false
    @State private var errorMessage: String?
    @State private var showingRevertAlert = false
    @State private var showingDeleteAlert = false
    @State private var hasDueDate = false

    private var prerequisites: [TaskItem] {
        task.dependenciesFrom.map(\.prerequisite)
    }

    var body: some View {
        Form {
            Section("Task") {
                TextField("Title", text: $task.title)
                VStack(alignment: .leading) {
                    Text("Notes")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: notesBinding)
                        .frame(minHeight: 120)
                }
                Picker("Priority", selection: $task.priority) {
                    ForEach(TaskPriorityOption.allCases, id: \.rawValue) { option in
                        Text(option.displayName)
                            .foregroundStyle(option.color)
                            .tag(option.rawValue)
                    }
                }
                Toggle("Has Due Date", isOn: $hasDueDate)
                    .onChange(of: hasDueDate) { _, isOn in
                        if isOn {
                            task.dueDate = task.dueDate ?? .now
                        } else {
                            task.dueDate = nil
                        }
                    }
                if hasDueDate {
                    DatePicker(
                        "Due Date",
                        selection: dueDateBinding,
                        displayedComponents: [.date]
                    )
                }
                Picker("Status", selection: Binding(
                    get: { task.status },
                    set: { _ in }
                )) {
                    ForEach(TaskStatus.allCases, id: \.self) { status in
                        Text(status.displayName).tag(status)
                    }
                }
                .disabled(true)
            }

            Section("Assignees") {
                if task.project.staff.isEmpty {
                    Text("Add staff members in Project Details first.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(task.project.staff, id: \.self) { member in
                        Button {
                            task.toggleAssignee(member)
                        } label: {
                            HStack {
                                Text(member)
                                    .foregroundStyle(.primary)
                                Spacer()
                                if task.assignees.contains(member) {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.tint)
                                }
                            }
                        }
                    }
                }
            }

            Section("Prerequisites") {
                if prerequisites.isEmpty {
                    Text("No prerequisites")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(prerequisites, id: \.id) { prerequisite in
                        Text("\(prerequisite.title) (\(prerequisite.status.displayName))")
                    }
                    .onDelete(perform: removePrerequisites)
                }

                Button("Edit Dependencies") {
                    showingDependencyEditor = true
                }
            }

            Section("Actions") {
                if canShowStartSection {
                    if unmetPrerequisites.isEmpty {
                        Button("Start Task") { startTask() }
                    } else {
                        Text(startBlockedMessage)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                if canShowComplete {
                    Button("Complete Task") { completeTask() }
                }
                if canShowRevert {
                    Button("Revert to In Progress", role: .destructive) {
                        showingRevertAlert = true
                    }
                }
            }

            Section {
                Button("Delete Task", role: .destructive) {
                    showingDeleteAlert = true
                }
            }
        }
        .navigationTitle(task.title)
        .onAppear {
            hasDueDate = task.dueDate != nil
            task.priority = min(max(task.priority, 0), 3)
        }
        .adaptiveSheet(isPresented: $showingDependencyEditor) {
            NavigationStack {
                DependencyEditorView(task: task)
            }
        }
        .alert("Revert completed task?", isPresented: $showingRevertAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Revert", role: .destructive) { revertTask() }
        } message: {
            Text("This may block dependent tasks again if prerequisites become incomplete.")
        }
        .alert("Delete this task?", isPresented: $showingDeleteAlert) {
            Button("Cancel", role: .cancel) {}
            Button("Delete", role: .destructive) { deleteTask() }
        } message: {
            Text("This action cannot be undone.")
        }
        .alert("Action failed", isPresented: errorPresented, actions: {
            Button("OK") { errorMessage = nil }
        }, message: {
            Text(errorMessage ?? "")
        })
    }

    private var errorPresented: Binding<Bool> {
        Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )
    }

    private var notesBinding: Binding<String> {
        Binding(
            get: { task.notes ?? "" },
            set: { task.notes = $0.isEmpty ? nil : $0 }
        )
    }

    private var dueDateBinding: Binding<Date> {
        Binding(
            get: { task.dueDate ?? .now },
            set: { task.dueDate = $0 }
        )
    }

    private var canShowStartSection: Bool {
        task.status == .new || task.status == .blocked
    }

    private var unmetPrerequisites: [TaskItem] {
        TaskStateService().unmetPrerequisites(for: task)
    }

    private var startBlockedMessage: String {
        let titles = unmetPrerequisites.map(\.title).joined(separator: ", ")
        return "Cannot start until these tasks are completed: \(titles)"
    }

    private var canShowComplete: Bool {
        task.status == .inProgress
    }

    private var canShowRevert: Bool {
        task.status == .done
    }

    private func startTask() {
        var service = TaskStateService()
        do {
            try service.start(task)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func completeTask() {
        var service = TaskStateService()
        do {
            try service.complete(task)
            service.refreshDependentsAfterPrerequisiteChange(from: task)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func revertTask() {
        var service = TaskStateService()
        do {
            try service.revertToInProgress(task)
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func removePrerequisites(at offsets: IndexSet) {
        for index in offsets {
            let prerequisite = prerequisites[index]
            if let edge = task.dependenciesFrom.first(where: { $0.prerequisite.id == prerequisite.id }) {
                modelContext.delete(edge)
            }
        }

        var service = TaskStateService()
        service.refreshBlockedState(task)
    }

    private func deleteTask() {
        modelContext.delete(task)
        dismiss()
    }
}

private enum TaskPriorityOption: Int, CaseIterable {
    case none = 0
    case low = 1
    case high = 2
    case urgent = 3

    var displayName: String {
        switch self {
        case .none: return "None"
        case .low: return "Low"
        case .high: return "High"
        case .urgent: return "Urgent"
        }
    }

    var color: Color {
        switch self {
        case .none: return .primary
        case .low: return .blue
        case .high: return .orange
        case .urgent: return .red
        }
    }
}
