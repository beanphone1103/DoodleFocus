import Foundation
import SwiftData

@Model
final class DailyMission {
    var id: UUID
    var title: String
    var missionDescription: String
    var iconName: String        // SF Symbol name
    var targetValue: Int        // 達成目標（如：完成 3 個待辦）
    var currentValue: Int       // 目前進度
    var rewardAmount: Int       // 獎勵點數
    var isClaimed: Bool         // 已領取獎勵
    var lastResetDate: Date?    // 上次重置時間（供 DailyMissionResetService 判斷）

    var isCompleted: Bool { currentValue >= targetValue }
    var progress: Double {
        guard targetValue > 0 else { return 0 }
        return min(1.0, Double(currentValue) / Double(targetValue))
    }

    init(
        title: String,
        missionDescription: String = "",
        iconName: String = "star.fill",
        targetValue: Int = 1,
        rewardAmount: Int = 10
    ) {
        self.id = UUID()
        self.title = title
        self.missionDescription = missionDescription
        self.iconName = iconName
        self.targetValue = targetValue
        self.currentValue = 0
        self.rewardAmount = rewardAmount
        self.isClaimed = false
        self.lastResetDate = nil
    }
}
