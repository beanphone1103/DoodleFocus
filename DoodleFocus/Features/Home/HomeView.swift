//
//  HomeView.swift
//  DoodleFocus
//
//  R2 — 首頁寵物劇場 + 可收合任務抽屜
//
//  上 60%：寵物劇場（PaperBackground 房間場景 + PetAnimationView）
//  下 40%：TaskDrawerView（NotebookPaperTop 撕邊 + 任務分組）
//
//  TaskCompleteNoteOverlay（完成便利貼）統一由本 View 管理，兩個觸發點都往上回調：
//    1. TaskDrawerView checkbox tap
//    2. FocusTimerView 結算 confirm（透過 onFocusSettled callback；R3 補齊）
//

import SwiftUI
import SwiftData
import Charts

struct HomeView: View {

    @Environment(PetService.self) private var petService
    @Environment(FocusTimerService.self) private var timerService
    @Environment(TimeOfDayThemeService.self) private var themeService
    @Environment(PetSpeechService.self) private var petSpeechService
    @Environment(FocusInsightService.self) private var focusInsightService

    @State private var showFocusTimer = false
    @State private var completionNote: TaskCompletionNote?
    /// 專注結算確認後暫存的便利貼，待結算 sheet 真正退場（onDisappear）才彈出
    @State private var pendingFocusNote: TaskCompletionNote?
    @State private var isTaskDrawerExpanded = false
    @State private var rewardResult: FocusSessionResult?
    @State private var showInsightSheet = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// 由 ContentView 傳入的底部安全區高度，用來把收合任務書按鈕墊到 tab bar 上方（裝置無關）。
    var bottomSafeInset: CGFloat = 0

    @Query(sort: \TodoTask.createdAt, order: .reverse)
    private var allTasks: [TodoTask]

    @Query(sort: \DailyMission.id)
    private var allMissions: [DailyMission]

    @Query(sort: \FocusSessionLog.endedAt, order: .reverse)
    private var focusSessionLogs: [FocusSessionLog]

    private var pet: PetStatus { petService.pet }
    private var isWorking: Bool { timerService.isRunning && !timerService.isPaused }

