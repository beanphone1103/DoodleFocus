import SwiftUI

struct FocusTimerView: View {
    @Environment(FocusTimerService.self) private var timerService
    @Environment(PetService.self) private var petService

    /// 預設選項（分鐘）
    private let presetMinutes: [Int] = [5, 10, 15, 25, 30, 45, 60]

    @State private var selectedDuration: TimeInterval = 25 * 60
    @State private var target: FocusTargetSelection = .none

    // 用單一 enum 驅動所有 sheet，避免多個 .sheet modifier 互相擠掉
    @State private var activeSheet: ActiveSheet?

    private enum ActiveSheet: Identifiable, Equatable {
        case duration
        case taskPicker
        case result(FocusSessionResult)

        var id: String {
            switch self {
            case .duration: "duration"
            case .taskPicker: "taskPicker"
            case .result(let r): "result-\(r.id)"
            }
        }

        // FocusSessionResult 沒有 Equatable，這裡以 id 作判等依據以支援 onChange(of:)
        static func == (lhs: ActiveSheet, rhs: ActiveSheet) -> Bool {
            lhs.id == rhs.id
        }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 28) {
                // 任務綁定列（在圓環上方）
                taskBindingBar
                    .padding(.horizontal, 20)

                Spacer(minLength: 0)

                // 圓環計時器
                ZStack {
                    Circle()
                        .stroke(Color.secondary.opacity(0.2), lineWidth: 16)
                        .frame(width: 260, height: 260)

                    Circle()
                        .trim(from: 0, to: timerService.isRunning || timerService.isPaused
                              ? timerService.progress : 1.0)
                        .stroke(
                            timerService.isPaused ? Color.orange : Color.accentColor,
                            style: StrokeStyle(lineWidth: 16, lineCap: .round)
                        )
                        .frame(width: 260, height: 260)
                        .rotationEffect(.degrees(-90))
                        .animation(.linear(duration: 0.5), value: timerService.progress)

                    VStack(spacing: 8) {
                        Text(formattedTime(
                            timerService.isRunning || timerService.isPaused
                            ? timerService.timeRemaining
                            : selectedDuration
                        ))
                            .font(.system(size: 56, weight: .thin, design: .monospaced))
                            .monospacedDigit()

                        if timerService.isPaused {
                            Text("已暫停")
                                .font(.subheadline)
                                .foregroundStyle(.orange)
                        } else if timerService.isRunning {
                            Text("專注中")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        } else {
                            Button {
                                activeSheet = .duration
                            } label: {
                                Label("\(Int(selectedDuration / 60)) 分鐘",
                                      systemImage: "slider.horizontal.3")
                                    .font(.subheadline)
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                    }
                }

                // 控制按鈕
                HStack(spacing: 32) {
                    if timerService.isRunning || timerService.isPaused {
                        ControlButton(systemImage: "stop.fill", color: .red, size: 52) {
                            timerService.stop()
                        }
                        ControlButton(
                            systemImage: timerService.isPaused ? "play.fill" : "pause.fill",
                            color: .accentColor,
                            size: 72
                        ) {
                            if timerService.isPaused {
                                timerService.resume()
                            } else {
                                timerService.pause()
                            }
                        }
                    } else {
                        ControlButton(systemImage: "play.fill", color: .accentColor, size: 72) {
                            startFocus()
                        }
                    }
                }

                Spacer(minLength: 0)
            }
            .padding(.top, 8)
            .navigationTitle("專注計時器")
            .navigationBarTitleDisplayMode(.inline)
            // 單一 sheet：以 enum 區分三種內容，確保完成彈窗不被其他 sheet 狀態排擠。
            .sheet(item: $activeSheet) { sheet in
                switch sheet {
                case .duration:
                    DurationPickerSheet(
                        presetMinutes: presetMinutes,
                        selected: $selectedDuration
                    )
                    .presentationDetents([.height(480)])
                case .taskPicker:
                    FocusTaskPickerSheet(selection: $target)
                        .presentationDetents([.large])
                case .result(let result):
                    FocusSessionResultSheet(result: result)
                        .presentationDetents([.large])
                        .presentationDragIndicator(.visible)
                }
            }
            // 將 PetService.lastSessionResult 的變化引流到本地 activeSheet。
            // 使用 .id（UUID）作為 onChange 觀測值，確保新結果一定觸發。
            .onChange(of: petService.lastSessionResult?.id) { _, newID in
                if newID != nil,
                   let result = petService.lastSessionResult {
                    activeSheet = .result(result)
                }
            }
            // 使用者關閉結算彈窗時，同步清理 service 狀態
            .onChange(of: activeSheet) { old, new in
                if case .result = old, new == nil {
                    petService.clearSessionResult()
                }
            }
        }
    }

