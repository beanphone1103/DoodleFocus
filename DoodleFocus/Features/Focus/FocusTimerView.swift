import SwiftUI
import StoreKit

struct FocusTimerView: View {
    @Environment(FocusTimerService.self) private var timerService
    @Environment(PetService.self) private var petService
    @Environment(TimeOfDayThemeService.self) private var themeService
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var timerCircleSize: CGFloat = 260
    @ScaledMetric(relativeTo: .largeTitle) private var timerFontSize: CGFloat = 56
    private var timerCircleDimension: CGFloat { min(timerCircleSize, 300) }

    private let autoStart: Bool

    /// 預設選項（分鐘）
    private let presetMinutes: [Int] = [5, 10, 15, 25, 30, 45, 60]

    @State private var selectedDuration: TimeInterval = 25 * 60
    @State private var target: FocusTargetSelection = .none
    @State private var didAutoStart = false

    // 用單一 enum 驅動所有 sheet，避免多個 .sheet modifier 互相擠掉
    @State private var activeSheet: ActiveSheet?

    private enum ActiveSheet: String, Identifiable, Equatable {
        case duration
        case taskPicker

        var id: String { rawValue }
    }

    init(
        initialDuration: TimeInterval = 25 * 60,
        initialTarget: FocusTargetSelection = .none,
        autoStart: Bool = false
    ) {
        self.autoStart = autoStart
        _selectedDuration = State(initialValue: initialDuration)
        _target = State(initialValue: initialTarget)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                PaperBackground(theme: themeService.theme, cornerShadow: true)

                VStack(spacing: 22) {
                    // 任務綁定列（在圓環上方）
                    taskBindingBar
                        .padding(.horizontal, 20)

                    Spacer(minLength: 0)

                    // 沉浸式專注：寵物在你身邊陪你倒數
                    petCompanion

                    timerRing

                    // 控制按鈕
                    HStack(spacing: 32) {
                        if timerService.isRunning || timerService.isPaused {
                            ControlButton(systemImage: "stop.fill", color: DSColor.stampRed, size: 52, accessibilityLabel: "停止專注", accessibilityIdentifier: "focusStopButton") {
                                timerService.stop()
                            }
                            ControlButton(
                                systemImage: timerService.isPaused ? "play.fill" : "pause.fill",
                                color: DSColor.ribbonBlue,
                                size: 72,
                                accessibilityLabel: timerService.isPaused ? "繼續專注" : "暫停專注",
                                accessibilityIdentifier: timerService.isPaused ? "focusResumeButton" : "focusPauseButton"
                            ) {
                                if timerService.isPaused {
                                    timerService.resume()
                                } else {
                                    timerService.pause()
                                }
                            }
                        } else {
                            ControlButton(systemImage: "play.fill", color: DSColor.ribbonMint, size: 72, accessibilityLabel: "開始專注", accessibilityIdentifier: "focusStartButton") {
                                startFocus()
                            }
                        }
                    }

                    Spacer(minLength: 0)
                }
                .padding(.top, 8)
            }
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
                }
            }
            // 專注完成 → 收起全屏專注，交由 HomeView 統一彈出結算/獎勵畫面。
            // （避免獎勵畫面綁在可被收起的專注頁裡而被錯過——issue 3 根因修復）
            .onChange(of: petService.lastSessionResult?.id) { _, newID in
                if newID != nil { dismiss() }
            }
            // 計時中禁止互動式關閉，專注真正鎖住使用者（issue 2 修復）
            .interactiveDismissDisabled(timerService.isRunning || timerService.isPaused)
            .toolbar {
                if !timerService.isRunning && !timerService.isPaused {
                    ToolbarItem(placement: .topBarLeading) {
                        Button("關閉") { dismiss() }
                            .accessibilityIdentifier("focusCloseButton")
                    }
                }
            }
            .task {
                guard autoStart, !didAutoStart else { return }
                didAutoStart = true
                guard !timerService.isRunning, !timerService.isPaused else { return }
                startFocus()
            }
        }
    }

    private var petCompanion: some View {
        let isWorking = timerService.isRunning && !timerService.isPaused
        return VStack(spacing: 6) {
            PetAnimationView(
                item: petService.resolvedActivePet(),
                mood: petService.pet.moodState,
                isWorking: isWorking,
                workActivity: timerService.currentActivity,
                equippedItemIDs: petService.pet.equippedItemIDs
            )
            .frame(width: 132, height: 132)
            .accessibilityHidden(true)

            if isWorking {
                Text("我在這裡陪你，一起守住這段時間")
                    .font(DSFont.caption(13))
                    .foregroundStyle(themeService.theme.inkSecondary)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: isWorking)
    }

    private var timerRing: some View {
        ZStack {
            Circle()
                .stroke(themeService.theme.ink.opacity(0.16), lineWidth: 16)
                .frame(width: timerCircleDimension, height: timerCircleDimension)

            Circle()
                .trim(from: 0, to: timerService.isRunning || timerService.isPaused
                      ? timerService.progress : 1.0)
                .stroke(
                    timerService.isPaused ? DSColor.warningOrange : DSColor.ribbonMint,
                    style: StrokeStyle(lineWidth: 16, lineCap: .round)
                )
                .frame(width: timerCircleDimension, height: timerCircleDimension)
                .rotationEffect(.degrees(-90))
                .animation(reduceMotion ? nil : .linear(duration: 0.5), value: timerService.progress)

            VStack(spacing: 8) {
                Text(formattedTime(
                    timerService.isRunning || timerService.isPaused
                    ? timerService.timeRemaining
                    : selectedDuration
                ))
                    .font(DSFont.timer(timerFontSize))
                    .foregroundStyle(themeService.theme.ink)
                    .minimumScaleFactor(0.72)
                    .monospacedDigit()
                    .accessibilityLabel("剩餘時間 \(formattedAccessibilityTime(timerService.isRunning || timerService.isPaused ? timerService.timeRemaining : selectedDuration))")

                if timerService.isPaused {
                    Text("已暫停")
                        .font(DSFont.caption(15))
                        .foregroundStyle(DSColor.warningOrange)
                } else if timerService.isRunning {
                    Text("專注中")
                        .font(DSFont.caption(15))
                        .foregroundStyle(themeService.theme.inkSecondary)
                } else {
                    Button {
                        activeSheet = .duration
                    } label: {
                        Label(selectedDuration < 60 ? "\(Int(selectedDuration)) 秒" : "\(Int(selectedDuration / 60)) 分鐘",
                              systemImage: "slider.horizontal.3")
                            .font(DSFont.caption(15))
                            .foregroundStyle(DSColor.ribbonBlue)
                    }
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
                        .foregroundStyle(target == .none ? themeService.theme.inkSecondary : DSColor.ribbonBlue)
                        .frame(width: 28)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(target.displayTitle)
                            .font(.subheadline.bold())
                            .foregroundStyle(target == .none ? themeService.theme.inkSecondary : themeService.theme.ink)
                            .lineLimit(1)
                        if let hint = target.subtitleHint {
                            Text("來自：\(hint)")
                                .font(.caption2)
                                .foregroundStyle(themeService.theme.inkSecondary)
                                .lineLimit(1)
                        } else if target == .none {
                            Text("點此綁定待辦或子任務")
                                .font(.caption2)
                                .foregroundStyle(themeService.theme.inkSecondary)
                        }
                    }

                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isLocked)
            .accessibilityIdentifier("focusTaskBindingButton")
            .accessibilityLabel(target == .none ? "未綁定任務" : "已綁定任務 \(target.displayTitle)")
            .accessibilityHint(isLocked ? "專注進行中無法更改綁定任務" : "開啟任務選擇器")

            // 右側尾端：清除鈕或箭頭（與主按鈕同層，點擊互不干擾）
            if target != .none, !isLocked {
                Button {
                    target = .none
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(themeService.theme.inkSecondary)
                        .frame(width: 28, height: 28)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清除綁定任務")
            } else if !isLocked {
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(themeService.theme.inkSecondary.opacity(0.65))
                    .frame(width: 28, height: 28)
            }
        }
        .padding(.vertical, 12)
        .padding(.horizontal, 16)
        .background(
            RoundedRectangle(cornerRadius: 14)
                .fill(DSColor.notebookPaper.opacity(themeService.currentPhase == .night ? 0.86 : 0.56))
        )
        .accessibilityElement(children: .contain)
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(
                    target == .none ? Color.clear : DSColor.ribbonBlue.opacity(0.45),
                    lineWidth: 1
                )
        )
    }

    // MARK: - Actions

    private func startFocus() {
        timerService.start(
            duration: selectedDuration,
            todoTaskID: target.todoTaskID,
            subTaskID: target.subTaskID,
            activity: target.petActivity
        )
        Task {
            if !ProcessInfo.processInfo.arguments.contains("-ui-testing") {
                _ = await NotificationService.shared.requestAuthorizationIfNeeded()
            }
        }
        FocusLiveActivityManager.shared.start(
            totalTime: selectedDuration,
            moodValue: petService.pet.mood
        )
    }

    private func formattedTime(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    private func formattedAccessibilityTime(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        return "\(s / 60) 分 \(s % 60) 秒"
    }
}

// MARK: - FocusSessionResultSheet
// internal（非 private）：HomeView 在根層級呈現獎勵畫面需要存取。

struct FocusSessionResultSheet: View {
    @Environment(PetService.self) private var petService
    @Environment(PetSpeechService.self) private var petSpeech
    @Environment(\.dismiss) private var dismiss
    @Environment(\.requestReview) private var requestReview
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    let result: FocusSessionResult
    /// 使用者確認收下獎勵後的回調（在 dismiss 之後同步呼叫）。
    /// 攜帶組好的便利貼資訊（任務名 + 花費時間 + 總金幣）供首頁彈出慶祝便利貼。
    var onCompleted: ((TaskCompletionNote) -> Void)? = nil

    @State private var markTaskCompleted: Bool = true
    @State private var appliedTaskOutcome: TaskCompletionOutcome? = nil
    // 高光時刻動畫狀態
    @State private var petAppeared = false
    @State private var displayedCoins = 0
    @State private var moodFillFraction: Double = 0
    @State private var showConfetti = false
    @AppStorage("ReviewPrompt.completedFocusCount") private var completedFocusCountForReview = 0
    @AppStorage("ReviewPrompt.didRequestReview") private var didRequestReview = false

    /// 寵物顯示名稱（沿用 PetView 規則：自訂名 > 物種名 > 預設）
    private var petDisplayName: String {
        let trimmed = petService.pet.customName.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        return petService.resolvedActivePet()?.name ?? "專注夥伴"
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                // 頂部：寵物進場 + 慶祝台詞（核心迴圈高光時刻）
                VStack(spacing: 10) {
                    PetAnimationView(
                        item: petService.resolvedActivePet(),
                        mood: .happy,
                        isWorking: false,
                        equippedItemIDs: petService.pet.equippedItemIDs
                    )
                    .frame(width: 150, height: 150)
                    .scaleEffect(petAppeared ? 1 : 0.55)
                    .opacity(petAppeared ? 1 : 0)
                    .animation(reduceMotion ? nil : .spring(response: 0.5, dampingFraction: 0.62), value: petAppeared)

                    Text("專注完成！")
                        .font(.title2.bold())
                    Text("你持續專注了 \(result.durationMinutes) 分鐘")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)

                    speechBubble
                }
                .padding(.top, 28)
                .padding(.bottom, 22)

                // 附掛任務（若有）
                if let attached = result.attached {
                    attachedSection(attached)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 16)
                }

                // 獎勵明細
                VStack(spacing: 12) {
                    rewardRow(
                        icon: "dollarsign.circle.fill",
                        color: .yellow,
                        label: "專注金幣",
                        value: "+\(displayedCoins) 金幣"
                    )

                    if shouldShowTaskReward, let bonus = taskRewardPreview {
                        Divider().padding(.vertical, 4)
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
                        .background(DSColor.ribbonMint, in: RoundedRectangle(cornerRadius: 16))
                }
                .padding(.horizontal, 24)
                .padding(.top, 24)
                .padding(.bottom, 32)
            }
        }
        .overlay {
            if showConfetti, !reduceMotion {
                ConfettiView()
                    .allowsHitTesting(false)
                    .transition(.opacity)
            }
        }
        .onAppear {
            // 若綁定的任務已經被提前勾完成，toggle 預設就關閉
            if let attached = result.attached, attached.alreadyCompleted {
                markTaskCompleted = false
            }
            startCelebration()
        }
    }

    // MARK: - 慶祝台詞泡泡

    @ViewBuilder
    private var speechBubble: some View {
        if !petSpeech.celebrationLine.isEmpty {
            HStack(spacing: 6) {
                Text(petSpeech.celebrationLine)
                    .font(.callout)
                    .foregroundStyle(DSColor.inkDay.opacity(0.85))
                    .multilineTextAlignment(.center)
                if petSpeech.celebrationIsUsingAppleAI {
                    Image(systemName: "sparkles")
                        .font(.caption2)
                        .foregroundStyle(DSColor.ribbonBlue.opacity(0.7))
                        .accessibilityLabel("即時生成")
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(DSColor.ribbonCream.opacity(0.45))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .stroke(DSColor.ribbonBlue.opacity(0.28), lineWidth: 1)
            )
            .padding(.horizontal, 24)
            .padding(.top, 4)
            .id(petSpeech.celebrationLine)
            .transition(.opacity.combined(with: .move(edge: .top)))
            .animation(.easeInOut(duration: 0.3), value: petSpeech.celebrationLine)
            .accessibilityLabel("\(petDisplayName)說：\(petSpeech.celebrationLine)")
        }
    }

    // MARK: - 慶祝序列

    private func startCelebration() {
        // 1. 寵物說一句（同步 fallback 立即顯示，Apple AI 完成後自動升級）
        petSpeech.celebrate(
            petName: petDisplayName,
            moodValue: result.moodAfter,
            streakDays: petService.pet.streakDays,
            focusedMinutes: result.durationMinutes,
            taskTitle: result.attached?.displayTitle
        )

        // 2. 寵物進場
        if reduceMotion {
            petAppeared = true
        } else {
            withAnimation(.spring(response: 0.5, dampingFraction: 0.62).delay(0.05)) {
                petAppeared = true
            }
        }

        // 3. 心情條：從 before 填到 after
        moodFillFraction = Double(result.moodBefore) / 100.0
        let targetFraction = Double(result.moodAfter) / 100.0
        if reduceMotion {
            moodFillFraction = targetFraction
        } else {
            withAnimation(.easeOut(duration: 0.9).delay(0.25)) {
                moodFillFraction = targetFraction
            }
        }

        // 4. 金幣 count-up
        runCoinCountUp()

        // 5. confetti
        if !reduceMotion {
            withAnimation(.easeIn(duration: 0.2).delay(0.1)) {
                showConfetti = true
            }
        }
    }

    private func runCoinCountUp() {
        let target = result.coinsEarned
        guard target > 0 else { displayedCoins = target; return }
        displayedCoins = 0
        let steps = min(target, 22)
        Task { @MainActor in
            for s in 1...steps {
                try? await Task.sleep(for: .milliseconds(30), clock: .continuous)
                withAnimation(.easeOut(duration: 0.12)) {
                    displayedCoins = Int((Double(target) * Double(s) / Double(steps)).rounded())
                }
            }
            withAnimation(.easeOut(duration: 0.12)) { displayedCoins = target }
        }
    }

    // MARK: - Sections

    @ViewBuilder
    private func attachedSection(_ attached: FocusAttachedInfo) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: attached.isSubTask ? "list.bullet.indent" : "checkmark.circle")
                    .foregroundStyle(DSColor.ribbonBlue)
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
                .fill(DSColor.ribbonBlue.opacity(0.10))
        )
    }

    private var moodRow: some View {
        VStack(spacing: 10) {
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
                        .contentTransition(.numericText())
                }
            }
            // 動畫心情條：從 before 填到 after
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.secondary.opacity(0.15))
                    Capsule()
                        .fill(
                            LinearGradient(
                                colors: [DSColor.ribbonMint, DSColor.moodHappy],
                                startPoint: .leading,
                                endPoint: .trailing
                            )
                        )
                        .frame(width: max(0, geo.size.width * moodFillFraction))
                }
            }
            .frame(height: 8)
            .accessibilityHidden(true)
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
                .contentTransition(.numericText())
        }
        .padding(.horizontal, 8)
    }

    // MARK: - Logic

    /// 是否要在結算畫面預覽「完成任務獎勵」這塊
    private var shouldShowTaskReward: Bool {
        guard let attached = result.attached else { return false }
        return !attached.alreadyCompleted && markTaskCompleted
    }

    /// 完成任務可獲得的獎勵預覽（反映當日剩餘上限；達上限則回 nil，不顯示該列）。
    private var taskRewardPreview: RewardEvent? {
        guard let attached = result.attached, !attached.alreadyCompleted else { return nil }
        let preview = min(15, petService.remainingTaskRewardBudget())
        guard preview > 0 else { return nil }
        return RewardEvent(coins: preview)
    }

    private func finalize() {
        if let attached = result.attached,
           !attached.alreadyCompleted,
           markTaskCompleted
        {
            appliedTaskOutcome = petService.applyTaskCompletion(
                taskID: attached.todoTaskID,
                subTaskID: attached.subTaskID
            )
        }
        registerReviewPromptOpportunity()
        petService.clearSessionResult()
        dismiss()
        // 通知首頁：result sheet 已開始 dismiss，接著彈出完成便利貼。
        // 專注金幣已於計時完成時發放並持久化；此處的 outcome 只關乎「附掛任務」是否完成。
        let note: TaskCompletionNote
        if case .saveFailed? = appliedTaskOutcome {
            // 任務勾選存檔失敗、已 rollback 為未完成：便利貼不可暗示任務完成，
            // 改為純「專注完成」並提示任務未儲存（專注獎勵本身已入帳）。
            HapticService.shared.error()
            note = TaskCompletionNote(
                title: "專注完成",
                durationMinutes: result.durationMinutes,
                coins: result.coinsEarned,
                warning: "任務狀態儲存失敗，請稍後再勾選一次"
            )
        } else {
            // 透過專注完成綁定任務時，獎勵分為「專注金幣 + 完成任務金幣」兩筆，
            // 便利貼分項顯示再給總計；未綁定任務時 taskBonus 為 nil，只顯示專注金幣。
            let taskBonus: Int = {
                if case .completed(let coins)? = appliedTaskOutcome { return coins }
                return 0
            }()
            note = TaskCompletionNote(
                title: result.attached?.displayTitle ?? "專注完成",
                durationMinutes: result.durationMinutes,
                coins: result.coinsEarned + taskBonus,
                focusCoins: result.coinsEarned,
                taskBonusCoins: taskBonus > 0 ? taskBonus : nil
            )
        }
        onCompleted?(note)
    }

    private func registerReviewPromptOpportunity() {
        guard !ProcessInfo.processInfo.arguments.contains("-ui-testing") else { return }
        guard !didRequestReview else { return }

        completedFocusCountForReview += 1
        guard completedFocusCountForReview >= 3 else { return }

        didRequestReview = true
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(650), clock: .continuous)
            requestReview()
        }
    }
}

