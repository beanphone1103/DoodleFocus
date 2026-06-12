import SwiftUI
import SwiftData

@main
struct DoodleFocusApp: App {

    @Environment(\.scenePhase) private var scenePhase

    let container: ModelContainer
    @State private var timerService: FocusTimerService
    @State private var missionResetService: DailyMissionResetService
    @State private var petService: PetService
    @State private var widgetSnapshotService: WidgetSnapshotService
    /// Stage 7：挽救事件分派器。由 App 根層建立，UI layer 之後會把自己設為 `delegate`。
    /// 未指派 delegate 前，所有 event 由內建 NoOp 回 `.declined`（行為與 Stage 6 完全一致）。
    @State private var recoveryCoordinator: RecoveryCoordinator
    /// Stage 7：StoreKit 2 Premium 訂閱 store。App init 最早期啟動 Transaction.updates 監聽。
    @State private var premiumStore: PremiumStore
    /// Stage 7 / C6：Premium 用戶 streak freeze delegate。
    /// `recoveryCoordinator.delegate` 為 weak，因此這裡用 @State 強持有，避免被釋放。
    @State private var premiumRecoveryDelegate: PremiumRecoveryDelegate
    /// R2：時段主題服務（日 / 黃昏 / 夜；TimeOfDayThemeService 已 @MainActor @Observable）
    @State private var timeOfDayTheme = TimeOfDayThemeService()
    /// R2：背景聲景服務（stub；R4 把 m4a 放進 bundle 即自動接通）
    @State private var audio = AudioService()
    /// Apple AI / fallback 寵物主動說話服務。
    @State private var petSpeech = PetSpeechService()
    /// Apple AI / fallback 首頁專注洞察服務。
    @State private var focusInsight = FocusInsightService()

