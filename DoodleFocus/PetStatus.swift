import Foundation
import SwiftData

@Model
final class PetStatus {

    var mood: Int = 80              // 0~100，預設 80
    var exp: Int = 0                // 經驗值：專注每分鐘 +10，任務完成 +5
    var coins: Int = 0              // 金幣：專注每分鐘 +2，任務完成 +15
    var lastFocusDate: Date = Date()
    var ownedItemIDs: [String] = [] // 已購道具 ID 清單（商店系統預留）

    init() {}

    // MARK: - Mood State

    enum MoodState {
        case happy, normal, sad, disappointed

        var description: String {
            switch self {
            case .happy:        "開心"
            case .normal:       "普通"
            case .sad:          "低落"
            case .disappointed: "失望"
            }
        }

        var workingAnimationName: String {
            switch self {
            case .happy:        "working_happy"
            case .normal:       "working_normal"
            case .sad:          "working_tired"
            case .disappointed: "working_tired"
            }
        }

        var systemImage: String {
            switch self {
            case .happy:        "face.smiling"
            case .normal:       "face.smiling.inverse"
            case .sad:          "cloud.drizzle"
            case .disappointed: "cloud.heavyrain"
            }
        }

        var workingLabel: String {
            switch self {
            case .happy:        "正在努力挖礦 ⛏️"
            case .normal:       "正在認真閱讀 📖"
            case .sad:          "拖著腳步工作... 😔"
            case .disappointed: "有點提不起勁... 💤"
            }
        }
    }

    var moodState: MoodState {
        switch mood {
        case 80...100: .happy
        case 50..<80:  .normal
        case 20..<50:  .sad
        default:       .disappointed
        }
    }

    // MARK: - 觸發事件

    func finishWork(durationMinutes: Int) {
        exp += durationMinutes * 10
        coins += durationMinutes * 2
        addMood(+10)
        lastFocusDate = Date()
    }

    func interruptWork() {
        addMood(-15)
    }

    func onTaskCompleted() {
        exp += 5
        coins += 15
        addMood(+10)
    }

    // MARK: - App 前景衰減

    func applyIdleDecay() {
        let hoursSinceLastFocus = Date().timeIntervalSince(lastFocusDate) / 3600
        guard hoursSinceLastFocus > 8 else { return }
        let decayHours = Int(hoursSinceLastFocus - 8)
        let newMood = max(20, mood - 5 * decayHours) // 下限 20，避免過度懲罰
        mood = newMood
    }

    // MARK: - Private

    private func addMood(_ delta: Int) {
        mood = min(100, max(0, mood + delta))
    }
}
