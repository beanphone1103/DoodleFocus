import Foundation
import SwiftData
import os.log

// MARK: - Event Types

struct RewardEvent: Equatable {
    let exp: Int
    let coins: Int
}

/// 專注完成時一併攜帶的「附掛任務」資訊，供結算彈窗顯示與勾選。
struct FocusAttachedInfo: Equatable {
    let todoTaskID: UUID?
    let subTaskID: UUID?
    /// 顯示名稱：若有子任務則為子任務名，否則為主任務名
    let displayTitle: String
    /// 結算前該任務/子任務是否已為完成
    let alreadyCompleted: Bool
    /// 是否為子任務
    var isSubTask: Bool { subTaskID != nil }
}

struct FocusSessionResult: Identifiable {
    let id = UUID()
    let durationMinutes: Int
    let expEarned: Int
    let coinsEarned: Int
    let moodBefore: Int
    let moodAfter: Int
    let attached: FocusAttachedInfo?
}

// MARK: - PetService

@MainActor
@Observable
final class PetService {

    private(set) var pet: PetStatus
    private(set) var pendingReward: RewardEvent? = nil
    private(set) var lastSessionResult: FocusSessionResult? = nil

    private let modelContext: ModelContext
    private static let logger = Logger(subsystem: "name.ben.DoodleFocus", category: "PetService")

    init(modelContainer: ModelContainer) {
        self.modelContext = ModelContext(modelContainer)
        let descriptor = FetchDescriptor<PetStatus>()
        if let existing = try? modelContext.fetch(descriptor).first {
            self.pet = existing
        } else {
            let newPet = PetStatus()
            modelContext.insert(newPet)
            try? modelContext.save()
            self.pet = newPet
        }
    }

    // MARK: - 專注生命週期

    /// 專注完成 → 發放專注獎勵，並把附掛任務資訊帶到結算畫面以供使用者勾選完成。
    /// - Parameters:
    ///   - duration: 本次專注秒數
    ///   - attached: 綁定的任務/子任務資訊；若不綁定可為 nil
    func focusCompleted(duration: TimeInterval, attached: FocusAttachedInfo? = nil) {
        let minutes = max(1, Int(duration / 60))
        let moodBefore = pet.mood
        pet.finishWork(durationMinutes: minutes)
        save()
        let expEarned = minutes * 10
        let coinsEarned = minutes * 2
        pendingReward = RewardEvent(exp: expEarned, coins: coinsEarned)
        lastSessionResult = FocusSessionResult(
            durationMinutes: minutes,
            expEarned: expEarned,
            coinsEarned: coinsEarned,
            moodBefore: moodBefore,
            moodAfter: pet.mood,
            attached: attached
        )
    }

    func focusInterrupted() {
        pet.interruptWork()
        save()
    }

    /// 專注中切換 App 超過 10 秒緩衝 → 輕度心情扣點
    func focusDistracted() {
        pet.distractedByApp()
        save()
    }

    // MARK: - 待辦完成（一般路徑）

    func taskCompleted() {
        pet.onTaskCompleted()
        save()
        pendingReward = RewardEvent(exp: 5, coins: 15)
    }

    // MARK: - 專注結算時的「勾選完成」

    /// 使用者在專注結算彈窗中確認完成某個任務/子任務時呼叫。
    /// - 若有子任務：勾選子任務；若該子任務的所有兄弟都已完成，也把主任務標成完成。
    /// - 若僅主任務：直接把主任務標成完成。
    /// - 已完成者：冪等，不會重複發獎。
    /// - Returns: 實際發出的任務完成獎勵（若無則為 nil）
    @discardableResult
    func applyTaskCompletion(taskID: UUID?, subTaskID: UUID?) -> RewardEvent? {
        if let subID = subTaskID {
            var fd = FetchDescriptor<SubTask>(predicate: #Predicate { $0.id == subID })
            fd.fetchLimit = 1
            guard let sub = try? modelContext.fetch(fd).first else { return nil }
            guard !sub.isCompleted else { return nil }
            sub.isCompleted = true
            // 若此子任務的父任務所有子任務都完成了 → 父任務也標成完成
            if let parent = sub.parentTask,
               !parent.isCompleted,
               parent.subTasks.allSatisfy(\.isCompleted) {
                parent.isCompleted = true
            }
            pet.onTaskCompleted()
            save()
            let reward = RewardEvent(exp: 5, coins: 15)
            pendingReward = reward
            return reward
        }

        if let tID = taskID {
            var fd = FetchDescriptor<TodoTask>(predicate: #Predicate { $0.id == tID })
            fd.fetchLimit = 1
            guard let task = try? modelContext.fetch(fd).first else { return nil }
            guard !task.isCompleted else { return nil }
            task.isCompleted = true
            pet.onTaskCompleted()
            save()
            let reward = RewardEvent(exp: 5, coins: 15)
            pendingReward = reward
            return reward
        }
        return nil
    }

    /// 根據 UUID 組合產生 FocusAttachedInfo（含當下顯示標題與完成狀態），供 UI 顯示。
    /// 若查無對應資料則回傳 nil（例如使用者在專注期間刪除了該任務）。
    func resolveAttachedInfo(taskID: UUID?, subTaskID: UUID?) -> FocusAttachedInfo? {
        if let subID = subTaskID {
            var fd = FetchDescriptor<SubTask>(predicate: #Predicate { $0.id == subID })
            fd.fetchLimit = 1
            guard let sub = try? modelContext.fetch(fd).first else { return nil }
            return FocusAttachedInfo(
                todoTaskID: sub.parentTask?.id ?? taskID,
                subTaskID: subID,
                displayTitle: sub.title,
                alreadyCompleted: sub.isCompleted
            )
        }
        if let tID = taskID {
            var fd = FetchDescriptor<TodoTask>(predicate: #Predicate { $0.id == tID })
            fd.fetchLimit = 1
            guard let task = try? modelContext.fetch(fd).first else { return nil }
            return FocusAttachedInfo(
                todoTaskID: tID,
                subTaskID: nil,
                displayTitle: task.title,
                alreadyCompleted: task.isCompleted
            )
        }
        return nil
    }

    // MARK: - App 前景時呼叫

    func checkIdleDecay() {
        pet.applyIdleDecay()
        save()
    }

    // MARK: - 清除事件（View 消費後呼叫）

    func clearPendingReward() {
        pendingReward = nil
    }

    func clearSessionResult() {
        lastSessionResult = nil
    }

    // MARK: - Private

    private func save() {
        do {
            try modelContext.save()
        } catch {
            Self.logger.error("PetService save failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