    // MARK: - Task Binding Bar

    private var taskBindingBar: some View {
        let isLocked = timerService.isRunning || timerService.isPaused
        return HStack(spacing: 12) {
            // 主要可點區塊：打開選擇器
            Button {
                guard !isLocked else { return }
                activeSheet = .taskPicker
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: target.iconName)
                        .font(.title3)
                        .foregroundStyle(target == .none ? .secondary : Color.accentColor)
                        .frame(width: 28)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(target.displayTitle)
                            .font(.subheadline.bold())
                            .foregroundStyle(target == .none ? .secondary : .primary)
                            .lineLimit(1)
                        if let hint = target.subtitleHint {
                            Text("來自：\(hint)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        } else if target == .none {
                            Text("點此綁定待辦或子任務")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isLocked)

            // 右側尾端：清除鈕或箭頭（與主按鈕同層，點擊互不干擾）
            if target != .none, !isLocked {
                Button {
                    target = .none
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            } else if !isLocked {
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
                    .frame(width: 28, height: 28)
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(Color.secondary.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(
                    target == .none ? Color.clear : Color.accentColor.opacity(0.35),
                    lineWidth: 1
                )
        )
    }

    // MARK: - Actions

    private func startFocus() {
        timerService.start(
            duration: selectedDuration,
            todoTaskID: target.todoTaskID,
            subTaskID: target.subTaskID
        )
        FocusLiveActivityManager.shared.start(
            totalTime: selectedDuration,
            moodValue: petService.pet.mood
        )
    }

    private func formattedTime(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }
}

// MARK: - FocusSessionResultSheet

private struct FocusSessionResultSheet: View {
    @Environment(PetService.self) private var petService
    @Environment(\.dismiss) private var dismiss

    let result: FocusSessionResult

    @State private var markTaskCompleted: Bool = true
    @State private var appliedTaskReward: RewardEvent? = nil

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // 頂部
                VStack(spacing: 8) {
                    Text("🎉").font(.system(size: 48))
                    Text("專注完成！")
                        .font(.title2.bold())
                    Text("你持續專注了 \(result.durationMinutes) 分鐘")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                .padding(.top, 32)
                .padding(.bottom, 24)

                // 附掛任務（若有）
                if let attached = result.attached {
                    attachedSection(attached)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                }

                // 獎勵明細
                VStack(spacing: 12) {
                    rewardRow(
                        icon: "sparkles",
                        color: .purple,
                        label: "專注經驗",
                        value: "+\(result.expEarned) EXP"
                    )
                    rewardRow(
                        icon: "dollarsign.circle.fill",
                        color: .yellow,
                        label: "專注金幣",
                        value: "+\(result.coinsEarned) 金幣"
                    )

                    if shouldShowTaskReward, let bonus = taskRewardPreview {
                        Divider().padding(.vertical, 4)
                        rewardRow(
                            icon: "checkmark.seal.fill",
                            color: .green,
                            label: "完成任務經驗",
                            value: "+\(bonus.exp) EXP"
                        )
                        rewardRow(
                            icon: "bag.fill",
                            color: .green,
                            label: "完成任務金幣",
                            value: "+\(bonus.coins) 金幣"
                        )
                    }

                    Divider().padding(.vertical, 4)
                    moodRow
                }
                .padding(.horizontal, 24)

                // 確認按鈕
                Button {
                    finalize()
                } label: {
                    Text("收下獎勵")
                        .font(.headline)
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 16))
                }
                .padding(.horizontal, 24)
                .padding(.top, 24)
                .padding(.bottom, 32)
            }
        }
        .onAppear {
            // 若綁定的任務已經被提前勾完成，toggle 預設就關閉
            if let attached = result.attached, attached.alreadyCompleted {
                markTaskCompleted = false
            }
        }
    }

    // MARK: - Sections

