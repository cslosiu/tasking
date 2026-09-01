import SwiftUI
import SwiftData

struct TaskListView: View {
    @Environment(\.modelContext) private var modelContext

    private let project: Project
    @Query private var tasks: [TaskItem]

    @State private var filter: TaskFilter = .all
    @State private var sort: TaskSort = .createdDate
    @State private var showingCreateTask = false
    @State private var showingDependencyGraph = false
    @State private var showingProjectDetails = false
    @State private var taskToDelete: TaskItem?
    @State private var showingDeleteAlert = false

    enum TaskFilter: String, CaseIterable, Identifiable {
        case all
        case available
        case blocked

        var id: String { rawValue }

        var title: String {
            switch self {
            case .all: return "All Tasks"
            case .available: return "Available"
            case .blocked: return "Blocked"
            }
        }

        var icon: String {
            switch self {
            case .all: return "tray.full"
            case .available: return "play.circle"
            case .blocked: return "exclamationmark.triangle"
            }
        }
    }

    enum TaskSort: String, CaseIterable, Identifiable {
        case createdDate
        case dueDate
        case priority

        var id: String { rawValue }

        var title: String {
            switch self {
            case .createdDate: return "Created Date"
            case .dueDate: return "Due Date"
            case .priority: return "Priority"
            }
        }

        var icon: String {
            switch self {
            case .createdDate: return "calendar.badge.clock"
            case .dueDate: return "calendar"
            case .priority: return "flag.fill"
            }
        }
    }

