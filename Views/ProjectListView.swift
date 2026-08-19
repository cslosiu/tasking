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
                    NavigationLink(project.name) {
                        TaskListView(project: project)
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
            .sheet(isPresented: $showingCreateProject) {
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

    private func requestDeleteProjects(at offsets: IndexSet) {
        if let index = offsets.first {
            projectToDelete = projects[index]
            showingDeleteAlert = true
        }
    }
}

private struct CreateProjectView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var projectName = ""

    var body: some View {
        Form {
            Section("New Project") {
                TextField("Project name", text: $projectName)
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
    }

    private func createProject() {
        let trimmed = projectName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        modelContext.insert(Project(name: trimmed))
        dismiss()
    }
}
