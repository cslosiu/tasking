import SwiftUI
import SwiftData

struct ProjectListView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Project.createdAt, order: .reverse) private var projects: [Project]

    @State private var showingCreateProject = false
    @State private var projectToDelete: Project?
    @State private var showingDeleteAlert = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(projects) { project in
                    NavigationLink {
                        TaskListView(project: project)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(project.name)
                                .font(.body.weight(.semibold))
                            projectSubtitle(for: project)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .onDelete(perform: requestDeleteProjects)
            }
            .navigationTitle("Projects")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingCreateProject = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Add Project")
                }
            }
            .adaptiveSheet(isPresented: $showingCreateProject) {
                NavigationStack {
                    CreateProjectView()
                }
            }
            .alert("Delete this project?", isPresented: $showingDeleteAlert) {
                Button("Cancel", role: .cancel) {
                    projectToDelete = nil
                }
                Button("Delete", role: .destructive) {
                    if let projectToDelete {
                        modelContext.delete(projectToDelete)
                    }
                    projectToDelete = nil
                }
            } message: {
                Text("This action cannot be undone.")
            }
        }
    }

    private func projectSubtitle(for project: Project) -> Text {
        var parts: [String] = []
        if !project.clientName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            parts.append(project.clientName)
        }
        if let dueDate = project.dueDate {
            parts.append("Due \(dueDate.formatted(date: .abbreviated, time: .omitted))")
        }
        if !project.staff.isEmpty {
            parts.append("\(project.staff.count) staff")
        }
        if !project.milestones.isEmpty {
            parts.append("\(project.milestones.count) milestones")
        }
        return Text(parts.isEmpty ? "No details yet" : parts.joined(separator: " · "))
    }

    private func requestDeleteProjects(at offsets: IndexSet) {
        if let index = offsets.first {
            projectToDelete = projects[index]
            showingDeleteAlert = true
        }
    }
}

private struct DraftMilestone: Identifiable {
    let id = UUID()
    var name: String
    var date: Date
}

private struct CreateProjectView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var projectName = ""
    @State private var remarks = ""
    @State private var clientName = ""
    @State private var clientRemarks = ""
    @State private var hasDueDate = false
    @State private var dueDate = Date.now
    @State private var staff: [String] = []
    @State private var newStaffName = ""
    @State private var milestones: [DraftMilestone] = []
    @State private var newMilestoneName = ""
    @State private var newMilestoneDate = Date.now
    @State private var milestoneErrorMessage: String?
    @State private var createErrorMessage: String?

    var body: some View {
        Form {
            Section("Project") {
                TextField("Project name", text: $projectName)
                multiLineEditor(title: "Remarks", text: $remarks)
            }

            Section("Client") {
                TextField("Client name", text: $clientName)
                multiLineEditor(title: "Client remarks", text: $clientRemarks)
            }

            Section("Schedule") {
                Toggle("Has Due Date", isOn: $hasDueDate)
                if hasDueDate {
                    DatePicker("Due Date", selection: $dueDate, displayedComponents: [.date])
                        .onChange(of: dueDate) { _, newValue in
                            clampDraftMilestones(to: newValue)
                        }
                }
            }

            Section("Staff") {
                if staff.isEmpty {
                    Text("No staff members")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(staff, id: \.self) { member in
                        Text(member)
                    }
                    .onDelete { offsets in
                        staff.remove(atOffsets: offsets)
                    }
                }

                HStack {
                    TextField("Person name", text: $newStaffName)
                    Button("Add") { addStaff() }
                        .disabled(newStaffName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }

            Section("Milestones") {
                if milestones.isEmpty {
                    Text("No milestones")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach($milestones) { $milestone in
                        VStack(alignment: .leading, spacing: 8) {
                            TextField("Milestone name", text: $milestone.name)
                            DatePicker(
                                "Date",
                                selection: $milestone.date,
                                displayedComponents: [.date]
                            )
                            .onChange(of: milestone.date) { _, newValue in
                                milestone.date = clampedDate(newValue)
                            }
                        }
                    }
                    .onDelete { offsets in
                        milestones.remove(atOffsets: offsets)
                    }
                }

                TextField("Milestone name", text: $newMilestoneName)
                DatePicker(
                    "Milestone date",
                    selection: $newMilestoneDate,
                    displayedComponents: [.date]
                )
                Button("Add Milestone") { addMilestone() }
                    .disabled(newMilestoneName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .navigationTitle("Add Project")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Create") { createProject() }
                    .disabled(projectName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .alert("Cannot add milestone", isPresented: milestoneErrorPresented) {
            Button("Cancel", role: .cancel) {
                milestoneErrorMessage = nil
            }
        } message: {
            Text(milestoneErrorMessage ?? "")
        }
        .alert("Cannot create project", isPresented: createErrorPresented) {
            Button("Cancel", role: .cancel) {
                createErrorMessage = nil
            }
        } message: {
            Text(createErrorMessage ?? "")
        }
    }

    private var createErrorPresented: Binding<Bool> {
        Binding(
            get: { createErrorMessage != nil },
            set: { if !$0 { createErrorMessage = nil } }
        )
    }

    private var milestoneErrorPresented: Binding<Bool> {
        Binding(
            get: { milestoneErrorMessage != nil },
            set: { if !$0 { milestoneErrorMessage = nil } }
        )
    }

    @ViewBuilder
    private func multiLineEditor(title: String, text: Binding<String>) -> some View {
        VStack(alignment: .leading) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            TextEditor(text: text)
                .frame(minHeight: 100)
        }
    }

    private func addStaff() {
        let trimmed = newStaffName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard !staff.contains(trimmed) else {
            newStaffName = ""
            return
        }
        staff.append(trimmed)
        newStaffName = ""
    }

    private func addMilestone() {
        let trimmed = newMilestoneName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if hasDueDate,
           Calendar.current.startOfDay(for: newMilestoneDate) > Calendar.current.startOfDay(for: dueDate) {
            milestoneErrorMessage = "Milestone date cannot be after the project due date."
            return
        }

        milestones.append(
            DraftMilestone(
                name: trimmed,
                date: clampedDate(newMilestoneDate)
            )
        )
        newMilestoneName = ""
        newMilestoneDate = clampedDate(.now)
    }

    private func clampedDate(_ date: Date) -> Date {
        let day = Calendar.current.startOfDay(for: date)
        guard hasDueDate else { return day }
        let dueDay = Calendar.current.startOfDay(for: dueDate)
        return min(day, dueDay)
    }

    private func clampDraftMilestones(to due: Date) {
        let dueDay = Calendar.current.startOfDay(for: due)
        for index in milestones.indices where milestones[index].date > dueDay {
            milestones[index].date = dueDay
        }
        if newMilestoneDate > dueDay {
            newMilestoneDate = dueDay
        }
    }

    private func createProject() {
        let trimmed = projectName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        let project = Project(
            name: trimmed,
            clientName: clientName.trimmingCharacters(in: .whitespacesAndNewlines),
            clientRemarks: clientRemarks.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : clientRemarks,
            staff: staff,
            dueDate: hasDueDate ? Calendar.current.startOfDay(for: dueDate) : nil,
            remarks: remarks.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : remarks
        )
        modelContext.insert(project)

        for draft in milestones.sorted(by: { $0.date < $1.date }) {
            let name = draft.name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty else { continue }
            let milestone = project.addMilestone(name: name, date: draft.date)
            modelContext.insert(milestone)
        }

        do {
            try modelContext.save()
            dismiss()
        } catch {
            createErrorMessage = error.localizedDescription
        }
    }
}
