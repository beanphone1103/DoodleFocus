//
//  TaskDrawerView.swift
//  DoodleFocus
//
//  R2 — HomeView 下 40% 任務抽屜
//
//  視覺：NotebookPaperTop 撕邊蓋頂 + 筆記本內頁紙色
//  分組：
//    「今日任務」— 有 dueDate=今日 的未完成 TodoTask + 未完成 DailyMission
//    「待辦清單」— 無 dueDate 或 dueDate≠今日 的未完成 TodoTask
//
//  觸發完成便利貼：透過 Binding<TaskCompletionNote?> 通知 HomeView
//

import SwiftUI
import SwiftData

struct TaskDrawerView: View {

    @Binding var completionNote: TaskCompletionNote?

    @Environment(\.modelContext) private var modelContext
    @Environment(FocusTimerService.self) private var timerService
    @Environment(PetService.self) private var petService

    @State private var showTagSettings = false   // R3
    @State private var showAddTask = false
    @State private var pendingFocusTask: TaskFocusDraft?
    @State private var focusLaunch: TaskFocusLaunch?

    @Query(sort: \TodoTask.createdAt, order: .reverse)
    private var allTasks: [TodoTask]

    @Query(sort: \DailyMission.id)
    private var allMissions: [DailyMission]

    @Query private var allTags: [TaskTag]

    // 今日 dueDate 且未完成
    private var todayTasks: [TodoTask] {
        allTasks.filter {
            guard let due = $0.dueDate else { return false }
            return Calendar.current.isDateInToday(due) && !$0.isCompleted
        }
    }

    // 無 dueDate 或非今日且未完成
    private var generalTasks: [TodoTask] {
        allTasks.filter {
            if $0.isCompleted { return false }
            guard let due = $0.dueDate else { return true }
            return !Calendar.current.isDateInToday(due)
        }
    }

    // 未完成且未領獎的每日任務
    private var pendingMissions: [DailyMission] {
        allMissions.filter { !$0.isCompleted && !$0.isClaimed }
    }

    var body: some View {
        ZStack(alignment: .top) {
            // ── 筆記本內頁底色 ──
            DSColor.notebookTaskPaper
                .ignoresSafeArea(edges: .bottom)
            RuledNotebookLines()
                .allowsHitTesting(false)

            // ── 可捲動任務列表 ──
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: []) {
                    // 頂部留白（讓內容避開撕邊高度）
                    Color.clear.frame(height: 42)

                    quickAddHeader

                    // 今日任務
                    if !todayTasks.isEmpty || !pendingMissions.isEmpty {
                        sectionHeader("今日任務")

                        ForEach(pendingMissions) { mission in
                            missionRow(mission)
                        }
                        ForEach(todayTasks) { task in
                            taskRow(task)
                        }
                    }

                    // 待辦清單
                    if !generalTasks.isEmpty {
                        sectionHeader("待辦清單")
                        ForEach(generalTasks) { task in
                            taskRow(task)
                        }
                    }

                    // 空狀態
                    if todayTasks.isEmpty && generalTasks.isEmpty && pendingMissions.isEmpty {
                        emptyState
                    }

                    Color.clear.frame(height: 16)
                }
                .padding(.horizontal, 18)
            }

