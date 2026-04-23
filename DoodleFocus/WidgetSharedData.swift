import Foundation

// ⚠️ 此檔案需同時屬於「DoodleFocus」與「FocusLiveActivityExtension」兩個 target：
// 在 Xcode 點選本檔 → 右側 File Inspector → Target Membership 兩個都勾選。

// MARK: - App Group 常數

public enum WidgetAppGroup {
    /// 需在兩個 target 的 Signing & Capabilities → App Groups 開啟此 ID。
    public static let identifier = "group.name.ben.DoodleFocus"
    public static let snapshotKey = "widget.snapshot.v1"
}

// MARK: - Snapshot Models（Codable，供 JSON 序列化）

public struct WidgetTodoItem: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public let title: String
    public let dueDate: Date?
    public let priority: Int  // 0 低 / 1 中 / 2 高
    public let isCompleted: Bool

    public init(id: UUID, title: String, dueDate: Date?, priority: Int, isCompleted: Bool) {
        self.id = id
        self.title = title
        self.dueDate = dueDate
        self.priority = priority
        self.isCompleted = isCompleted
    }
}

public struct WidgetPetSnapshot: Codable, Hashable, Sendable {
    public let moodValue: Int           // 0..100
    public let moodLabel: String        // 「開心」「普通」「低落」「失望」
    public let systemImageName: String  // SF Symbol

    // === 以下為 v2 新增欄位，全部給預設值以保持舊 snapshot 相容 ===

    /// 連續專注天數
    public let streakDays: Int
    /// 連續多少天沒有專注（0 表示今天或昨天以內有）
    public let daysSinceLastFocus: Int
    /// 今天是否已經完成一次專注
    public let hasFocusedToday: Bool
    /// 時段代碼（earlyMorning / day / evening / lateNight）
    public let timeContext: String
    /// Widget 顯示用撒嬌文案（標題 + 內文）
    public let petLineTitle: String
    public let petLineBody: String

    public init(
        moodValue: Int,
        moodLabel: String,
        systemImageName: String,
        streakDays: Int = 0,
        daysSinceLastFocus: Int = 0,
        hasFocusedToday: Bool = false,
        timeContext: String = "day",
        petLineTitle: String = "",
        petLineBody: String = ""
    ) {
        self.moodValue = moodValue
        self.moodLabel = moodLabel
        self.systemImageName = systemImageName
        self.streakDays = streakDays
        self.daysSinceLastFocus = daysSinceLastFocus
        self.hasFocusedToday = hasFocusedToday
        self.timeContext = timeContext
        self.petLineTitle = petLineTitle
        self.petLineBody = petLineBody
    }

    // 手寫 Codable：為舊資料提供 default 以避免 decode 失敗
    enum CodingKeys: String, CodingKey {
        case moodValue, moodLabel, systemImageName
        case streakDays, daysSinceLastFocus, hasFocusedToday
        case timeContext, petLineTitle, petLineBody
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.moodValue = try c.decode(Int.self, forKey: .moodValue)
        self.moodLabel = try c.decode(String.self, forKey: .moodLabel)
        self.systemImageName = try c.decode(String.self, forKey: .systemImageName)
        self.streakDays = try c.decodeIfPresent(Int.self, forKey: .streakDays) ?? 0
        self.daysSinceLastFocus = try c.decodeIfPresent(Int.self, forKey: .daysSinceLastFocus) ?? 0
        self.hasFocusedToday = try c.decodeIfPresent(Bool.self, forKey: .hasFocusedToday) ?? false
        self.timeContext = try c.decodeIfPresent(String.self, forKey: .timeContext) ?? "day"
        self.petLineTitle = try c.decodeIfPresent(String.self, forKey: .petLineTitle) ?? ""
        self.petLineBody = try c.decodeIfPresent(String.self, forKey: .petLineBody) ?? ""
    }
}

public struct WidgetSnapshot: Codable, Hashable, Sendable {
    public let pet: WidgetPetSnapshot
    public let todos: [WidgetTodoItem]
    public let updatedAt: Date

    public init(pet: WidgetPetSnapshot, todos: [WidgetTodoItem], updatedAt: Date = Date()) {
        self.pet = pet
        self.todos = todos
        self.updatedAt = updatedAt
    }

    /// Widget Preview / 首次啟動尚無資料時使用
    public static let placeholder = WidgetSnapshot(
        pet: WidgetPetSnapshot(
            moodValue: 80,
            moodLabel: "開心",
            systemImageName: "pawprint.fill",
            streakDays: 3,
            daysSinceLastFocus: 0,
            hasFocusedToday: false,
            timeContext: "day",
            petLineTitle: "想你了",
            petLineBody: "陪我一下下嘛～ 🥰"
        ),
        todos: [
            WidgetTodoItem(id: UUID(), title: "完成一次 25 分鐘專注", dueDate: nil, priority: 2, isCompleted: false),
            WidgetTodoItem(id: UUID(), title: "照顧夥伴", dueDate: nil, priority: 1, isCompleted: false),
            WidgetTodoItem(id: UUID(), title: "整理筆記", dueDate: nil, priority: 0, isCompleted: false)
        ]
    )
}

// MARK: - 讀寫介面

public enum WidgetDataStore {

    private static var sharedDefaults: UserDefaults? {
        UserDefaults(suiteName: WidgetAppGroup.identifier)
    }

    public static func save(_ snapshot: WidgetSnapshot) {
        guard let defaults = sharedDefaults else { return }
        guard let data = try? JSONEncoder().encode(snapshot) else { return }
        defaults.set(data, forKey: WidgetAppGroup.snapshotKey)
    }

    public static func load() -> WidgetSnapshot? {
        guard let defaults = sharedDefaults,
              let data = defaults.data(forKey: WidgetAppGroup.snapshotKey),
              let snapshot = try? JSONDecoder().decode(WidgetSnapshot.self, from: data) else {
            return nil
        }
        return snapshot
    }
}