    @ViewBuilder
    private func attachedSection(_ attached: FocusAttachedInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: attached.isSubTask ? "list.bullet.indent" : "checkmark.circle")
                    .foregroundStyle(Color.accentColor)
                Text(attached.isSubTask ? "附掛子任務" : "附掛任務")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
            }

            Text(attached.displayTitle)
                .font(.headline)
                .lineLimit(2)

            if attached.alreadyCompleted {
                Label("已於他處標記完成", systemImage: "checkmark.circle.fill")
                    .font(.caption)
                    .foregroundStyle(.green)
            } else {
                Toggle(isOn: $markTaskCompleted) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("標記為已完成")
                            .font(.subheadline.bold())
                        Text("勾選後額外發放完成獎勵")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .tint(.green)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(Color.accentColor.opacity(0.08))
        )
    }

    private var moodRow: some View {
        HStack {
            HStack(spacing: 8) {
                Image(systemName: "face.smiling")
                    .foregroundStyle(.orange)
                    .frame(width: 24)
                Text("心情變化")
                    .foregroundStyle(.secondary)
            }
            Spacer()
            HStack(spacing: 4) {
                Text("\(result.moodBefore)")
                    .foregroundStyle(.secondary)
                Image(systemName: "arrow.right")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                Text("\(result.moodAfter)")
                    .font(.headline)
                    .foregroundStyle(result.moodAfter > result.moodBefore ? .green : .orange)
            }
        }
        .padding(.horizontal, 8)
    }

    private func rewardRow(icon: String, color: Color, label: String, value: String) -> some View {
        HStack {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .foregroundStyle(color)
                    .frame(width: 24)
                Text(label)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Text(value)
                .font(.headline)
                .foregroundStyle(color)
        }
        .padding(.horizontal, 8)
    }

    // MARK: - Logic

    /// 是否要在結算畫面預覽「完成任務獎勵」這塊
    private var shouldShowTaskReward: Bool {
        guard let attached = result.attached else { return false }
        return !attached.alreadyCompleted && markTaskCompleted
    }

    /// 完成任務可獲得的獎勵（與 PetService 對齊，前端顯示用）
    private var taskRewardPreview: RewardEvent? {
        guard let attached = result.attached, !attached.alreadyCompleted else { return nil }
        return RewardEvent(exp: 5, coins: 15)
    }

    private func finalize() {
        if let attached = result.attached,
           !attached.alreadyCompleted,
           markTaskCompleted
        {
            appliedTaskReward = petService.applyTaskCompletion(
                taskID: attached.todoTaskID,
                subTaskID: attached.subTaskID
            )
        }
        petService.clearSessionResult()
        dismiss()
    }
}

// MARK: - ControlButton

private struct ControlButton: View {
    let systemImage: String
    let color: Color
    let size: CGFloat
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size, height: size)
                .background(color, in: Circle())
                .shadow(color: color.opacity(0.4), radius: 8, y: 4)
        }
    }
}

// MARK: - DurationPickerSheet

private struct DurationPickerSheet: View {
    let presetMinutes: [Int]
    @Binding var selected: TimeInterval
    @Environment(\.dismiss) private var dismiss

    /// 自訂模式的分鐘數（1~180）
    @State private var customMinutes: Int = 30
    @State private var isCustomMode: Bool = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // 模式切換
                Picker("模式", selection: $isCustomMode) {
                    Text("預設").tag(false)
                    Text("自訂").tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 20)
                .padding(.top, 12)

                if isCustomMode {
                    customPicker
                } else {
                    presetList
                }
            }
            .navigationTitle("選擇時長")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        if isCustomMode {
                            selected = TimeInterval(customMinutes) * 60
                        }
                        dismiss()
                    }
                }
            }
            .onAppear {
                // 若目前選擇與任一預設相符則進入預設分頁，否則進自訂分頁並同步分鐘數
                let currentMinutes = Int(selected / 60)
                if presetMinutes.contains(currentMinutes) {
                    isCustomMode = false
                } else {
                    isCustomMode = true
                    customMinutes = max(1, min(180, currentMinutes))
                }
            }
        }
    }

    // MARK: - Preset list

    private var presetList: some View {
        List(presetMinutes, id: \.self) { minutes in
            HStack {
                Text("\(minutes) 分鐘")
                Spacer()
                if Int(selected / 60) == minutes {
                    Image(systemName: "checkmark")
                        .foregroundStyle(Color.accentColor)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                selected = TimeInterval(minutes) * 60
                dismiss()
            }
        }
    }

    // MARK: - Custom picker

    private var customPicker: some View {
        VStack(spacing: 16) {
            Text("\(customMinutes) 分鐘")
                .font(.system(size: 40, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .padding(.top, 24)

            Picker("分鐘", selection: $customMinutes) {
                ForEach(1...180, id: \.self) { m in
                    Text("\(m) 分鐘").tag(m)
                }
            }
            .pickerStyle(.wheel)
            .frame(maxHeight: 200)
            .padding(.horizontal, 20)

            HStack(spacing: 16) {
                quickAdjustButton(minutes: -5)
                quickAdjustButton(minutes: -1)
                quickAdjustButton(minutes: +1)
                quickAdjustButton(minutes: +5)
            }
            .padding(.horizontal, 20)

            Spacer()
        }
    }

    private func quickAdjustButton(minutes delta: Int) -> some View {
        Button {
            let next = customMinutes + delta
            customMinutes = max(1, min(180, next))
        } label: {
            Text(delta > 0 ? "+\(delta)" : "\(delta)")
                .font(.callout.bold())
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Color.secondary.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }
}