// MARK: - ControlButton

private struct ControlButton: View {
    let systemImage: String
    let color: Color
    let size: CGFloat
    let accessibilityLabel: String
    let accessibilityIdentifier: String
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
        .accessibilityLabel(accessibilityLabel)
        .accessibilityIdentifier(accessibilityIdentifier)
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
                if selected < 60 || presetMinutes.contains(currentMinutes) {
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
        List {
            // 示範用：5 秒快速跑完整「專注 → 結算 → 寵物慶祝」流程（會被計為 1 分鐘獎勵）。
            HStack {
                Label("5 秒（示範）", systemImage: "bolt.fill")
                    .foregroundStyle(DSColor.warningOrange)
                Spacer()
                if selected < 60 {
                    Image(systemName: "checkmark")
                        .foregroundStyle(DSColor.ribbonBlue)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                selected = 5
                dismiss()
            }

            ForEach(presetMinutes, id: \.self) { minutes in
                HStack {
                    Text("\(minutes) 分鐘")
                    Spacer()
                    if selected >= 60 && Int(selected / 60) == minutes {
                        Image(systemName: "checkmark")
                            .foregroundStyle(DSColor.ribbonBlue)
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    selected = TimeInterval(minutes) * 60
                    dismiss()
                }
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
                .foregroundStyle(DSColor.inkDay)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(DSColor.notebookPaper.opacity(0.82), in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Confetti（自包含，無外部依賴；呼叫端需自行 gate reduceMotion）

private struct ConfettiView: View {
    private let pieceCount = 36
    private let palette: [Color] = [
        DSColor.ribbonMint, DSColor.ribbonBlue, DSColor.ribbonPink,
        DSColor.moodHappy, .yellow, DSColor.ribbonCream
    ]

    var body: some View {
        GeometryReader { geo in
            ZStack {
                ForEach(0..<pieceCount, id: \.self) { i in
                    ConfettiPiece(
                        color: palette[i % palette.count],
                        startX: CGFloat.random(in: 0...max(1, geo.size.width)),
                        canvasHeight: geo.size.height
                    )
                }
            }
        }
        .ignoresSafeArea()
    }
}

private struct ConfettiPiece: View {
    let color: Color
    let startX: CGFloat
    let canvasHeight: CGFloat

    @State private var fall = false
    private let pieceWidth = CGFloat.random(in: 6...11)
    private let aspect = CGFloat.random(in: 0.5...0.9)
    private let baseRotation = Double.random(in: 0...360)
    private let drift = CGFloat.random(in: -45...45)
    private let delay = Double.random(in: 0...0.45)
    private let duration = Double.random(in: 1.3...1.9)

    var body: some View {
        RoundedRectangle(cornerRadius: 2)
            .fill(color)
            .frame(width: pieceWidth, height: pieceWidth * aspect)
            .rotationEffect(.degrees(fall ? baseRotation + 260 : baseRotation))
            .position(
                x: startX + (fall ? drift : 0),
                y: fall ? canvasHeight + 40 : -30
            )
            .opacity(fall ? 0 : 1)
            .onAppear {
                withAnimation(.easeIn(duration: duration).delay(delay)) {
                    fall = true
                }
            }
    }
}
