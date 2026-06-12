import Foundation
import SwiftData

enum FocusSessionOutcome: String, Codable, CaseIterable {
    case completed
    case abandoned
    case distracted
    case recovered
}

@Model
final class FocusSessionLog {
    var id: UUID
    var startedAt: Date
    var endedAt: Date
    var durationSeconds: TimeInterval
    var plannedSeconds: TimeInterval
    var outcomeRawValue: String
    var taskIDString: String?
    var subTaskIDString: String?
    var activityRawValue: String

    var outcome: FocusSessionOutcome {
        get { FocusSessionOutcome(rawValue: outcomeRawValue) ?? .completed }
        set { outcomeRawValue = newValue.rawValue }
    }

    var activity: PetActivity {
        get { PetActivity(rawValue: activityRawValue) ?? .generic }
        set { activityRawValue = newValue.rawValue }
    }

    var taskID: UUID? { taskIDString.flatMap(UUID.init(uuidString:)) }
    var subTaskID: UUID? { subTaskIDString.flatMap(UUID.init(uuidString:)) }

    init(
        startedAt: Date,
        endedAt: Date = Date(),
        durationSeconds: TimeInterval,
        plannedSeconds: TimeInterval,
        outcome: FocusSessionOutcome,
        taskID: UUID? = nil,
        subTaskID: UUID? = nil,
        activity: PetActivity = .generic
    ) {
        self.id = UUID()
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.durationSeconds = max(0, durationSeconds)
        self.plannedSeconds = max(0, plannedSeconds)
        self.outcomeRawValue = outcome.rawValue
        self.taskIDString = taskID?.uuidString
        self.subTaskIDString = subTaskID?.uuidString
        self.activityRawValue = activity.rawValue
    }
}
