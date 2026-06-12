import Foundation
import SwiftData

@Model
final class SubTask {
    var id: UUID = UUID()
    var title: String = ""
    var isCompleted: Bool = false
    var createdAt: Date = Date()

    @Relationship(inverse: \TodoTask.subTasks)
    var parentTask: TodoTask?

    init(title: String) {
        self.id = UUID()
        self.title = title
        self.isCompleted = false
        self.createdAt = Date()
    }
}
