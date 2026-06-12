//
//  TaskTag.swift
//  DoodleFocus
//
//  R2 — TaskTag SwiftData model（schema v1.4）
//
//  設計決策（Q6 — 已拍板）：
//  - `isBuiltIn = true` 的四個預設 tag 不可刪除
//  - custom tag 建立時由系統隨機指派一個 PetActivity（不含 .generic），寫入後穩定不變
//  - PetActivity enum 供 Live Activity / 寵物動畫情境切換使用
//

import Foundation
import SwiftData

// MARK: - PetActivity

/// 任務標籤的五種寵物活動語意。
/// 供 Live Activity ContentState 攜帶 + 寵物動畫情境切換。
enum PetActivity: String, Codable, CaseIterable {
    case study    // 學習
    case work     // 工作
    case exercise // 運動
    case life     // 生活
    case generic  // 通用（custom tag 溢出 / 未指定時的安全預設）

    var accessibilityName: String {
        switch self {
        case .study: "學習"
        case .work: "工作"
        case .exercise: "運動"
        case .life: "生活"
        case .generic: "一般"
        }
    }
}

// MARK: - TaskTag

/// 任務標籤 — schema v1.4
///
/// Lightweight migration 路徑：
///   v1.3 → v1.4 純增表（`TaskTag` 為新 @Model），`TodoTask.tagID` 為 optional，
///   既有任務 tagID = nil（對應 .generic 語意），不需 migration script。
@Model final class TaskTag {

    @Attribute(.unique) var id: String
    var name: String
    /// 十六進位色碼，例如 `"#99BDE0"`
    var colorHex: String
    /// SF Symbol 名稱
    var iconSystemName: String
    /// 寵物活動語意（決定動畫情境）
    var petActivityHint: PetActivity
    /// true = 系統預設，不可刪除
    var isBuiltIn: Bool
    var sortOrder: Int

    init(
        id: String = UUID().uuidString,
        name: String,
        colorHex: String,
        iconSystemName: String,
        petActivityHint: PetActivity,
        isBuiltIn: Bool = false,
        sortOrder: Int = 0
    ) {
        self.id = id
        self.name = name
        self.colorHex = colorHex
        self.iconSystemName = iconSystemName
        self.petActivityHint = petActivityHint
        self.isBuiltIn = isBuiltIn
        self.sortOrder = sortOrder
    }
}

// MARK: - Built-in Seed Data

extension TaskTag {
    /// 四個預設 seed tag。
    /// 色碼對應 DSColor.ribbonBlue / ribbonMint / ribbonPink / ribbonCream。
    static var builtInSeeds: [TaskTag] {
        [
            TaskTag(
                id: "builtin.study",
                name: "學習",
                colorHex: "#99BDE0",
                iconSystemName: "book.fill",
                petActivityHint: .study,
                isBuiltIn: true,
                sortOrder: 0
            ),
            TaskTag(
                id: "builtin.work",
                name: "工作",
                colorHex: "#9ED6C7",
                iconSystemName: "briefcase.fill",
                petActivityHint: .work,
                isBuiltIn: true,
                sortOrder: 1
            ),
            TaskTag(
                id: "builtin.exercise",
                name: "運動",
                colorHex: "#E89E9E",
                iconSystemName: "figure.run",
                petActivityHint: .exercise,
                isBuiltIn: true,
                sortOrder: 2
            ),
            TaskTag(
                id: "builtin.life",
                name: "生活",
                colorHex: "#F0DC99",
                iconSystemName: "house.fill",
                petActivityHint: .life,
                isBuiltIn: true,
                sortOrder: 3
            ),
        ]
    }
}

// MARK: - Custom Tag Helper

extension TaskTag {
    /// 建立 custom tag 時隨機指派 PetActivity（不含 .generic）。
    /// 指派後寫入 SwiftData 即穩定，不會再變動。
    static func randomActivityForCustomTag() -> PetActivity {
        let pool: [PetActivity] = [.study, .work, .exercise, .life]
        return pool.randomElement() ?? .generic
    }
}
