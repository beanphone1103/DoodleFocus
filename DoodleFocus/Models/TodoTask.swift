import Foundation
import SwiftData

@Model
final class TodoTask {
    var id: UUID
    var title: String
    var isCompleted: Bool
    var createdAt: Date
    var dueDate: Date?
    var priority: Int  // 0=低, 1=中, 2=高
    var notes: String?
    /// R2 / schema v1.4：關聯的 TaskTag.id（optional，nil = generic 語意）
    var tagID: String?

    @Relationship(deleteRule: .cascade)
    var subTasks: [SubTask] = []

    // 有子任務時用子任務進度；無子任務時依 isCompleted
    var progress: Double {
        guard !subTasks.isEmpty else { return isCompleted ? 1.0 : 0.0 }
        return Double(subTasks.filter(\.isCompleted).count) / Double(subTasks.count)
    }

    var hasSubTasks: Bool { !subTasks.isEmpty }

    init(
        title: String,
        priority: Int = 1,
        dueDate: Date? = nil,
        notes: String? = nil
    ) {
        self.id = UUID()
        self.title = title
        self.isCompleted = false
        self.createdAt = Date()
        self.priority = priority
        self.dueDate = dueDate
        self.notes = notes
    }
}