            // ── 撕邊頂緣 overlay（蓋在 ScrollView 上層）──
            VStack {
                NotebookPaperTop(scallopWidth: 28)
                    .fill(DSColor.notebookTaskPaper)
                    .frame(height: 28)
                    .shadow(color: DSColor.inkDay.opacity(0.08), radius: 4, y: -3)
                Spacer()
            }
        }
        // 標籤設定 sheet：統一掛在 body 層級，避免 sectionHeader 被呼叫多次導致
        // 多個 .sheet modifier 監聽同一 binding 造成彈出行為不確定。
        .sheet(isPresented: $showTagSettings) {
            TaskTagSettingsView()
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showAddTask) {
            AddTaskSheet()
                .presentationDetents([.large])
        }
        .sheet(item: $pendingFocusTask) { draft in
            TaskFocusSetupSheet(draft: draft) { duration in
                let launch = TaskFocusLaunch(
                    selection: draft.selection,
                    duration: duration
                )
                pendingFocusTask = nil
                Task {
                    try? await Task.sleep(for: .milliseconds(260), clock: .continuous)
                    await MainActor.run {
                        focusLaunch = launch
                    }
                }
            }
            .presentationDetents([.height(360)])
        }
        // 從任務啟動的專注也走全屏沉浸；完成後由 HomeView 統一彈出結算/獎勵
        .fullScreenCover(item: $focusLaunch) { launch in
            FocusTimerView(
                initialDuration: launch.duration,
                initialTarget: launch.selection,
                autoStart: true
            )
        }
    }

    private var quickAddHeader: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("今天要完成什麼？")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(DSColor.inkDay.opacity(0.84))
                Text("新增後可以綁定專注或直接勾選完成")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(DSColor.inkSecondaryDay.opacity(0.64))
            }

            Spacer(minLength: 8)

            Button {
                showAddTask = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(DSColor.notebookPaper)
                    .frame(width: 34, height: 34)
                    .background(DSColor.inkDay.opacity(0.78), in: Circle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("homeAddTaskButton")
            .accessibilityLabel("新增待辦事項")
        }
        .padding(.horizontal, 2)
        .padding(.bottom, 8)
    }

    // MARK: - Section Header

    private func sectionHeader(_ title: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(DSColor.inkSecondaryDay)

            Spacer()

            // R3：「管理標籤」入口（只在第一個 section 顯示）
            if title == "今日任務" || title == "待辦清單" {
                Button {
                    showTagSettings = true
                } label: {
                    HStack(spacing: 3) {
                        Image(systemName: "tag")
                            .font(.system(size: 9))
                        Text("標籤")
                            .font(.system(size: 9))
                    }
                    .foregroundStyle(DSColor.inkSecondaryDay.opacity(0.55))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.top, 14)
        .padding(.bottom, 4)
    }

    // MARK: - Task Row

    private func taskRow(_ task: TodoTask) -> some View {
        HStack(alignment: .center, spacing: 12) {
            // 勾選框
            Button {
                // 透過 PetService 統一發獎（標記完成 + 每日上限內發金幣 + 原子 save），
                // 與專注結算路徑共用同一條完成獎勵邏輯。
                let outcome = withAnimation(.spring(duration: 0.25)) {
                    petService.applyTaskCompletion(taskID: task.id, subTaskID: nil)
                }
                switch outcome {
                case .completed(let coins):
                    HapticService.shared.success()
                    completionNote = TaskCompletionNote(
                        title: task.title,
                        durationMinutes: nil,
                        coins: coins
                    )
                case .saveFailed:
                    // 存檔失敗已 rollback，任務維持未完成 → 不可顯示成功
                    HapticService.shared.error()
                case .alreadyCompleted:
                    break
                }
            } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 4)
                        .strokeBorder(DSColor.inkDay.opacity(0.28), lineWidth: 1.5)
                        .frame(width: 22, height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 4)
                                .fill(DSColor.notebookPaper)
                        )

                    if task.isCompleted {
                        Image(systemName: "checkmark")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(DSColor.stampRed)
                    }
                }
            }
            .buttonStyle(.plain)

            // 標題
            Button {
                guard !timerService.isRunning, !timerService.isPaused else { return }
                pendingFocusTask = TaskFocusDraft(task: task, activity: activity(for: task))
            } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(task.title)
                            .font(.system(size: 14))
                            .foregroundStyle(task.isCompleted ? DSColor.inkSecondaryDay : DSColor.inkDay)
                            .strikethrough(task.isCompleted, color: DSColor.inkSecondaryDay)
                            .lineLimit(2)

                        HStack(spacing: 6) {
                            if let tag = allTags.first(where: { $0.id == task.tagID }) {
                                tagChip(tag)
                            }
                            Text(timerService.isRunning || timerService.isPaused ? "目前專注中" : "點一下設定專注時間")
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(DSColor.inkSecondaryDay.opacity(0.62))
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 0)

                    Image(systemName: "timer")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(DSColor.ribbonBlue)
                        .frame(width: 26, height: 26)
                        .background(DSColor.notebookPaper.opacity(0.54), in: Circle())
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(timerService.isRunning || timerService.isPaused)
            .accessibilityIdentifier("taskDrawerStartFocus.\(task.id.uuidString)")
            .accessibilityLabel("設定待辦 \(task.title) 的專注時間")

            Spacer(minLength: 0)

            // Priority pip（高 = 橘、中 = 隱藏、低 = 隱藏）
            if task.priority == 2 {
                Circle()
                    .fill(DSColor.warningOrange)
                    .frame(width: 7, height: 7)
            }
        }
        .padding(.vertical, 7)
        .contentShape(Rectangle())
    }

    private func activity(for task: TodoTask) -> PetActivity {
        guard let tagID = task.tagID else { return .generic }
        return allTags.first(where: { $0.id == tagID })?.petActivityHint ?? .generic
    }

    // MARK: - Tag Chip

    @ViewBuilder
    private func tagChip(_ tag: TaskTag) -> some View {
        HStack(spacing: 3) {
            Image(systemName: tag.iconSystemName)
                .font(.system(size: 8, weight: .bold))
            Text(tag.name)
                .font(.system(size: 9, weight: .semibold))
        }
        .foregroundStyle(DSColor.inkDay.opacity(0.72))
        .padding(.horizontal, 7)
        .padding(.vertical, 2)
        .background(Capsule().fill(tagColor(tag).opacity(0.30)))
    }

    private func tagColor(_ tag: TaskTag) -> Color {
        switch tag.petActivityHint {
        case .study:    return DSColor.ribbonBlue
        case .work:     return DSColor.ribbonMint
        case .exercise: return DSColor.ribbonPink
        case .life:     return DSColor.ribbonCream
        case .generic:  return DSColor.inkSecondaryDay
        }
    }

    // MARK: - Mission Row

    private func missionRow(_ mission: DailyMission) -> some View {
        HStack(spacing: 12) {
            Image(systemName: mission.iconName)
                .font(.system(size: 16))
                .foregroundStyle(DSColor.premiumGold)
                .frame(width: 22)

            VStack(alignment: .leading, spacing: 3) {
                Text(mission.title)
                    .font(.system(size: 14))
                    .foregroundStyle(DSColor.inkDay)

                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(DSColor.inkDay.opacity(0.10))
                            .frame(height: 4)
                        Capsule()
                            .fill(DSColor.ribbonMint)
                            .frame(width: g.size.width * mission.progress, height: 4)
                    }
                }
                .frame(height: 4)
                .frame(maxWidth: 110)
            }

            Spacer(minLength: 0)

            Text("\(mission.currentValue)/\(mission.targetValue)")
                .font(.system(size: 11))
                .foregroundStyle(DSColor.inkSecondaryDay)
        }
        .padding(.vertical, 7)
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 13) {
            ZStack {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(DSColor.notebookPaper.opacity(0.36))
                    .frame(width: 126, height: 76)
                    .rotationEffect(.degrees(-1.5))
                JitterRoundedRectangle(cornerRadius: 18, amplitude: 1.0, seed: 318)
                    .stroke(DSColor.inkDay.opacity(0.28), lineWidth: 1.2)
                    .frame(width: 126, height: 76)
                    .rotationEffect(.degrees(-1.5))
                Image(systemName: "pencil.and.list.clipboard")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(DSColor.inkDay.opacity(0.62))
                Image(systemName: "sparkle")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(DSColor.premiumGold)
                    .offset(x: 38, y: -22)
            }

            Text("今天的任務都完成了")
                .font(DSFont.title(16))
                .foregroundStyle(DSColor.inkDay.opacity(0.76))

            Text("寫下一件小事，完成後就能替夥伴加心情、存金幣。")
                .font(DSFont.caption(12))
                .multilineTextAlignment(.center)
                .foregroundStyle(DSColor.inkSecondaryDay.opacity(0.72))
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)

            Button {
                showAddTask = true
            } label: {
                Label("新增一個待辦", systemImage: "plus.circle.fill")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(DSColor.inkDay.opacity(0.78))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(DSColor.ribbonMint.opacity(0.24), in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("homeEmptyAddTaskButton")
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 36)
    }
}

