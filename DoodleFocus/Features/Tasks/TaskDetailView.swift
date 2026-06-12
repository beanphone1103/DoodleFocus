import SwiftUI
import SwiftData

struct TaskDetailView: View {
    @Bindable var task: TodoTask
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @State private var newSubTaskTitle = ""
    @State private var showAddSubTask = false

    var body: some View {
        List {
            Section("任務") {
                TextField("標題", text: $task.title)
            }

            Section {
                if task.hasSubTasks {
                    progressRow
                }
                ForEach(task.subTasks.sorted(by: { $0.createdAt < $1.createdAt })) { subTask in
                    SubTaskRow(subTask: subTask)
                }
                .onDelete(perform: deleteSubTasks)

                Button {
                    showAddSubTask = true
                } label: {
                    Label("新增子任務", systemImage: "plus.circle")
                        .foregroundStyle(Color.accentColor)
                }
            } header: {
                Text(task.hasSubTasks ? "子任務（\(Int(task.progress * 100))% 完成）" : "子任務")
            }
        }
        .navigationTitle("任務詳情")
        .navigationBarTitleDisplayMode(.inline)
        .alert("新增子任務", isPresented: $showAddSubTask) {
            TextField("子任務名稱", text: $newSubTaskTitle)
            Button("新增") { addSubTask() }
            Button("取消", role: .cancel) { newSubTaskTitle = "" }
        }
    }

    private var progressRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            ProgressView(value: task.progress)
                .tint(task.progress >= 1.0 ? .green : .accentColor)
            Text("\(task.subTasks.filter(\.isCompleted).count) / \(task.subTasks.count) 完成")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private func addSubTask() {
        let title = newSubTaskTitle.trimmingCharacters(in: .whitespaces)
        guard !title.isEmpty else { return }
        let sub = SubTask(title: title)
        sub.parentTask = task
        task.subTasks.append(sub)
        modelContext.insert(sub)
        newSubTaskTitle = ""
    }

    private func deleteSubTasks(at offsets: IndexSet) {
        let sorted = task.subTasks.sorted(by: { $0.createdAt < $1.createdAt })
        for index in offsets {
            modelContext.delete(sorted[index])
        }
    }
}

private struct SubTaskRow: View {
    @Bindable var subTask: SubTask

    var body: some View {
        HStack {
            Image(systemName: subTask.isCompleted ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(subTask.isCompleted ? Color.green : Color.secondary)
                .onTapGesture { subTask.isCompleted.toggle() }
            TextField("子任務名稱", text: $subTask.title)
                .strikethrough(subTask.isCompleted)
                .foregroundStyle(subTask.isCompleted ? .secondary : .primary)
        }
    }
}
