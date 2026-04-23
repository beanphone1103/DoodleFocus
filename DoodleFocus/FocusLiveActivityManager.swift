import ActivityKit
import Foundation
import os.log

@MainActor
final class FocusLiveActivityManager {

    static let shared = FocusLiveActivityManager()
    private var currentActivity: Activity<FocusActivityAttributes>?
    private var currentIsDistracted: Bool = false
    private static let logger = Logger(subsystem: "name.ben.DoodleFocus", category: "LiveActivity")

    private init() {}

    // MARK: - 開始 Live Activity

    func start(totalTime: TimeInterval, moodValue: Int) {
        if currentActivity != nil { end() }
        currentIsDistracted = false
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
            moodValue: moodValue,
            isDistracted: false
        )
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(totalTime + 60))

        do {
            currentActivity = try Activity.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
        } catch {
            Self.logger.error("Failed to start Live Activity: \(error.localizedDescription, privacy: .public)")
        }
    }

    // MARK: - 更新（計時器 tick）

    func update(timeRemaining: TimeInterval, moodValue: Int) {
        updateState(timeRemaining: timeRemaining, moodValue: moodValue, isDistracted: currentIsDistracted)
    }

    // MARK: - 深度專注：切 App 超過緩衝時間

    func showDistractedWarning(timeRemaining: TimeInterval, moodValue: Int) {
        currentIsDistracted = true
        updateState(timeRemaining: timeRemaining, moodValue: moodValue, isDistracted: true)
    }

    func clearDistracted() {
        currentIsDistracted = false
    }

    // MARK: - 結束

    func end() {
        guard let activity = currentActivity else { return }
        currentActivity = nil
        currentIsDistracted = false
        Task {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    // MARK: - Private

    private func updateState(timeRemaining: TimeInterval, moodValue: Int, isDistracted: Bool) {
        guard let activity = currentActivity else { return }
        let state = FocusActivityAttributes.ContentState(
            timeRemaining: timeRemaining,
            totalTime: activity.content.state.totalTime,
            isRunning: true,
            moodValue: moodValue,
            isDistracted: isDistracted
        )
        Task {
            await activity.update(ActivityContent(state: state, staleDate: nil))
        }
    }
}
