import SwiftUI
import SwiftData

struct TaskListView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(PetService.self) private var petService
    @Query(sort: \TodoTask.createdAt, order: .reverse) private var tasks: [TodoTask]

    @State private var showingAddSheet = false

    var body: some View {
        NavigationStack {
            List {
                ForEach(tasks) { task in
                    NavigationLink(destination: TaskDetailView(task: task)) {
                        TaskRowView(task: task)
                    }
                    .swipeActions(edge: .leading) {
                        Button {
                            toggleComplete(task)
                        } label: {
                            Label(task.isCompleted ? "未完成" : "完成",
                                  systemImage: task.isCompleted ? "arrow.uturn.backward" : "checkmark")
                        }
                        .tint(task.isCompleted ? .orange : .green)
                    }
                }
                .onDelete(perform: deleteTasks)
            }
            .navigationTitle("待辦清單")
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button {
                        showingAddSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingAddSheet) {
                AddTaskSheet()
            }
        }
    }

    private func toggleComplete(_ task: TodoTask) {
        let wasCompleted = task.isCompleted
        task.isCompleted.toggle()
        if !wasCompleted { petService.taskCompleted() }
    }

    private func deleteTasks(at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(tasks[index])
        }
    }
}

// MARK: - TaskRowView

private struct TaskRowView: View {
    let task: TodoTask

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(task.isCompleted ? .green : .secondary)
                .font(.title3)

            VStack(alignment: .leading, spacing: 2) {
                Text(task.title)
                    .strikethrough(task.isCompleted)
                    .foregroundStyle(task.isCompleted ? .secondary : .primary)

                if task.hasSubTasks {
                    ProgressView(value: task.progress)
                        .tint(task.progress >= 1.0 ? .green : .accentColor)
                    Text("\(Int(task.progress * 100))%")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else if let dueDate = task.dueDate {
                    Text(dueDate, style: .date)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Spacer()

            PriorityBadge(priority: task.priority)
        }
        .padding(.vertical, 4)
    }
}

// MARK: - PriorityBadge

private struct PriorityBadge: View {
    let priority: Int

    private var label: String {
        switch priority {
        case 0: "低"
        case 2: "高"
        default: "中"
        }
    }

    private var color: Color {
        switch priority {
        case 0: .gray
        case 2: .red
        default: .orange
        }
    }

    var body: some View {
        Text(label)
            .font(.caption2.bold())
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.15), in: Capsule())
    }
}

// MARK: - AddTaskSheet

struct AddTaskSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \TaskTag.sortOrder) private var allTags: [TaskTag]

    @State private var title = ""
    @State private var priority = 1
    @State private var dueDate: Date = Date()
    @State private var hasDueDate = false
    @State private var notes = ""
    @State private var selectedTagID: String? = nil

    var body: some View {
        NavigationStack {
            Form {
                Section("任務名稱") {
                    TextField("輸入任務...", text: $title)
                }

                Section("優先度") {
                    Picker("優先度", selection: $priority) {
                        Text("低").tag(0)
                        Text("中").tag(1)
                        Text("高").tag(2)
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    Toggle("設定截止日", isOn: $hasDueDate)
                    if hasDueDate {
                        DatePicker("截止日", selection: $dueDate, displayedComponents: .date)
                    }
                }

                Section("標籤") {
                    Picker("標籤", selection: $selectedTagID) {
                        Text("無").tag(String?.none)
                        ForEach(allTags) { tag in
                            Label(tag.name, systemImage: tag.iconSystemName)
                                .tag(String?(tag.id))
                        }
                    }
                }

                Section("備註") {
                    TextField("選填...", text: $notes, axis: .vertical)
                        .lineLimit(3...)
                }
            }
            .navigationTitle("新增任務")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("新增") { addTask() }
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }

    private func addTask() {
        let task = TodoTask(
            title: title.trimmingCharacters(in: .whitespaces),
            priority: priority,
            dueDate: hasDueDate ? dueDate : nil,
            notes: notes.isEmpty ? nil : notes
        )
        task.tagID = selectedTagID
        modelContext.insert(task)
        dismiss()
    }
}
