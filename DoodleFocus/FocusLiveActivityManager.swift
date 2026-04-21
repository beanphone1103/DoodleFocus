import ActivityKit
import Foundation
import os.log

@MainActor
final class FocusLiveActivityManager {

    static let shared = FocusLiveActivityManager()
    private var currentActivity: Activity<FocusActivityAttributes>?
    private static let logger = Logger(subsystem: "name.ben.DoodleFocus", category: "LiveActivity")

    private init() {}

    // MARK: - 開始 Live Activity

    func start(totalTime: TimeInterval, moodValue: Int) {
        // 若已有活躍的 Activity，先結束它以避免重疊
        if currentActivity != nil {
            end()
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            Self.logger.info("Live Activities are not enabled; skip start.")
            return
        }

        let attributes = FocusActivityAttributes(
            sessionTitle: "\(Int(totalTime / 60)) 分鐘專注"
        )
        let state = FocusActivityAttributes.ContentState(
            timeRemaining: totalTime,
            totalTime: totalTime,
            isRunning: true,
            moodValue: moodValue
        )
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(totalTime + 60))

        do {
            currentActivity = try Activity.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
        } catch {
            // 裝置不支援、未授權或超過系統活動上限 → 記錄錯誤便於除錯
            Self.logger.error("Failed to start Live Activity: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - 更新（計時器 tick）

    func update(timeRemaining: TimeInterval, moodValue: Int) {
        guard let activity = currentActivity else { return }
        let state = FocusActivityAttributes.ContentState(
            timeRemaining: timeRemaining,
            totalTime: activity.content.state.totalTime,
            isRunning: true,
            moodValue: moodValue
        )
        Task {
            await activity.update(ActivityContent(state: state, staleDate: nil))
        }
    }

    // MARK: - 結束

    func end() {
        guard let activity = currentActivity else { return }
        // 同步清空參考，避免在 await 期間 update()/start() 誤用已結束的 Activity
        currentActivity = nil
        Task {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }
}
