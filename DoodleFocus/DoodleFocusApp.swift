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

    init() {
        do {
            let c = try ModelContainer(for: TodoTask.self, SubTask.self, DailyMission.self, PetStatus.self)
            container = c
            let mission = DailyMissionResetService(modelContainer: c)
            mission.registerBackgroundTask()
            _missionResetService = State(wrappedValue: mission)
            let timer = FocusTimerService()
            let pet = PetService(modelContainer: c)
            timer.onFocusCompleted = { duration, taskID, subID in
                let attached = pet.resolveAttachedInfo(taskID: taskID, subTaskID: subID)
                pet.focusCompleted(duration: duration, attached: attached)
                FocusLiveActivityManager.shared.end()
                // 完成專注後：取消缺席催促 + streak 保護通知，並依新 streak 重新排程
                Self.rescheduleNotifications(for: pet, clearMissed: true)
            }
            timer.onFocusInterrupted = {
                pet.focusInterrupted()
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
            timer.onDistracted = {
                pet.focusDistracted()
            }
            _timerService = State(wrappedValue: timer)
            _petService = State(wrappedValue: pet)
            // Widget 用：訂閱 SwiftData 變更，同步寫 snapshot 給主畫面 widget。
            _widgetSnapshotService = State(wrappedValue: WidgetSnapshotService(modelContainer: c))

            // 首次啟動：非阻塞地請求通知權限並排程
            Task { @MainActor in
                let granted = await NotificationService.shared.requestAuthorizationIfNeeded()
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
        }
        .modelContainer(container)
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .background {
                missionResetService.scheduleNextBackgroundTask()
                widgetSnapshotService.refresh()
            }
            if newPhase == .active {
                petService.checkIdleDecay()
                widgetSnapshotService.refresh()
                // 回前景時重新排程（寵物情緒/缺席天數可能在背景時改變）
                Self.rescheduleNotifications(for: petService, clearMissed: false)
            }
        }
    }

    // MARK: - Helpers

    /// 統一的通知重排：讀取寵物當下狀態，依 streak / 缺席情況重新排所有本地通知。
    @MainActor
    private static func rescheduleNotifications(for petService: PetService, clearMissed: Bool) {
        if clearMissed {
            NotificationService.shared.clearMissedAndStreakGuard()
        }
        NotificationService.shared.rescheduleAll(
            moodValue: petService.pet.mood,
            streakDays: petService.pet.streakDays,
            daysSinceLastFocus: petService.pet.daysSinceLastFocus(),
            hasFocusedToday: petService.pet.hasFocusedToday()
        )
    }
}
