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
                // 在派發前解析附掛任務，以便結算畫面顯示正確的任務名稱／已完成狀態
                let attached = pet.resolveAttachedInfo(taskID: taskID, subTaskID: subID)
                pet.focusCompleted(duration: duration, attached: attached)
                FocusLiveActivityManager.shared.end()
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
            _timerService = State(wrappedValue: timer)
            _petService = State(wrappedValue: pet)
            // Widget 用：訂閱 SwiftData 變更，同步寫 snapshot 給主畫面 widget。
            _widgetSnapshotService = State(wrappedValue: WidgetSnapshotService(modelContainer: c))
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
            }
        }
    }
}
