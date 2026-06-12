import SwiftUI
import SwiftData

// MARK: - Selection model

/// 使用者在專注畫面選擇的「要綁定的對象」。
/// 三種情境：純專注（none）、綁主任務（task）、綁子任務（subTask，並記得其父任務）。
enum FocusTargetSelection: Equatable {
    case none
    case task(id: UUID, title: String, activity: PetActivity = .generic)
    case subTask(subID: UUID, title: String, parentID: UUID, parentTitle: String, activity: PetActivity = .generic)

    var todoTaskID: UUID? {
        switch self {
        case .none: nil
        case .task(let id, _, _): id
        case .subTask(_, _, let parentID, _, _): parentID
        }
    }

    var petActivity: PetActivity {
        switch self {
        case .none: .generic
        case .task(_, _, let a): a
        case .subTask(_, _, _, _, let a): a
        }
    }

    var subTaskID: UUID? {
        switch self {
        case .subTask(let subID, _, _, _, _): subID
        default: nil
        }
    }

    var displayTitle: String {
        switch self {
        case .none: "未綁定任務"
        case .task(_, let title, _): title
        case .subTask(_, let title, _, _, _): title
        }
    }

    var subtitleHint: String? {
        switch self {
        case .subTask(_, _, _, let parentTitle, _): parentTitle
        default: nil
        }
    }

    var iconName: String {
        switch self {
        case .none: "circle.dashed"
        case .task: "checkmark.circle"
        case .subTask: "list.bullet.indent"
        }
    }
}

// MARK: - Picker Sheet

/// 任務/子任務選擇器。僅列出 `isCompleted == false` 的主任務，
/// 並可展開該任務下未完成的子任務。選擇後 dismiss。
struct FocusTaskPickerSheet: View {
    @Environment(\.dismiss) private var dismiss

    // 拆分 filter 與單一 sort，避免 @Query 多重 SortDescriptor 造成 type-checker 爆炸。
    // 實際顯示順序在 `sortedTasks` 手動排序。
    @Query(
        filter: #Predicate<TodoTask> { !$0.isCompleted },
        sort: \TodoTask.createdAt,
        order: .reverse
    )
    private var tasks: [TodoTask]

    @Query private var allTags: [TaskTag]

    @Binding var selection: FocusTargetSelection
    @State private var expandedTaskIDs: Set<UUID> = []

    /// 從 task.tagID 找出對應 TaskTag，回傳其 petActivityHint。
    private func activity(for task: TodoTask) -> PetActivity {
        guard let tagID = task.tagID else { return .generic }
        return allTags.first(where: { $0.id == tagID })?.petActivityHint ?? .generic
    }

    /// 主要排序：截止日前 → 優先級高 → 建立時間新
    private var sortedTasks: [TodoTask] {
        tasks.sorted { a, b in
            let aDue = a.dueDate ?? .distantFuture
            let bDue = b.dueDate ?? .distantFuture
            if aDue != bDue { return aDue < bDue }
            if a.priority != b.priority { return a.priority > b.priority }
            return a.createdAt > b.createdAt
        }
    }

    var body: some View {
        NavigationStack {
            List {
                // 純專注選項
                Section {
                    Button {
                        selection = .none
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "circle.dashed")
                                .foregroundStyle(.secondary)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("不綁定任務")
                                    .foregroundStyle(.primary)
                                Text("僅獲得專注獎勵")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if case .none = selection {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                    .accessibilityIdentifier("focusTaskPicker.none")
                }

                if sortedTasks.isEmpty {
                    Section {
                        ContentUnavailableView(
                            "目前沒有未完成的任務",
                            systemImage: "checklist",
                            description: Text("到待辦清單新增任務後，就能把專注綁在上面。")
                        )
                    }
                } else {
                    Section("選擇任務") {
                        ForEach(sortedTasks) { task in
                            taskRow(task)
                            if expandedTaskIDs.contains(task.id) {
                                let openSubs = task.subTasks
                                    .filter { !$0.isCompleted }
                                    .sorted { $0.createdAt < $1.createdAt }
                                ForEach(openSubs) { sub in
                                    subTaskRow(sub, parent: task)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("綁定任務")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }

    // MARK: - Rows

    @ViewBuilder
    private func taskRow(_ task: TodoTask) -> some View {
        let hasSubs = !task.subTasks.filter { !$0.isCompleted }.isEmpty
        let isSelected: Bool = {
            if case let .task(id, _, _) = selection, id == task.id { return true }
            return false
        }()

        HStack(spacing: 12) {
            Button {
                // 點左側主要區域 = 綁整個主任務
                selection = .task(id: task.id, title: task.title, activity: activity(for: task))
                dismiss()
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle")
                        .foregroundStyle(Color.accentColor)
                        .frame(width: 24)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(task.title)
                            .foregroundStyle(.primary)
                        if let due = task.dueDate {
                            Text(due, style: .date)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    Spacer()
                    if isSelected {
                        Image(systemName: "checkmark")
                            .foregroundStyle(Color.accentColor)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("focusTaskPicker.task.\(task.id.uuidString)")
            .accessibilityLabel("綁定任務 \(task.title)")

            if hasSubs {
                Button {
                    toggleExpand(task.id)
                } label: {
                    Image(systemName: expandedTaskIDs.contains(task.id)
                          ? "chevron.up" : "chevron.down")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("focusTaskPicker.expand.\(task.id.uuidString)")
                .accessibilityLabel(expandedTaskIDs.contains(task.id) ? "收合子任務" : "展開子任務")
            }
        }
    }

    private func subTaskRow(_ sub: SubTask, parent: TodoTask) -> some View {
        let isSelected: Bool = {
            if case let .subTask(subID, _, _, _, _) = selection, subID == sub.id { return true }
            return false
        }()

        return Button {
            selection = .subTask(
                subID: sub.id,
                title: sub.title,
                parentID: parent.id,
                parentTitle: parent.title,
                activity: activity(for: parent)
            )
            dismiss()
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "list.bullet.indent")
                    .foregroundStyle(Color.accentColor.opacity(0.8))
                    .frame(width: 24)
                Text(sub.title)
                    .foregroundStyle(.primary)
                Spacer()
                if isSelected {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                }
            }
            .padding(.leading, 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("focusTaskPicker.subTask.\(sub.id.uuidString)")
        .accessibilityLabel("綁定子任務 \(sub.title)，來自 \(parent.title)")
    }

    // MARK: - Helpers

    private func toggleExpand(_ id: UUID) {
        if expandedTaskIDs.contains(id) {
            expandedTaskIDs.remove(id)
        } else {
            expandedTaskIDs.insert(id)
        }
    }
}