    init(project: Project) {
        self.project = project
        let projectID = project.id
        _tasks = Query(
            filter: #Predicate<TaskItem> { item in
                item.project.id == projectID
            },
            sort: [SortDescriptor(\TaskItem.createdAt, order: .forward)]
        )
    }

    var body: some View {
        List {
            Section("Project") {
                projectSummary
                Button {
                    showingProjectDetails = true
                } label: {
                    Label("Edit Project Details", systemImage: "building.2")
                }
            }

            Section("Tasks") {
                ForEach(displayedTasks) { task in
                    NavigationLink {
                        TaskDetailView(task: task)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(task.title)
                            subtitleView(for: task)
                            if !task.assignees.isEmpty {
                                Text(task.assignees.joined(separator: ", "))
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .onDelete(perform: requestDeleteTasks)
            }
        }
        .navigationTitle(project.name)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingProjectDetails = true
                } label: {
                    Image(systemName: "info.circle")
                }
                .accessibilityLabel("Project Details")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showingCreateTask = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add Task")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Section("Filter") {
                        Picker("Filter", selection: $filter) {
                            ForEach(TaskFilter.allCases) { option in
                                Label(option.title, systemImage: option.icon)
                                    .tag(option)
                            }
                        }
                    }

                    Section("Sort") {
                        Picker("Sort", selection: $sort) {
                            ForEach(TaskSort.allCases) { option in
                                Label(option.title, systemImage: option.icon)
                                    .tag(option)
                            }
                        }
                    }

                    Section {
                        Button {
                            showingDependencyGraph = true
                        } label: {
                            Label("View Task Dependency", systemImage: "point.3.connected.trianglepath.dotted")
                        }
                        Button {
                            showingProjectDetails = true
                        } label: {
                            Label("Project Details", systemImage: "building.2")
                        }
                    }

                    if tasks.isEmpty {
                        Section {
                            Button {
                                SampleTasksFactory.createOverseasBusinessTrip(in: project, context: modelContext)
                            } label: {
                                Label("Create Sample Tasks", systemImage: "sparkles")
                            }
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
                .accessibilityLabel("Menu")
            }
        }
        .adaptiveSheet(isPresented: $showingCreateTask) {
            NavigationStack {
                CreateTaskView(project: project)
            }
        }
        .adaptiveSheet(isPresented: $showingDependencyGraph) {
            TaskDependencyGraphView(tasks: tasks)
        }
        .adaptiveSheet(isPresented: $showingProjectDetails) {
            NavigationStack {
                ProjectDetailView(project: project)
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Done") { showingProjectDetails = false }
                        }
                    }
            }
        }
        .alert("Delete this task?", isPresented: $showingDeleteAlert) {
            Button("Cancel", role: .cancel) {
                taskToDelete = nil
            }
            Button("Delete", role: .destructive) {
                if let taskToDelete {
                    modelContext.delete(taskToDelete)
                }
                taskToDelete = nil
            }
        } message: {
            Text("This action cannot be undone.")
        }
    }

    private var displayedTasks: [TaskItem] {
        sortTasks(filteredTasks)
    }

    @ViewBuilder
    private var projectSummary: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !project.clientName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                labeledRow(title: "Client", value: project.clientName)
            }
            if let dueDate = project.dueDate {
                labeledRow(
                    title: "Due",
                    value: dueDate.formatted(date: .abbreviated, time: .omitted)
                )
            }
            if !project.staff.isEmpty {
                labeledRow(title: "Staff", value: project.staff.joined(separator: ", "))
            }
            if let nextMilestone = project.orderedMilestones.first {
                labeledRow(
                    title: "Next milestone",
                    value: "\(nextMilestone.name) · \(nextMilestone.date.formatted(date: .abbreviated, time: .omitted))"
                )
            }
            if let remarks = project.remarks, !remarks.isEmpty {
                labeledRow(title: "Remarks", value: remarks)
            }
            if project.clientName.isEmpty,
               project.dueDate == nil,
               project.staff.isEmpty,
               project.milestones.isEmpty,
               (project.remarks ?? "").isEmpty {
                Text("No project details yet")
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func labeledRow(title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.subheadline)
        }
    }

    private var filteredTasks: [TaskItem] {
        let service = TaskStateService()
        switch filter {
        case .all:
            return tasks
        case .available:
            return tasks.filter { $0.status != .done && service.canStart($0) }
        case .blocked:
            return tasks.filter { $0.status != .done && !service.canStart($0) }
        }
    }

    private func sortTasks(_ items: [TaskItem]) -> [TaskItem] {
        switch sort {
        case .createdDate:
            return items.sorted { $0.createdAt < $1.createdAt }
        case .dueDate:
            return items.sorted { lhs, rhs in
                switch (lhs.dueDate, rhs.dueDate) {
                case let (left?, right?):
                    return left < right
                case (nil, _?):
                    return false
                case (_?, nil):
                    return true
                case (nil, nil):
                    return lhs.createdAt < rhs.createdAt
                }
            }
        case .priority:
            return items.sorted { lhs, rhs in
                let left = lhs.priority == 0 ? Int.min : lhs.priority
                let right = rhs.priority == 0 ? Int.min : rhs.priority
                if left != right {
                    return left > right
                }
                return lhs.createdAt < rhs.createdAt
            }
        }
    }

    private func subtitleView(for task: TaskItem) -> some View {
        HStack(spacing: 4) {
            Text(task.status.displayName)
            if task.priority != 0 {
                Text("·")
                Text(priorityLabel(task.priority))
                    .foregroundStyle(priorityColor(task.priority))
            }
            if let dueDate = task.dueDate {
                Text("·")
                Text(dueDate.formatted(date: .abbreviated, time: .omitted))
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func requestDeleteTasks(at offsets: IndexSet) {
        if let index = offsets.first {
            taskToDelete = displayedTasks[index]
            showingDeleteAlert = true
        }
    }

    private func priorityLabel(_ value: Int) -> String {
        switch value {
        case 1: return "Low"
        case 2: return "High"
        case 3: return "Urgent"
        default: return "None"
        }
    }

    private func priorityColor(_ value: Int) -> Color {
        switch value {
        case 1: return .blue
        case 2: return .orange
        case 3: return .red
        default: return .secondary
        }
    }
}

private struct CreateTaskView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    let project: Project
    @State private var title = ""
    @State private var notes = ""
    @State private var priority = 0
    @State private var hasDueDate = false
    @State private var dueDate = Date.now
    @State private var selectedAssignees: Set<String> = []

    var body: some View {
        Form {
            Section("New Task") {
                TextField("Title", text: $title)
                VStack(alignment: .leading) {
                    Text("Notes")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    TextEditor(text: $notes)
                        .frame(minHeight: 120)
                }
                Picker("Priority", selection: $priority) {
                    Text("None").tag(0)
                    Text("Low").foregroundStyle(.blue).tag(1)
                    Text("High").foregroundStyle(.orange).tag(2)
                    Text("Urgent").foregroundStyle(.red).tag(3)
                }
                Toggle("Has Due Date", isOn: $hasDueDate)
                if hasDueDate {
                    DatePicker("Due Date", selection: $dueDate, displayedComponents: [.date])
                }
            }

            Section("Assignees") {
                if project.staff.isEmpty {
                    Text("Add staff members in Project Details first.")
                        .foregroundStyle(.secondary)
                } else {
                    ForEach(project.staff, id: \.self) { member in
                        Button {
                            if selectedAssignees.contains(member) {
                                selectedAssignees.remove(member)
                            } else {
                                selectedAssignees.insert(member)
                            }
                        } label: {
                            HStack {
                                Text(member)
                                    .foregroundStyle(.primary)
                                Spacer()
                                if selectedAssignees.contains(member) {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(.tint)
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("Add Task")
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button("Cancel") { dismiss() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("Create") { createTask() }
                    .disabled(title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func createTask() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let task = TaskItem(
            project: project,
            title: trimmed,
            notes: notes.isEmpty ? nil : notes,
            status: .new,
            priority: priority,
            dueDate: hasDueDate ? dueDate : nil,
            assignees: project.staff.filter { selectedAssignees.contains($0) }
        )
        modelContext.insert(task)
        dismiss()
    }
}

private struct TaskGraphNode: Identifiable {
    let id: UUID
    let title: String
    let statusName: String
    let size: CGSize
}

private struct TaskGraphEdge: Identifiable {
    let id: UUID
    let prerequisiteID: UUID
    let dependentID: UUID
}

private enum TaskDependencyGraphLayout {
    static let nodeSize = CGSize(width: 140, height: 56)
    static let horizontalSpacing: CGFloat = 88
    static let verticalSpacing: CGFloat = 28
    static let padding: CGFloat = 32

    static func initialFrames(for tasks: [TaskItem]) -> [UUID: CGRect] {
        guard !tasks.isEmpty else { return [:] }

        var outgoing: [UUID: [UUID]] = [:]
        var incomingCount: [UUID: Int] = [:]

        for task in tasks {
            outgoing[task.id, default: []] = []
            incomingCount[task.id] = 0
        }

        for task in tasks {
            for edge in task.dependenciesTo {
                let dependentID = edge.dependent.id
                outgoing[task.id, default: []].append(dependentID)
                incomingCount[dependentID, default: 0] += 1
            }
        }

        var layers: [UUID: Int] = [:]
        var queue = tasks.filter { incomingCount[$0.id, default: 0] == 0 }.map(\.id)
        for id in queue {
            layers[id] = 0
        }

        var index = 0
        while index < queue.count {
            let current = queue[index]
            index += 1
            let currentLayer = layers[current, default: 0]
            for next in outgoing[current, default: []] {
                layers[next] = max(layers[next, default: 0], currentLayer + 1)
                queue.append(next)
            }
        }

        for task in tasks where layers[task.id] == nil {
            layers[task.id] = 0
        }

        let maxLayer = layers.values.max() ?? 0
        var grouped: [[TaskItem]] = Array(repeating: [], count: maxLayer + 1)
        for task in tasks {
            grouped[layers[task.id, default: 0]].append(task)
        }

        for layerIndex in grouped.indices {
            grouped[layerIndex].sort {
                if $0.createdAt != $1.createdAt {
                    return $0.createdAt < $1.createdAt
                }
                return $0.title.localizedCaseInsensitiveCompare($1.title) == .orderedAscending
            }
        }

        var frames: [UUID: CGRect] = [:]
        for (layerIndex, layerTasks) in grouped.enumerated() {
            for (rowIndex, task) in layerTasks.enumerated() {
                let origin = CGPoint(
                    x: padding + CGFloat(layerIndex) * (nodeSize.width + horizontalSpacing),
                    y: padding + CGFloat(rowIndex) * (nodeSize.height + verticalSpacing)
                )
                frames[task.id] = CGRect(origin: origin, size: nodeSize)
            }
        }

        return frames
    }

    static func nodes(from tasks: [TaskItem], frames: [UUID: CGRect]) -> [TaskGraphNode] {
        tasks.compactMap { task in
            guard frames[task.id] != nil else { return nil }
            return TaskGraphNode(
                id: task.id,
                title: task.title,
                statusName: task.status.displayName,
                size: nodeSize
            )
        }
    }

    static func edges(from tasks: [TaskItem]) -> [TaskGraphEdge] {
        tasks.flatMap { task in
            task.dependenciesTo.map { dependency in
                TaskGraphEdge(
                    id: dependency.id,
                    prerequisiteID: task.id,
                    dependentID: dependency.dependent.id
                )
            }
        }
    }

    static func canvasSize(for frames: [UUID: CGRect]) -> CGSize {
        guard let maxX = frames.values.map({ $0.maxX }).max(),
              let maxY = frames.values.map({ $0.maxY }).max() else {
            return .zero
        }
        return CGSize(width: maxX + padding, height: maxY + padding)
    }
}

private struct TaskDependencyGraphView: View {
    @Environment(\.dismiss) private var dismiss

    let tasks: [TaskItem]

    @State private var nodeFrames: [UUID: CGRect] = [:]
    @State private var dragStartFrames: [UUID: CGRect] = [:]

    private var graphNodes: [TaskGraphNode] {
        TaskDependencyGraphLayout.nodes(from: tasks, frames: nodeFrames)
    }

    private var graphEdges: [TaskGraphEdge] {
        TaskDependencyGraphLayout.edges(from: tasks)
    }

    private var canvasSize: CGSize {
        TaskDependencyGraphLayout.canvasSize(for: nodeFrames)
    }

    var body: some View {
        NavigationStack {
            ScrollView([.horizontal, .vertical]) {
                if graphNodes.isEmpty {
                    ContentUnavailableView(
                        "No Tasks",
                        systemImage: "point.3.connected.trianglepath.dotted",
                        description: Text("Create tasks to see dependency graph.")
                    )
                    .frame(maxWidth: .infinity, minHeight: 280)
                } else {
                    ZStack(alignment: .topLeading) {
                        Canvas { context, _ in
                            for edge in graphEdges {
                                if let path = edgePath(for: edge) {
                                    drawArrow(path: path, in: &context)
                                }
                            }
                        }
                        .frame(width: canvasSize.width, height: canvasSize.height)
                        .allowsHitTesting(false)

                        ForEach(graphNodes) { node in
                            if let frame = nodeFrames[node.id] {
                                TaskGraphNodeView(node: node)
                                    .frame(width: frame.width, height: frame.height)
                                    .position(x: frame.midX, y: frame.midY)
                                    .gesture(
                                        DragGesture(minimumDistance: 0)
                                            .onChanged { value in
                                                if dragStartFrames[node.id] == nil {
                                                    dragStartFrames[node.id] = nodeFrames[node.id]
                                                }
                                                if let start = dragStartFrames[node.id] {
                                                    nodeFrames[node.id] = start.offsetBy(
                                                        dx: value.translation.width,
                                                        dy: value.translation.height
                                                    )
                                                }
                                            }
                                            .onEnded { _ in
                                                dragStartFrames[node.id] = nodeFrames[node.id]
                                            }
                                    )
                            }
                        }
                    }
                    .frame(width: canvasSize.width, height: canvasSize.height)
                    .padding()
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Task Dependencies")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { dismiss() }
                }
            }
            .onAppear {
                if nodeFrames.isEmpty {
                    nodeFrames = TaskDependencyGraphLayout.initialFrames(for: tasks)
                    dragStartFrames = nodeFrames
                }
            }
        }
    }

    private func edgePath(for edge: TaskGraphEdge) -> (line: Path, tip: CGPoint, angle: CGFloat)? {
        guard let fromFrame = nodeFrames[edge.prerequisiteID],
              let toFrame = nodeFrames[edge.dependentID] else {
            return nil
        }

        let start = CGPoint(x: fromFrame.maxX, y: fromFrame.midY)
        let target = CGPoint(x: toFrame.minX, y: toFrame.midY)
        let midX = (start.x + target.x) / 2
        let control2 = CGPoint(x: midX, y: target.y)

        let arrowInset: CGFloat = 12
        let angle = atan2(target.y - control2.y, target.x - control2.x)
        let end = CGPoint(
            x: target.x - arrowInset * cos(angle),
            y: target.y - arrowInset * sin(angle)
        )

        var path = Path()
        path.move(to: start)
        path.addCurve(
            to: end,
            control1: CGPoint(x: midX, y: start.y),
            control2: control2
        )

        return (path, target, angle)
    }

    private func drawArrow(path line: Path, tip: CGPoint, angle: CGFloat, in context: inout GraphicsContext) {
        context.stroke(
            line,
            with: .color(.secondary),
            style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round)
        )

        let headLength: CGFloat = 14
        let headWidth: CGFloat = 7

        var head = Path()
        head.move(to: tip)
        head.addLine(to: CGPoint(
            x: tip.x - headLength * cos(angle) + headWidth * sin(angle),
            y: tip.y - headLength * sin(angle) - headWidth * cos(angle)
        ))
        head.addLine(to: CGPoint(
            x: tip.x - headLength * cos(angle) - headWidth * sin(angle),
            y: tip.y - headLength * sin(angle) + headWidth * cos(angle)
        ))
        head.closeSubpath()
        context.fill(head, with: .color(.secondary))
    }

    private func drawArrow(path data: (line: Path, tip: CGPoint, angle: CGFloat), in context: inout GraphicsContext) {
        drawArrow(path: data.line, tip: data.tip, angle: data.angle, in: &context)
    }
}

private struct TaskGraphNodeView: View {
    let node: TaskGraphNode

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(node.title)
                .font(.subheadline.weight(.semibold))
                .lineLimit(2)
                .foregroundStyle(.primary)
            Text(node.statusName)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .padding(.horizontal, 10)
        .background(Color(.secondarySystemGroupedBackground))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color(.separator), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}