    init() {
        do {
            let schema = Schema(versionedSchema: DoodleFocusSchemaV1_1.self)
            let isUITesting = ProcessInfo.processInfo.arguments.contains("-ui-testing")
            let c: ModelContainer
            if isUITesting {
                let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: true)
                c = try ModelContainer(
                    for: schema,
                    migrationPlan: DoodleFocusMigrationPlan.self,
                    configurations: configuration
                )
                Self.seedUITestFixture(in: c)
            } else {
                // 正式 store：走有恢復能力的入口，升級失敗也不會 fatalError。
                c = try DoodleFocusStore.makeContainer(
                    schema: schema,
                    migrationPlan: DoodleFocusMigrationPlan.self
                )
            }
            container = c
            let mission = DailyMissionResetService(modelContainer: c)
            mission.registerBackgroundTask()
            _missionResetService = State(wrappedValue: mission)
            let timer = FocusTimerService()
            let coordinator = RecoveryCoordinator()
            let pet = PetService(modelContainer: c, recoveryCoordinator: coordinator)
            timer.onFocusCompleted = { duration, plannedDuration, startedAt, taskID, subID, activity in
                let attached = pet.resolveAttachedInfo(taskID: taskID, subTaskID: subID)
                pet.focusCompleted(
                    duration: duration,
                    plannedDuration: plannedDuration,
                    startedAt: startedAt,
                    activity: activity,
                    attached: attached
                )
                FocusLiveActivityManager.shared.end()
                // 完成專注後：取消缺席催促 + streak 保護通知，並依新 streak 重新排程
                Self.rescheduleNotifications(for: pet, clearMissed: true)
            }
            timer.onFocusInterrupted = { elapsed, plannedDuration, startedAt, taskID, subID, activity in
                pet.focusInterrupted(
                    elapsed: elapsed,
                    plannedDuration: plannedDuration,
                    startedAt: startedAt,
                    taskID: taskID,
                    subTaskID: subID,
                    activity: activity
                )
                FocusLiveActivityManager.shared.end()
            }
            timer.onActivityUpdate = { remaining in
                FocusLiveActivityManager.shared.update(
                    timeRemaining: remaining,
                    moodValue: pet.pet.mood
                )
            }
            timer.onGracePeriodStart = { [weak timer] in
                FocusLiveActivityManager.shared.showDistractedWarning(
                    timeRemaining: timer?.timeRemaining ?? 0,
                    moodValue: pet.pet.mood
                )
            }
            timer.onReturnedInTime = {
                FocusLiveActivityManager.shared.clearDistracted()
            }
            timer.onDistracted = { [weak timer] in
                // Stage 7：改走可挽救路徑。無 delegate（或 delegate declined）時由 PetService 內部退回 focusDistracted()。
                let elapsed = (timer?.totalTime ?? 0) - (timer?.timeRemaining ?? 0)
                Task { @MainActor in
                    await pet.handleFocusDistracted(sessionElapsed: elapsed)
                }
            }
            _timerService = State(wrappedValue: timer)
            _petService = State(wrappedValue: pet)
            _recoveryCoordinator = State(wrappedValue: coordinator)

            // Stage 7：PremiumStore 建立 + 非阻塞啟動。
            // 設計考量（Stage 7 §2.6 / 風險表）：
            //   在其他 Task 可能觸及 entitlement 之前，盡早啟動 Transaction.updates 監聽。
            //   使用 Task 而非 await，避免阻塞 App init；UI 元件若早於 refreshEntitlement 完成被渲染，
            //   會觀察到 entitlement = .inactive + isEntitlementResolved = false，可據此 disable IAP 按鈕。
            let store = PremiumStore()
            _premiumStore = State(wrappedValue: store)
            Task { @MainActor in
                await store.start()
            }

            // Stage 7 / C6：將 Premium delegate 掛上 RecoveryCoordinator。
            // 順序重點：先 _premiumRecoveryDelegate 強持有，再賦值給 coordinator.delegate（weak），
            // 否則 weak ref 會立刻變 nil。
            let recoveryDelegate = PremiumRecoveryDelegate(premiumStore: store)
            _premiumRecoveryDelegate = State(wrappedValue: recoveryDelegate)
            coordinator.delegate = recoveryDelegate
            // Widget 用：訂閱 SwiftData 變更，同步寫 snapshot 給主畫面 widget。
            _widgetSnapshotService = State(wrappedValue: WidgetSnapshotService(modelContainer: c))

            // P2-1：閃退保護補發。
            // 情境涵蓋：
            //   1. 上次完成專注但 onFocusCompleted 執行中 crash
            //   2. 上次冷啟動發現計時已過期（restoreStateIfNeeded 只寫 pendingReward）
            // 此處在所有 service 裝配完成後同步補發一次；PetService 會在 save 成功時清除標記。
            pet.redeemPendingRewardIfAny()

            // 首次啟動：只靜默檢查既有通知權限，避免系統對話框遮住首頁寵物動畫。
            // 真正請求權限改由使用者開始專注時觸發。
            Task { @MainActor in
                let granted = await NotificationService.shared.hasNotificationAuthorization()
                if granted {
                    Self.rescheduleNotifications(for: pet, clearMissed: false)
                }
            }
        } catch {
            fatalError("Failed to create ModelContainer: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environment(timerService)
                .environment(missionResetService)
                .environment(petService)
                .environment(widgetSnapshotService)
                .environment(recoveryCoordinator)
                .environment(premiumStore)
                // R2：時段主題 + 聲景
                .environment(timeOfDayTheme)
                .environment(audio)
                .environment(petSpeech)
                .environment(focusInsight)
        }
        .modelContainer(container)
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background {
                missionResetService.scheduleNextBackgroundTask()
                widgetSnapshotService.refresh()
            }
            if newPhase == .active {
                // R2：回前景時刷新時段主題
                timeOfDayTheme.refresh()
                petService.checkIdleDecay()
                widgetSnapshotService.refresh()
                // 回前景時重新排程（寵物情緒/缺席天數可能在背景時改變）
                Self.rescheduleNotifications(for: petService, clearMissed: false)
                // Stage 7：檢查 streak 是否瀕危（達警戒時點且今日未 focus）
                // 無 delegate / declined 時此 call 無副作用，與 Stage 6 行為一致
                Task { @MainActor in
                    await petService.checkStreakAtRisk()
                }
            }
        }
    }

    // MARK: - Helpers

    /// 統一的通知重排：讀取寵物當下狀態，依 streak / 缺席情況重新排所有本地通知。
    ///
    /// rescheduleAll 已轉為 async（Swift 6 strict concurrency 規避 Sendable closure 警告），
    /// 由本 helper 同步入口包成 Task 餵給 caller，維持原本「呼叫即排程」的使用方式。
    @MainActor
    private static func rescheduleNotifications(for petService: PetService, clearMissed: Bool) {
        if clearMissed {
            NotificationService.shared.clearMissedAndStreakGuard()
        }
        // 在 MainActor 上下文建立 Task，繼承 MainActor 隔離；不需顯式標 @MainActor
        let moodValue = petService.pet.mood
        let streakDays = petService.pet.streakDays
        let daysSinceLastFocus = petService.pet.daysSinceLastFocus()
        let hasFocusedToday = petService.pet.hasFocusedToday()
        Task {
            await NotificationService.shared.rescheduleAll(
                moodValue: moodValue,
                streakDays: streakDays,
                daysSinceLastFocus: daysSinceLastFocus,
                hasFocusedToday: hasFocusedToday
            )
        }
    }

    @MainActor
    private static func seedUITestFixture(in container: ModelContainer) {
        let context = container.mainContext

        let pet = PetStatus()
        pet.coins = 1_200
        pet.ownedPetIDs = ["pet_bear", "pet_rabbit"]
        pet.activePetID = "pet_bear"
        pet.streakDays = 3
        context.insert(pet)
        context.insert(
            FocusSessionLog(
                startedAt: Calendar.current.date(byAdding: .minute, value: -25, to: Date()) ?? Date(),
                durationSeconds: 25 * 60,
                plannedSeconds: 25 * 60,
                outcome: .completed,
                activity: .study
            )
        )

        let task = TodoTask(title: "UI 測試任務", priority: 2, dueDate: Date(), notes: "Fixture for release hardening UI tests")
        task.tagID = "builtin.study"
        let subTask = SubTask(title: "UI 測試子任務")
        task.subTasks.append(subTask)
        context.insert(task)

        context.insert(DailyMission(title: "完成一段 UI 測試專注", targetValue: 1, rewardAmount: 10))
        TaskTag.builtInSeeds.forEach { context.insert($0) }

        try? context.save()
    }
}
