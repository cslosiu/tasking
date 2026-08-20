import SwiftUI
import SwiftData

struct ProjectDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var project: Project

    @State private var hasDueDate = false
    @State private var newStaffName = ""
    @State private var newMilestoneName = ""
    @State private var newMilestoneDate = Date.now
    @State private var milestoneErrorMessage: String?

    var body: some View {
        Form {
            Section("Project") {
                TextField("Project name", text: $project.name)
                multiLineEditor(title: "Remarks", text: remarksBinding)
            }

            Section("Client") {
                TextField("Client name", text: $project.clientName)
                multiLineEditor(title: "Client remarks", text: clientRemarksBinding)
            }

            Section("Schedule") {
                Toggle("Has Due Date", isOn: $hasDueDate)
                    .onChange(of: hasDueDate) { _, isOn in
                        if isOn {
                            project.applyDueDate(project.dueDate ?? .now)
                        } else {
                            project.applyDueDate(nil)
                        }
                    }
                if hasDueDate {
                    DatePicker(
                        "Due Date",
                        selection: dueDateBinding,
                        displayedComponents: [.date]
                    )
                }
            }

            Section("Staff") {
                if project.staff.isEmpty {
                    Text("No staff members")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(project.staff, id: \.self) { member in
                        Text(member)
                    }
                    .onDelete(perform: removeStaff)
                }

                HStack {
                    TextField("Person name", text: $newStaffName)
                    Button("Add") { addStaff() }
                        .disabled(newStaffName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }

            Section("Milestones") {
                if project.orderedMilestones.isEmpty {
                    Text("No milestones")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(project.orderedMilestones, id: \.id) { milestone in
                        VStack(alignment: .leading, spacing: 8) {
                            TextField("Milestone name", text: Binding(
                                get: { milestone.name },
                                set: { milestone.name = $0 }
                            ))
                            DatePicker(
                                "Date",
                                selection: Binding(
                                    get: { milestone.date },
                                    set: { newValue in
                                        if let dueDate = project.dueDate,
                                           Calendar.current.startOfDay(for: newValue) > Calendar.current.startOfDay(for: dueDate) {
                                            milestoneErrorMessage = "Milestone date cannot be after the project due date."
                                            milestone.date = project.clampedMilestoneDate(newValue)
                                        } else {
                                            milestone.date = project.clampedMilestoneDate(newValue)
                                        }
                                    }
                                ),
                                displayedComponents: [.date]
                            )
                        }
                    }
                    .onDelete(perform: removeMilestones)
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
        .navigationTitle("Project Details")
        .onAppear {
            hasDueDate = project.dueDate != nil
            newMilestoneDate = project.clampedMilestoneDate(.now)
        }
        .alert("Cannot add milestone", isPresented: milestoneErrorPresented) {
            Button("Cancel", role: .cancel) {
                milestoneErrorMessage = nil
            }
        } message: {
            Text(milestoneErrorMessage ?? "")
        }
    }

    private var remarksBinding: Binding<String> {
        Binding(
            get: { project.remarks ?? "" },
            set: { project.remarks = $0.isEmpty ? nil : $0 }
        )
    }

    private var clientRemarksBinding: Binding<String> {
        Binding(
            get: { project.clientRemarks ?? "" },
            set: { project.clientRemarks = $0.isEmpty ? nil : $0 }
        )
    }

    private var dueDateBinding: Binding<Date> {
        Binding(
            get: { project.dueDate ?? .now },
            set: { project.applyDueDate($0) }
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
        guard !project.staff.contains(trimmed) else {
            newStaffName = ""
            return
        }
        project.addStaffMember(trimmed)
        newStaffName = ""
    }

    private func removeStaff(at offsets: IndexSet) {
        let names = offsets.map { project.staff[$0] }
        for name in names {
            project.removeStaffMember(name)
        }
    }

    private func addMilestone() {
        let trimmed = newMilestoneName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        if let dueDate = project.dueDate,
           Calendar.current.startOfDay(for: newMilestoneDate) > Calendar.current.startOfDay(for: dueDate) {
            milestoneErrorMessage = "Milestone date cannot be after the project due date."
            return
        }

        let milestone = project.addMilestone(name: trimmed, date: newMilestoneDate)
        modelContext.insert(milestone)
        newMilestoneName = ""
        newMilestoneDate = project.clampedMilestoneDate(.now)
    }

    private func removeMilestones(at offsets: IndexSet) {
        let items = offsets.map { project.orderedMilestones[$0] }
        for item in items {
            modelContext.delete(item)
        }
    }
}
