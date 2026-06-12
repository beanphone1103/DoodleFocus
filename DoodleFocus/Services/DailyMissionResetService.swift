import Foundation
import BackgroundTasks
import SwiftData

@MainActor
@Observable
final class DailyMissionResetService {

    // nonisolated: 允許 nonisolated 的 registerBackgroundTask() 讀取此常數。
    // String 為 Sendable 且為 let，沒有並發安全疑慮。
    nonisolated static let backgroundTaskIdentifier = "com.doodlefocus.dailyReset"

    private let modelContext: ModelContext

    // 接受 ModelContainer，建立獨立 context 避免佔用 mainContext
    init(modelContainer: ModelContainer) {
        self.modelContext = ModelContext(modelContainer)
    }

    // MARK: - Registration
    // nonisolated: BGTaskScheduler.register 必須在 MainActor 之外可呼叫
    nonisolated func registerBackgroundTask() {
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: DailyMissionResetService.backgroundTaskIdentifier,
            using: nil
        ) { task in
            guard let refreshTask = task as? BGAppRefreshTask else {
                task.setTaskCompleted(success: false)
                return
            }
            // [weak self] 避免 retain cycle；@MainActor 確保 ModelContext 操作安全
            Task { @MainActor [weak self] in
                guard let self else {
                    task.setTaskCompleted(success: false)
                    return
                }
                await self.handleBackgroundTask(refreshTask)
            }
        }
    }

    // MARK: - Background Task Handler
    private func handleBackgroundTask(_ task: BGAppRefreshTask) async {
        // 先排程下一次，確保即使任務失敗也能繼續
        scheduleNextBackgroundTask()
        task.expirationHandler = { [weak task] in
            task?.setTaskCompleted(success: false)
        }
        do {
            try await checkAndResetIfNeeded()
            task.setTaskCompleted(success: true)
        } catch {
            task.setTaskCompleted(success: false)
        }
    }

    func scheduleNextBackgroundTask() {
        let request = BGAppRefreshTaskRequest(
            identifier: DailyMissionResetService.backgroundTaskIdentifier
        )
        request.earliestBeginDate = nextMidnight()
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            print("🔴 [DailyMissionResetService] Failed to submit background task: \(error)")
        }
    }

    // MARK: - Reset Logic
    func checkAndResetIfNeeded() async throws {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())

        // 只撈需要重置的 mission（predicate 優化，避免全量 fetch）
        let descriptor = FetchDescriptor<DailyMission>(
            predicate: #Predicate { mission in
                if let lastReset = mission.lastResetDate {
                    return lastReset < today
                } else {
                    return true // lastResetDate == nil 視為需要重置
                }
            }
        )
        let missions = try modelContext.fetch(descriptor)
        guard !missions.isEmpty else { return }

        for mission in missions {
            mission.currentValue = 0
            mission.isClaimed = false
            mission.lastResetDate = today
        }
        try modelContext.save()
    }

    // MARK: - Helpers
    private func nextMidnight() -> Date {
        let calendar = Calendar.current
        let tomorrow = calendar.date(byAdding: .day, value: 1, to: Date()) ?? Date()
        return calendar.startOfDay(for: tomorrow)
    }
}
