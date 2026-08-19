import SwiftUI
import SwiftData

struct DependencyEditorView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @Bindable var task: TaskItem
    @Query private var allProjectTasks: [TaskItem]

    @State private var searchText = ""
    @State private var errorMessage: String?

    init(task: TaskItem) {
        self.task = task
        let projectID = task.project.id
        _allProjectTasks = Query(
            filter: #Predicate<TaskItem> { item in
                item.project.id == projectID
            },
            sort: [SortDescriptor(\TaskItem.createdAt, order: .reverse)]
        )
    }

    var body: some View {
        List {
            ForEach(filteredCandidates, id: \.id) { candidate in
                HStack {
                    VStack(alignment: .leading) {
                        Text(candidate.title)
                        Text(candidate.status.displayName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Add") {
                        addDependency(prerequisite: candidate)
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(isAlreadyPrerequisite(candidate))
                }
            }
        }
        .searchable(text: $searchText)
        .navigationTitle("Edit Dependencies")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Done") { dismiss() }
            }
        }
        .alert("Cannot add dependency", isPresented: errorPresented, actions: {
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

    private var filteredCandidates: [TaskItem] {
        allProjectTasks
            .filter { $0.id != task.id }
            .filter {
                searchText.isEmpty ||
                $0.title.localizedCaseInsensitiveContains(searchText)
            }
    }

    private func isAlreadyPrerequisite(_ candidate: TaskItem) -> Bool {
        task.dependenciesFrom.contains(where: { $0.prerequisite.id == candidate.id })
    }

    private func addDependency(prerequisite: TaskItem) {
        let validator = DependencyValidator()
        do {
            let edge = try validator.createDependency(prerequisite: prerequisite, dependent: task)
            modelContext.insert(edge)
            var service = TaskStateService()
            service.refreshBlockedState(task)
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
