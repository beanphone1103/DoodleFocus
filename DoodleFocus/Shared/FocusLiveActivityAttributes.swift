import ActivityKit
import Foundation

struct FocusActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var timeRemaining: TimeInterval
        var totalTime: TimeInterval
        var isRunning: Bool
        var moodValue: Int      // 0~100，對應寵物心情
        var isDistracted: Bool  // 切換 App 超過緩衝時間

        var progress: Double {
            guard totalTime > 0 else { return 1.0 }
            return 1.0 - (timeRemaining / totalTime)
        }

        var estimatedExpReward: Int {
            let minutes = max(1, Int(totalTime / 60))
            return minutes * 10
        }

        var estimatedCoinsReward: Int {
            let minutes = max(1, Int(totalTime / 60))
            return minutes * 2
        }
    }

    let sessionTitle: String  // 例如「25 分鐘專注」
}