    var body: some View {
        GeometryReader { geo in
            let drawerHeight = expandedDrawerHeight(for: geo.size)
            let collapsedHeight = collapsedDrawerHeight

            ZStack(alignment: .bottom) {
                PaperBackground(theme: themeService.theme)
                    .ignoresSafeArea()

                if themeService.currentPhase == .day {
                    SunlightOverlay(intensity: 0.85)
                        .ignoresSafeArea()
                        .allowsHitTesting(false)
                        .transition(.opacity)
                        .animation(.easeInOut(duration: 1.2), value: themeService.currentPhase)
                }

                mainStage
                    .padding(.horizontal, 18)
                    .padding(.top, 12)
                    // +64：留出收合任務書按鈕（浮在 collapsedHeight 高度、約 52pt 高）的淨空，
                    // 避免卡片被書按鈕蓋住；劇場彈性高度會把卡片推到此保留區上緣。
                    .padding(.bottom, isTaskDrawerExpanded ? drawerHeight * 0.72 : collapsedHeight + 64)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)

                taskDrawer(height: drawerHeight, collapsedHeight: collapsedHeight)

                if let note = completionNote {
                    TaskCompleteNoteOverlay(note: note) {
                        completionNote = nil
                    }
                    .id(note.id)
                }
            }
        }
        .ignoresSafeArea(edges: .bottom)
        // 專注改全屏沉浸（計時中無法滑掉，issue 2 修復）
        .fullScreenCover(isPresented: $showFocusTimer) {
            FocusTimerView()
        }
        // 專注完成 → 收起全屏後，由首頁統一彈出結算/獎勵畫面，確保完成必有獎勵（issue 3 修復）
        .onChange(of: petService.lastSessionResult?.id) { _, newID in
            guard newID != nil, let result = petService.lastSessionResult else { return }
            showFocusTimer = false
            Task { @MainActor in
                try? await Task.sleep(for: .milliseconds(450), clock: .continuous)
                rewardResult = result
            }
        }
        .sheet(item: $rewardResult) { result in
            FocusSessionResultSheet(result: result, onCompleted: { note in
                // 先暫存；等 sheet 真正退場（onDisappear）才彈便利貼，避免在 sheet 背後播放
                pendingFocusNote = note
            })
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .onDisappear {
                    petService.clearSessionResult()
                    if let note = pendingFocusNote {
                        pendingFocusNote = nil
                        completionNote = note
                    }
                }
        }
        .sheet(isPresented: $showInsightSheet) {
            insightSheet
        }
    }

    private var mainStage: some View {
        VStack(spacing: isTaskDrawerExpanded ? 0 : 16) {
            if !isTaskDrawerExpanded {
                focusStatusPill
                appTitle
                if pet.streakDays >= 1 {
                    streakChip
                }
            }

            petTheaterZone
                .frame(maxWidth: .infinity)
                // 收合狀態下讓寵物劇場吸收剩餘高度，把下方卡片推到底部，消除底部死白。
                // 注意：不可加 layoutPriority(1)，否則劇場會優先吃光高度、把上方 streak chip 擠到後面重疊。
                .frame(
                    minHeight: isTaskDrawerExpanded ? 360 : 250,
                    maxHeight: isTaskDrawerExpanded ? 360 : .infinity
                )

            if !isTaskDrawerExpanded {
                todayPlanCard
                focusInsightChip
                    .padding(.top, 2)
            }
        }
    }

    /// 首頁去擁擠：洞察改為一行精簡入口，點開才看完整圖表（次層化）。
    private var focusInsightChip: some View {
        Button {
            HapticService.shared.tap()
            showInsightSheet = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "chart.bar.xaxis")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(DSColor.ribbonBlue)
                Text("專注洞察")
                    .font(DSFont.title(14))
                    .foregroundStyle(DSColor.inkDay.opacity(0.82))
                Spacer(minLength: 8)
                Text("今日 \(todayFocusMinutes) min")
                    .font(DSFont.caption(12))
                    .monospacedDigit()
                    .foregroundStyle(DSColor.inkSecondaryDay)
                Image(systemName: "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(DSColor.inkSecondaryDay.opacity(0.7))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(DSColor.notebookPaper.opacity(themeService.currentPhase == .night ? 0.88 : 0.78))
            )
            .overlay {
                JitterRoundedRectangle(cornerRadius: 14, amplitude: 0.8, seed: 719)
                    .stroke(DSColor.inkDay.opacity(0.20), lineWidth: 1)
                    .allowsHitTesting(false)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("homeInsightChip")
        .accessibilityLabel("專注洞察，今日 \(todayFocusMinutes) 分鐘，點開看詳情")
    }

    private var insightSheet: some View {
        NavigationStack {
            ScrollView {
                focusInsightCard
                    .padding(20)
            }
            .navigationTitle("專注洞察")
            .navigationBarTitleDisplayMode(.inline)
            .background(PaperBackground(theme: themeService.theme).ignoresSafeArea())
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("關閉") { showInsightSheet = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var todayPlanCard: some View {
        Button {
            HapticService.shared.tap()
            withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.86)) {
                isTaskDrawerExpanded = true
            }
        } label: {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 8) {
                    Image(systemName: "checklist.checked")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(DSColor.ribbonBlue)
                    Text("今天要完成")
                        .font(DSFont.title(15))
                        .foregroundStyle(DSColor.inkDay.opacity(0.86))
                    Spacer(minLength: 8)
                    Text(todayPlanProgressText)
                        .font(DSFont.caption(12))
                        .foregroundStyle(DSColor.inkSecondaryDay)
                        .monospacedDigit()
                }

                if todayPlanItems.isEmpty {
                    HStack(spacing: 8) {
                        Image(systemName: "plus.circle.fill")
                            .foregroundStyle(DSColor.ribbonMint)
                        Text("先新增一件今天的小事")
                            .font(DSFont.body(14))
                            .foregroundStyle(DSColor.inkSecondaryDay)
                        Spacer(minLength: 0)
                    }
                } else {
                    VStack(spacing: 5) {
                        ForEach(todayPlanItems.prefix(3), id: \.id) { task in
                            HStack(spacing: 8) {
                                Circle()
                                    .fill(priorityColor(task.priority).opacity(0.82))
                                    .frame(width: 7, height: 7)
                                Text(task.title)
                                    .font(DSFont.body(14))
                                    .foregroundStyle(DSColor.inkDay.opacity(0.82))
                                    .lineLimit(1)
                                Spacer(minLength: 0)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(DSColor.notebookPaper.opacity(themeService.currentPhase == .night ? 0.90 : 0.84))
            )
            .overlay {
                JitterRoundedRectangle(cornerRadius: 16, amplitude: 0.9, seed: 602)
                    .stroke(DSColor.inkDay.opacity(0.22), lineWidth: 1.1)
                    .allowsHitTesting(false)
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("homeTodayPlanCard")
        .accessibilityLabel(todayPlanAccessibilityLabel)
    }

    private var petTheaterZone: some View {
        ZStack {
            habitatScene

            VStack(spacing: 0) {
                speechBubble
                    .frame(maxWidth: 276)
                    .padding(.top, 14)

                Spacer(minLength: isTaskDrawerExpanded ? 40 : 28)

                PetAnimationView(
                    item: petService.resolvedActivePet(),
                    mood: pet.moodState,
                    isWorking: isWorking,
                    workActivity: timerService.currentActivity,
                    equippedItemIDs: pet.equippedItemIDs
                )
                .scaleEffect(isTaskDrawerExpanded ? 0.88 : 0.84)
                .offset(y: isTaskDrawerExpanded ? -2 : -6)
                .contentShape(Rectangle())
                .onTapGesture { tapPet() }
                .accessibilityIdentifier("homePetStage")
                .accessibilityAddTraits(.isButton)
                .accessibilityHint("點一下，換一句夥伴想說的話")

                Spacer(minLength: isTaskDrawerExpanded ? 18 : 10)
            }
            .padding(.horizontal, 18)
        }
        .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        .shadow(color: DSColor.inkDay.opacity(0.08), radius: 12, y: 6)
        .accessibilityElement(children: .contain)
        .task {
            refreshPetSpeech()
            while !Task.isCancelled {
                // 拉長到 60 秒：裝置端 Foundation Models 首次推論可能要數秒，
                // 間隔太短會在生成完成前就被下一輪 refresh 取消，導致永遠停在 fallback。
                try? await Task.sleep(for: .seconds(60))
                guard !Task.isCancelled else { return }
                refreshPetSpeech()
            }
        }
        .onChange(of: pet.mood) { _, _ in refreshPetSpeech() }
        .onChange(of: pet.streakDays) { _, _ in refreshPetSpeech() }
        .onChange(of: openTaskCount) { _, _ in refreshPetSpeech() }
        .onChange(of: todayFocusMinutes) { _, _ in refreshPetSpeech() }
        .onChange(of: timerService.isRunning) { _, _ in refreshPetSpeech() }
    }

    /// Apple Intelligence 生成時顯示的醒目標籤（fallback 時不顯示）。
    private var appleAIBadge: some View {
        HStack(spacing: 4) {
            Image(systemName: "sparkles")
                .font(.system(size: 9, weight: .bold))
            Text("Apple Intelligence 即時生成")
                .font(.system(size: 9, weight: .bold, design: .rounded))
        }
        .foregroundStyle(DSColor.premiumGold)
        .padding(.horizontal, 7)
        .padding(.vertical, 3)
        .background(Capsule().fill(DSColor.premiumGold.opacity(0.16)))
        .accessibilityLabel("由 Apple Intelligence 即時生成")
    }

    private var speechBubble: some View {
        VStack(alignment: .leading, spacing: 8) {
            if petSpeechService.isUsingAppleAI {
                appleAIBadge
                    .transition(.opacity)
            }

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: petSpeechService.isUsingAppleAI ? "sparkles" : "heart.fill")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(petSpeechService.isUsingAppleAI ? DSColor.premiumGold : DSColor.ribbonPink)
                    .padding(.top, 3)

                Text(petSpeechService.line)
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .foregroundStyle(DSColor.inkDay.opacity(0.78))
                    .lineLimit(2)
                    .minimumScaleFactor(0.82)
                    .fixedSize(horizontal: false, vertical: true)
                    .contentTransition(.opacity)
                    .animation(.easeInOut(duration: 0.28), value: petSpeechService.line)
            }

            if let action = speechAction {
                Button {
                    HapticService.shared.tap()
                    handleSpeechAction(action)
                } label: {
                    Label(action.title, systemImage: action.systemImage)
                        .font(.system(size: 12, weight: .bold, design: .rounded))
                        .foregroundStyle(DSColor.inkDay.opacity(0.82))
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            Capsule()
                                .fill(action.tint.opacity(0.28))
                                .overlay(
                                    Capsule()
                                        .strokeBorder(action.tint.opacity(0.46), lineWidth: 1)
                                )
                        )
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier(action.accessibilityIdentifier)
                .accessibilityLabel(action.title)
                .frame(maxWidth: .infinity, alignment: .trailing)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(DSColor.notebookPaper.opacity(0.90))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .strokeBorder(themeService.theme.ink.opacity(0.18), lineWidth: 1)
                )
        )
        .shadow(color: DSColor.inkDay.opacity(0.08), radius: 8, y: 4)
        .accessibilityIdentifier("homePetSpeechBubble")
        .accessibilityLabel("夥伴說，\(petSpeechService.line)")
    }

    private enum SpeechAction {
        case focus
        case tasks

        var title: String {
            switch self {
            case .focus: return "開始專注"
            case .tasks: return "查看待辦"
            }
        }

        var systemImage: String {
            switch self {
            case .focus: return "play.fill"
            case .tasks: return "book.closed.fill"
            }
        }

        var tint: Color {
            switch self {
            case .focus: return DSColor.premiumGold
            case .tasks: return DSColor.ribbonMint
            }
        }

        var accessibilityIdentifier: String {
            switch self {
            case .focus: return "petSpeechStartFocusButton"
            case .tasks: return "petSpeechOpenTasksButton"
            }
        }
    }

    private var speechAction: SpeechAction? {
        // 開始專注的入口統一由頂部 focusStatusPill 負責，對話泡泡不再重複放「開始專注」按鈕（去重）。
        // 僅在有未完成待辦時，保留輕量的「查看待辦」引導。
        guard !isWorking else { return nil }
        if openTaskCount > 0 { return .tasks }
        return nil
    }

    private func handleSpeechAction(_ action: SpeechAction) {
        switch action {
        case .focus:
            showFocusTimer = true
        case .tasks:
            withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.86)) {
                isTaskDrawerExpanded = true
            }
        }
    }

    /// 首頁連續專注天數徽章（streak）。
    private var streakChip: some View {
        HStack(spacing: 6) {
            Image(systemName: "flame.fill")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(DSColor.warningOrange)
            Text("連續專注 \(pet.streakDays) 天")
                .font(.system(size: 13, weight: .bold, design: .rounded))
                .foregroundStyle(DSColor.inkDay.opacity(0.82))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(
            Capsule()
                .fill(DSColor.notebookPaper.opacity(0.90))
                .overlay(
                    Capsule().strokeBorder(DSColor.warningOrange.opacity(0.42), lineWidth: 1.2)
                )
        )
        .accessibilityLabel("連續專注 \(pet.streakDays) 天")
    }

    private var focusStatusPill: some View {
        Button {
            HapticService.shared.tap()
            showFocusTimer = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: pet.moodState.systemImage)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(DSColor.premiumGold)

                VStack(alignment: .leading, spacing: 1) {
                    Text(timerService.isRunning ? "專注中" : "開始專注")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(DSColor.inkSecondaryDay)

                    Text(timerText)
                        .font(.system(size: 18, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(DSColor.inkDay)
                }

                Image(systemName: timerService.isRunning ? "timer" : "play.fill")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(DSColor.inkSecondaryDay)
            }
            .frame(minWidth: 210)
            .padding(.horizontal, 18)
            .padding(.vertical, 10)
            .background(
                Capsule()
                    .fill(DSColor.notebookPaper.opacity(0.88))
                    .overlay(
                        Capsule()
                            .strokeBorder(themeService.theme.ink.opacity(0.28), lineWidth: 1.5)
                    )
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("homeFocusShortcutButton")
        .accessibilityLabel(timerService.isRunning ? "專注中，剩餘 \(timerText)" : "開始專注")
    }

    private var focusInsightCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: focusInsightService.isUsingAppleAI ? "sparkles" : "chart.bar.xaxis")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(focusInsightService.isUsingAppleAI ? DSColor.premiumGold : DSColor.ribbonBlue)
                    .frame(width: 18)

                Text("專注洞察")
                    .font(DSFont.title(15))
                    .foregroundStyle(DSColor.inkDay.opacity(0.86))

                if focusInsightService.isUsingAppleAI {
                    appleAIBadge
                }

                Spacer(minLength: 8)

                Text("\(sevenDayFocusMinutes) min / 7日")
                    .font(DSFont.caption(12))
                    .monospacedDigit()
                    .foregroundStyle(DSColor.inkSecondaryDay)
            }

            HStack(alignment: .center, spacing: 12) {
                weekFocusChart
                    .frame(height: 72)
                    .layoutPriority(1)

                VStack(alignment: .leading, spacing: 6) {
                    insightMetric(title: "今日", value: "\(todayFocusMinutes)", unit: "min", tint: DSColor.ribbonBlue)
                    insightMetric(title: "完成率", value: "\(Int(sessionCompletionRate * 100))", unit: "%", tint: DSColor.ribbonMint)
                }
                .frame(width: 74, alignment: .leading)
            }

            Text(focusInsightService.insight)
                .font(DSFont.body(13))
                .foregroundStyle(DSColor.inkSecondaryDay)
                .lineLimit(2)
                .minimumScaleFactor(0.82)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(DSColor.notebookPaper.opacity(themeService.currentPhase == .night ? 0.88 : 0.82))
        )
        .overlay {
            JitterRoundedRectangle(cornerRadius: 16, amplitude: 0.9, seed: 718)
                .stroke(DSColor.inkDay.opacity(0.22), lineWidth: 1.1)
                .allowsHitTesting(false)
        }
        .task {
            refreshFocusInsight()
        }
        .onChange(of: insightSummary) { _, _ in
            refreshFocusInsight()
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("homeFocusInsightCard")
        .accessibilityLabel("專注洞察，七日專注 \(sevenDayFocusMinutes) 分鐘，今日 \(todayFocusMinutes) 分鐘，\(focusInsightService.insight)")
    }

    private var weekFocusChart: some View {
        Chart(focusDayChartPoints) { point in
            BarMark(
                x: .value("日期", point.label),
                y: .value("分鐘", point.minutes)
            )
            .foregroundStyle(point.isToday ? DSColor.premiumGold : DSColor.ribbonBlue)
            .cornerRadius(4)
        }
        .chartYScale(domain: 0...max(30, focusDayChartPoints.map(\.minutes).max() ?? 0))
        .chartXAxis {
            AxisMarks { _ in
                AxisValueLabel()
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .foregroundStyle(DSColor.inkSecondaryDay.opacity(0.78))
            }
        }
        .chartYAxis(.hidden)
        .chartPlotStyle { plot in
            plot
                .background(themeService.theme.ink.opacity(0.035))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    private func insightMetric(title: String, value: String, unit: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(DSFont.caption(10))
                .foregroundStyle(DSColor.inkSecondaryDay)
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(value)
                    .font(DSFont.title(17))
                    .monospacedDigit()
                Text(unit)
                    .font(DSFont.caption(9))
            }
            .foregroundStyle(tint)
            .lineLimit(1)
            .minimumScaleFactor(0.72)
        }
    }

    private struct FocusDayChartPoint: Identifiable, Equatable {
        let id: Date
        let label: String
        let minutes: Int
        let isToday: Bool
    }

    private var focusDayChartPoints: [FocusDayChartPoint] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        return (0..<7).compactMap { offset in
            guard let day = calendar.date(byAdding: .day, value: offset - 6, to: today) else { return nil }
            let nextDay = calendar.date(byAdding: .day, value: 1, to: day) ?? day
            let seconds = focusSessionLogs
                .filter { $0.endedAt >= day && $0.endedAt < nextDay && $0.outcome == .completed }
                .reduce(0) { $0 + $1.durationSeconds }
            return FocusDayChartPoint(
                id: day,
                label: weekdayLabel(for: day),
                minutes: Int(seconds / 60),
                isToday: calendar.isDateInToday(day)
            )
        }
    }

    private func weekdayLabel(for date: Date) -> String {
        let symbols = ["日", "一", "二", "三", "四", "五", "六"]
        let weekday = Calendar.current.component(.weekday, from: date)
        return symbols[max(0, min(symbols.count - 1, weekday - 1))]
    }

    private var insightSummary: FocusInsightSummary {
        let best = bestFocusDay
        return FocusInsightSummary(
            todayMinutes: todayFocusMinutes,
            sevenDayMinutes: sevenDayFocusMinutes,
            completedSessions: completedSessionCount,
            completionRate: sessionCompletionRate,
            bestDayLabel: best.label,
            bestDayMinutes: best.minutes,
            openTaskCount: openTaskCount,
            streakDays: pet.streakDays
        )
    }

    private var appTitle: some View {
        Text("DoodleFocus")
            .font(.system(size: 38, weight: .bold, design: .rounded))
            .foregroundStyle(themeService.theme.ink.opacity(0.68))
            .overlay(alignment: .leading) {
                Image(systemName: "sparkle")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(DSColor.premiumGold.opacity(0.75))
                    .offset(x: -24, y: -18)
            }
            .overlay(alignment: .trailing) {
                Image(systemName: "sparkle")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(DSColor.ribbonPink.opacity(0.85))
                    .offset(x: 22, y: -8)
            }
            .minimumScaleFactor(0.82)
            .lineLimit(1)
            .accessibilityAddTraits(.isHeader)
    }

    private var habitatScene: some View {
        GeometryReader { proxy in
            Image(habitatAssetName)
                .resizable()
                .interpolation(.medium)
                .scaledToFill()
                .frame(width: proxy.size.width, height: proxy.size.height)
                .clipped()
        }
        .background(sceneGradient)
    }

    private var habitatAssetName: String {
        switch themeService.currentPhase {
        case .day: return "HabitatDay"
        case .sunset: return "HabitatSunset"
        case .night: return "HabitatNight"
        }
    }

    private var cozyWindow: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(windowFill)
                .frame(width: 112, height: 92)
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(themeService.theme.ink.opacity(0.36), lineWidth: 1.6)
                )

            Rectangle()
                .fill(themeService.theme.ink.opacity(0.20))
                .frame(width: 1.5, height: 86)
            Rectangle()
                .fill(themeService.theme.ink.opacity(0.18))
                .frame(width: 104, height: 1.5)

            if themeService.currentPhase != .night {
                SunlightOverlay(intensity: 0.38)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .frame(width: 112, height: 92)
                    .allowsHitTesting(false)
            }
        }
    }

    private var wallShelf: some View {
        VStack(alignment: .trailing, spacing: 5) {
            HStack(alignment: .bottom, spacing: 4) {
                ForEach(0..<4, id: \.self) { index in
                    RoundedRectangle(cornerRadius: 2)
                        .fill(bookColor(index).opacity(themeService.currentPhase == .night ? 0.72 : 0.88))
                        .frame(width: 9, height: CGFloat(26 + index % 2 * 8))
                        .overlay(
                            RoundedRectangle(cornerRadius: 2)
                                .stroke(themeService.theme.ink.opacity(0.16), lineWidth: 0.8)
                        )
                }
                Circle()
                    .fill(DSColor.premiumGold.opacity(0.62))
                    .frame(width: 18, height: 18)
                    .overlay(Circle().stroke(themeService.theme.ink.opacity(0.16), lineWidth: 0.8))
            }

            RoundedRectangle(cornerRadius: 4)
                .fill(themeService.theme.ink.opacity(0.32))
                .frame(width: 92, height: 5)
        }
    }

    private var plantCorner: some View {
        VStack(spacing: -4) {
            HStack(spacing: -4) {
                leaf(rotation: -30, color: DSColor.ribbonMint)
                leaf(rotation: 12, color: DSColor.moodNeutral)
                leaf(rotation: 38, color: DSColor.ribbonMint.opacity(0.92))
            }

            Trapezoid()
                .fill(DSColor.ribbonCream.opacity(themeService.currentPhase == .night ? 0.52 : 0.76))
                .frame(width: 42, height: 30)
                .overlay(
                    Trapezoid()
                        .stroke(themeService.theme.ink.opacity(0.22), lineWidth: 1.2)
                )
        }
        .opacity(themeService.currentPhase == .night ? 0.82 : 1)
    }

    private func leaf(rotation: Double, color: Color) -> some View {
        Ellipse()
            .fill(color.opacity(themeService.currentPhase == .night ? 0.62 : 0.84))
            .frame(width: 20, height: 34)
            .rotationEffect(.degrees(rotation))
            .overlay(
                Ellipse()
                    .stroke(themeService.theme.ink.opacity(0.14), lineWidth: 0.8)
                    .rotationEffect(.degrees(rotation))
            )
    }

    private var deskSurface: some View {
        VStack(spacing: 0) {
            Spacer()
            UnevenRoundedRectangle(topLeadingRadius: 34, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 34)
                .fill(deskFill)
                .frame(height: 78)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(themeService.theme.ink.opacity(0.20))
                        .frame(height: 1.2)
                }
        }
    }

    private var petRug: some View {
        Ellipse()
            .fill(
                LinearGradient(
                    colors: [
                        DSColor.ribbonMint.opacity(themeService.currentPhase == .night ? 0.28 : 0.44),
                        DSColor.ribbonPink.opacity(themeService.currentPhase == .night ? 0.18 : 0.30),
                        DSColor.ribbonCream.opacity(themeService.currentPhase == .night ? 0.14 : 0.28)
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .overlay(
                Ellipse()
                    .stroke(themeService.theme.ink.opacity(0.18), lineWidth: 1.2)
            )
    }

    private var wallPattern: some View {
        VStack(spacing: 16) {
            ForEach(0..<7, id: \.self) { _ in
                Rectangle()
                    .fill(themeService.theme.ink.opacity(themeService.currentPhase == .night ? 0.035 : 0.045))
                    .frame(height: 1)
            }
        }
        .padding(.horizontal, 20)
    }

    @ViewBuilder
    private var sceneCelestial: some View {
        switch themeService.currentPhase {
        case .day:
            Image(systemName: "sun.max.fill")
                .font(.system(size: 50, weight: .regular))
                .foregroundStyle(Color.orange.opacity(0.72))
        case .sunset:
            Image(systemName: "sun.horizon.fill")
                .font(.system(size: 50, weight: .regular))
                .foregroundStyle(DSColor.warningOrange.opacity(0.70))
        case .night:
            Image(systemName: "moon.stars")
                .font(.system(size: 50, weight: .regular))
                .foregroundStyle(themeService.theme.ink.opacity(0.72))
        }
    }

    private var sceneGradient: LinearGradient {
        switch themeService.currentPhase {
        case .day:
            return LinearGradient(
                colors: [
                    Color(red: 0.78, green: 0.88, blue: 0.86),
                    Color(red: 0.96, green: 0.90, blue: 0.74),
                    Color(red: 0.93, green: 0.82, blue: 0.70)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .sunset:
            return LinearGradient(
                colors: [
                    Color(red: 0.88, green: 0.70, blue: 0.66),
                    Color(red: 0.98, green: 0.82, blue: 0.58),
                    Color(red: 0.70, green: 0.78, blue: 0.74).opacity(0.76)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        case .night:
            return LinearGradient(
                colors: [
                    Color(red: 0.30, green: 0.33, blue: 0.43),
                    Color(red: 0.54, green: 0.50, blue: 0.46),
                    Color(red: 0.35, green: 0.44, blue: 0.42)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        }
    }

    private var deskFill: Color {
        switch themeService.currentPhase {
        case .day: return Color(red: 0.82, green: 0.68, blue: 0.50).opacity(0.42)
        case .sunset: return Color(red: 0.76, green: 0.54, blue: 0.44).opacity(0.46)
        case .night: return Color(red: 0.42, green: 0.35, blue: 0.34).opacity(0.56)
        }
    }

    private var windowFill: Color {
        switch themeService.currentPhase {
        case .day: return Color(red: 0.84, green: 0.91, blue: 0.90).opacity(0.68)
        case .sunset: return Color(red: 0.95, green: 0.75, blue: 0.68).opacity(0.62)
        case .night: return Color(red: 0.54, green: 0.56, blue: 0.66).opacity(0.72)
        }
    }

    private func bookColor(_ index: Int) -> Color {
        switch index {
        case 0: return DSColor.ribbonBlue
        case 1: return DSColor.ribbonPink
        case 2: return DSColor.ribbonCream
        default: return DSColor.ribbonMint
        }
    }

    @ViewBuilder
    private func taskDrawer(height: CGFloat, collapsedHeight: CGFloat) -> some View {
        if isTaskDrawerExpanded {
            VStack(spacing: 0) {
                drawerHandle

                TaskDrawerView(completionNote: $completionNote)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            .frame(height: height, alignment: .top)
            .frame(maxWidth: .infinity)
            .background(DSColor.notebookTaskPaper)
            .clipShape(UnevenRoundedRectangle(topLeadingRadius: 24, bottomLeadingRadius: 0, bottomTrailingRadius: 0, topTrailingRadius: 24))
            .overlay(alignment: .top) {
                NotebookPaperTop(scallopWidth: 27)
                    .fill(DSColor.notebookTaskPaper)
                    .frame(height: 28)
                    .offset(y: -21)
                    .allowsHitTesting(false)
            }
            .shadow(color: DSColor.inkDay.opacity(0.12), radius: 16, y: -5)
            .transition(.move(edge: .bottom).combined(with: .opacity))
            .accessibilityIdentifier("homeTaskDrawer")
        } else {
            collapsedTaskBookButton
                .padding(.trailing, 22)
                .padding(.bottom, collapsedHeight)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                .transition(.scale(scale: 0.86).combined(with: .opacity))
        }
    }

    private var collapsedTaskBookButton: some View {
        Button {
            HapticService.shared.tap()
            withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.86)) {
                isTaskDrawerExpanded = true
            }
        } label: {
            ZStack(alignment: .topTrailing) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(DSColor.notebookTaskPaper)
                        .frame(width: 58, height: 52)
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .strokeBorder(DSColor.inkDay.opacity(0.28), lineWidth: 1.4)
                        )
                        .shadow(color: DSColor.inkDay.opacity(0.16), radius: 8, y: 4)

                    HStack(spacing: 4) {
                        Rectangle()
                            .fill(DSColor.inkDay.opacity(0.16))
                            .frame(width: 1.2, height: 34)

                        VStack(alignment: .leading, spacing: 5) {
                            ForEach(0..<4, id: \.self) { _ in
                                Capsule()
                                    .fill(DSColor.notebookRuleLine.opacity(0.28))
                                    .frame(width: 28, height: 1.4)
                            }
                        }
                    }
                    .offset(x: 2)

                    Image(systemName: "book.closed.fill")
                        .font(.system(size: 23, weight: .semibold))
                        .foregroundStyle(DSColor.inkDay.opacity(0.80))
                }

                if openTaskCount > 0 {
                    Text("\(min(openTaskCount, 99))")
                        .font(.system(size: 10, weight: .bold, design: .rounded))
                        .foregroundStyle(DSColor.notebookPaper)
                        .monospacedDigit()
                        .padding(.horizontal, 5)
                        .frame(minWidth: 20, minHeight: 20)
                        .background(DSColor.stampRed, in: Capsule())
                        .offset(x: 7, y: -7)
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("taskDrawerBookButton")
        .accessibilityLabel("展開待辦清單")
        .accessibilityValue(openTaskCount > 0 ? "\(openTaskCount) 件未完成" : "沒有未完成待辦")
        .accessibilityAddTraits(.isButton)
    }

    private var drawerHandle: some View {
        Button {
            HapticService.shared.tap()
            withAnimation(reduceMotion ? nil : .spring(response: 0.36, dampingFraction: 0.86)) {
                isTaskDrawerExpanded.toggle()
            }
        } label: {
            VStack(spacing: isTaskDrawerExpanded ? 7 : 10) {
                if isTaskDrawerExpanded {
                    Capsule()
                        .fill(DSColor.inkDay.opacity(0.34))
                        .frame(width: 54, height: 4)
                }

                HStack(spacing: 10) {
                    Image(systemName: isTaskDrawerExpanded ? "chevron.down" : "list.bullet.rectangle.portrait.fill")
                        .font(.system(size: isTaskDrawerExpanded ? 12 : 18, weight: .bold))
                    Text(isTaskDrawerExpanded ? "待辦清單" : "展開待辦")
                        .font(.system(size: isTaskDrawerExpanded ? 21 : 18, weight: .semibold, design: .rounded))

                    if !isTaskDrawerExpanded {
                        Image(systemName: "chevron.up.circle.fill")
                            .font(.system(size: 18, weight: .semibold))
                    }
                }
                .foregroundStyle(DSColor.inkDay.opacity(0.82))
                .padding(.horizontal, isTaskDrawerExpanded ? 0 : 18)
                .padding(.vertical, isTaskDrawerExpanded ? 0 : 10)
                .background {
                    if !isTaskDrawerExpanded {
                        Capsule()
                            .fill(DSColor.ribbonMint.opacity(0.24))
                            .overlay(
                                Capsule()
                                    .strokeBorder(DSColor.inkDay.opacity(0.18), lineWidth: 1)
                            )
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.top, isTaskDrawerExpanded ? 18 : 14)
            .padding(.bottom, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("taskDrawerToggleButton")
        .accessibilityLabel(isTaskDrawerExpanded ? "收起待辦清單" : "展開待辦清單")
        .accessibilityValue(isTaskDrawerExpanded ? "expanded" : "collapsed")
        .accessibilityAddTraits(.isButton)
    }

    private var coinsBadge: some View {
        HStack(spacing: 4) {
            Image(systemName: "dollarsign.circle.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(.yellow)
            Text("\(pet.coins)")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(themeService.theme.ink)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(DSColor.notebookPaper.opacity(0.88))
                .overlay(
                    Capsule()
                        .strokeBorder(themeService.theme.ink.opacity(0.20), lineWidth: 1)
                )
        )
        .shadow(color: DSColor.inkDay.opacity(0.10), radius: 4, y: 2)
    }

    private var timerText: String {
        let seconds = Int(max(0, timerService.timeRemaining))
        return String(format: "%02d:%02d", seconds / 60, seconds % 60)
    }

    /// 點擊寵物：換一句夥伴想說的話（即時切到下一句 fallback，並重新觸發 Apple AI 生成）。
    private func tapPet() {
        HapticService.shared.tap()
        refreshPetSpeech()
    }

    private func refreshPetSpeech() {
        petSpeechService.refresh(
            petName: petService.resolvedActivePet()?.name ?? "小熊",
            moodValue: pet.mood,
            streakDays: pet.streakDays,
            openTaskCount: openTaskCount,
            todayFocusMinutes: todayFocusMinutes,
            isWorking: isWorking
        )
    }

    private func refreshFocusInsight() {
        focusInsightService.refresh(summary: insightSummary)
    }

    private var openTaskCount: Int {
        allTasks.filter { !$0.isCompleted }.count
    }

    private var todayPlanItems: [TodoTask] {
        let calendar = Calendar.current
        return allTasks
            .filter { task in
                guard !task.isCompleted else { return false }
                guard let due = task.dueDate else { return false }
                return calendar.isDateInToday(due)
            }
            .sorted {
                if $0.priority != $1.priority { return $0.priority > $1.priority }
                return $0.createdAt < $1.createdAt
            }
    }

    private var completedTodayTaskCount: Int {
        let calendar = Calendar.current
        return allTasks.filter { task in
            guard task.isCompleted, let due = task.dueDate else { return false }
            return calendar.isDateInToday(due)
        }.count
    }

    private var todayPlanProgressText: String {
        let total = completedTodayTaskCount + todayPlanItems.count
        guard total > 0 else { return "0 件" }
        return "\(completedTodayTaskCount)/\(total)"
    }

    private var todayPlanAccessibilityLabel: String {
        if todayPlanItems.isEmpty {
            return "今天要完成，尚未設定今日任務"
        }
        let titles = todayPlanItems.prefix(3).map(\.title).joined(separator: "，")
        return "今天要完成，\(todayPlanProgressText)，\(titles)"
    }

    private func priorityColor(_ priority: Int) -> Color {
        switch priority {
        case 2: return DSColor.stampRed
        case 1: return DSColor.premiumGold
        default: return DSColor.ribbonMint
        }
    }

    private var completedMissionCount: Int {
        allMissions.filter(\.isCompleted).count
    }

    private var todayFocusMinutes: Int {
        focusMinutes(since: Calendar.current.startOfDay(for: Date()))
    }

    private var sevenDayFocusMinutes: Int {
        let start = Calendar.current.date(byAdding: .day, value: -6, to: Calendar.current.startOfDay(for: Date())) ?? Date()
        return focusMinutes(since: start)
    }

    private var completedSessionCount: Int {
        sevenDaySessionLogs.filter { $0.outcome == .completed }.count
    }

    private var sessionCompletionRate: Double {
        guard !sevenDaySessionLogs.isEmpty else { return 0 }
        return Double(completedSessionCount) / Double(sevenDaySessionLogs.count)
    }

    private var bestFocusDay: FocusDayChartPoint {
        focusDayChartPoints.max {
            if $0.minutes != $1.minutes { return $0.minutes < $1.minutes }
            return $0.id < $1.id
        } ?? FocusDayChartPoint(id: Date(), label: "今", minutes: 0, isToday: true)
    }

    private var sevenDaySessionLogs: [FocusSessionLog] {
        let start = Calendar.current.date(byAdding: .day, value: -6, to: Calendar.current.startOfDay(for: Date())) ?? Date()
        return focusSessionLogs.filter { $0.endedAt >= start }
    }

    private func focusMinutes(since startDate: Date) -> Int {
        let seconds = focusSessionLogs
            .filter { $0.endedAt >= startDate && $0.outcome == .completed }
            .reduce(0) { $0 + $1.durationSeconds }
        return Int(seconds / 60)
    }

    // 收合任務書按鈕需墊在 tab bar 上方：geo 底部會延伸進底部安全區，故以 bottomSafeInset
    // 為基準再加小邊距，確保按鈕緊貼 tab bar 上緣又不被 tab bar 遮住（裝置無關）。
    private var collapsedDrawerHeight: CGFloat { bottomSafeInset + 16 }

    private func expandedDrawerHeight(for size: CGSize) -> CGFloat {
        min(max(size.height * 0.52, 410), size.height * 0.68)
    }
}

private struct Trapezoid: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.minX + rect.width * 0.18, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX - rect.width * 0.18, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()
        return path
    }
}