private struct RuledNotebookLines: View {
    var body: some View {
        GeometryReader { proxy in
            Path { path in
                let spacing: CGFloat = 31
                let startY: CGFloat = 74
                var y = startY
                while y < proxy.size.height {
                    path.move(to: CGPoint(x: 18, y: y))
                    path.addLine(to: CGPoint(x: proxy.size.width - 18, y: y))
                    y += spacing
                }
            }
            .stroke(DSColor.notebookRuleLine.opacity(0.18), lineWidth: 1)
        }
    }
}

private struct TaskFocusDraft: Identifiable, Equatable {
    let id: UUID
    let title: String
    let selection: FocusTargetSelection
    let activity: PetActivity

    init(task: TodoTask, activity: PetActivity) {
        self.id = task.id
        self.title = task.title
        self.activity = activity
        self.selection = .task(id: task.id, title: task.title, activity: activity)
    }
}

private struct TaskFocusLaunch: Identifiable, Equatable {
    let id = UUID()
    let selection: FocusTargetSelection
    let duration: TimeInterval
}

private struct TaskFocusSetupSheet: View {
    let draft: TaskFocusDraft
    let onStart: (TimeInterval) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var minutes = 25

    private let presetMinutes = [5, 10, 15, 25, 45, 60]

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Label("待辦專注", systemImage: "timer")
                        .font(DSFont.caption(12))
                        .foregroundStyle(DSColor.ribbonBlue)

