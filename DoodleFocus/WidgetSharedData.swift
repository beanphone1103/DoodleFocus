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

    public init(moodValue: Int, moodLabel: String, systemImageName: String) {
        self.moodValue = moodValue
        self.moodLabel = moodLabel
        self.systemImageName = systemImageName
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
        pet: WidgetPetSnapshot(moodValue: 80, moodLabel: "開心", systemImageName: "pawprint.fill"),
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