                    Text(draft.title)
                        .font(DSFont.title(20))
                        .foregroundStyle(DSColor.inkDay)
                        .lineLimit(2)
                        .fixedSize(horizontal: false, vertical: true)
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 3), spacing: 8) {
                    ForEach(presetMinutes, id: \.self) { preset in
                        Button {
                            minutes = preset
                        } label: {
                            Text("\(preset) 分")
                                .font(DSFont.body(13))
                                .foregroundStyle(minutes == preset ? DSColor.notebookPaper : DSColor.inkDay)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(minutes == preset ? DSColor.inkDay.opacity(0.78) : DSColor.notebookPaper.opacity(0.72))
                                )
                        }
                        .buttonStyle(.plain)
                    }
                }

                Stepper(value: $minutes, in: 1...180, step: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 4) {
                        Text("\(minutes)")
                            .font(DSFont.timer(32))
                            .monospacedDigit()
                            .foregroundStyle(DSColor.inkDay)
                        Text("分鐘")
                            .font(DSFont.body(14))
                            .foregroundStyle(DSColor.inkSecondaryDay)
                    }
                }

                Button {
                    HapticService.shared.success()
                    let duration = TimeInterval(minutes * 60)
                    dismiss()
                    onStart(duration)
                } label: {
                    Label("開始這件待辦", systemImage: "play.fill")
                        .font(DSFont.title(16))
                        .foregroundStyle(DSColor.notebookPaper)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(DSColor.ribbonMint, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("taskFocusSetupStartButton")

                Spacer(minLength: 0)
            }
            .padding(20)
            .background(DSColor.paperDay)
            .navigationTitle("設定專注時間")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }
}
