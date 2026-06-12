import Foundation
import SwiftData
import StoreKit
import os.log

// MARK: - Event Types

struct RewardEvent: Equatable {
    let coins: Int
}

/// 待辦完成的結果語意。讓 UI 能區分「成功」「已完成/無動作」「存檔失敗已還原」。
enum TaskCompletionOutcome: Equatable {
    /// 成功完成；coins 為實際發出的金幣（0 = 已達當日上限）。
    case completed(coins: Int)
    /// 已完成或查無資料 → 無動作（不發獎、不彈便利貼）。
    case alreadyCompleted
    /// 存檔失敗，已 rollback，任務維持未完成（UI 不可顯示成功）。
    case saveFailed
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
    let coinsEarned: Int
    let moodBefore: Int
    let moodAfter: Int
    let attached: FocusAttachedInfo?
}

// MARK: - Purchase Result

enum PurchaseResult: Equatable {
    case success(remainingCoins: Int)
    case insufficientCoins(need: Int, have: Int)
    case alreadyOwned
    case itemNotFound
    /// 里程碑尚未達成，無法用 coins 購買（顯示解鎖條件即可）
    case lockedByMilestone(requirement: MilestoneRequirement)
    /// 需要 IAP 購買；Stage 7 才接 StoreKit
    case requiresIAP(productID: String)
}

// MARK: - Equip Result

enum EquipResult: Equatable {
    case success(petID: String)
    case notOwned
    case notAPet            // itemID 對應的是裝飾品不是寵物
    case itemNotFound
}

// MARK: - PetService

@MainActor
@Observable
final class PetService {

    private(set) var pet: PetStatus
    private(set) var pendingReward: RewardEvent? = nil
    private(set) var lastSessionResult: FocusSessionResult? = nil
    /// 最近一次里程碑解鎖新授予的寵物 ID 列表；UI 可觀察此屬性觸發慶祝動畫。
    /// 使用者看過後應呼叫 `acknowledgeGrantedPets(_:)` 清除。
    private(set) var recentlyGrantedPetIDs: [String] = []

    private let modelContext: ModelContext
    /// Stage 7：可挽救事件的分派器。為 nil 時所有 recovery 路徑直接走預設懲罰邏輯。
    /// 設計為 optional 以降低呼叫方遷移成本；新寫的 call site 應注入 non-nil coordinator。
    @ObservationIgnored
    private let recoveryCoordinator: RecoveryCoordinator?
    private static let logger = Logger(subsystem: "name.ben.DoodleFocus", category: "PetService")

    /// StreakGuard 警戒時點起始小時（含）。到達此時點之後、若當日仍未 focus 才觸發挽救彈窗。
    private static let streakGuardStartHour: Int = 20
    /// StreakGuard UserDefaults dedup key：記錄「本日是否已彈過挽救彈窗」。
    private static let streakGuardLastPromptDayKey = "StreakGuard.lastPromptDay"

    init(modelContainer: ModelContainer, recoveryCoordinator: RecoveryCoordinator? = nil) {
        self.modelContext = ModelContext(modelContainer)
        self.recoveryCoordinator = recoveryCoordinator
        let descriptor = FetchDescriptor<PetStatus>()
        if let existing = try? modelContext.fetch(descriptor).first {
            self.pet = existing
        } else {
            let newPet = PetStatus()
            modelContext.insert(newPet)
            try? modelContext.save()
            self.pet = newPet
        }
        // Stage 6-Pre：確保使用者有初始夥伴（新裝 & 升級雙覆蓋）
        ensureStarterPet()
        // 若既存使用者 streak 已達標，升級後立刻授予里程碑寵物
        _ = grantMilestonePetsIfEligible()
        // R2：首次啟動補種四個預設 TaskTag（schema v1.4）
        seedBuiltInTagsIfNeeded()
    }

    // MARK: - 專注生命週期

    /// 專注完成 → 發放專注獎勵，並把附掛任務資訊帶到結算畫面以供使用者勾選完成。
    /// - Parameters:
    ///   - duration: 本次專注秒數
    ///   - attached: 綁定的任務/子任務資訊；若不綁定可為 nil
    ///
    /// 閃退保護：save() 成功後會自動清除 FocusTimerService 的 pendingReward 標記。
    /// 若 save 失敗，pendingReward 會保留，下次啟動再由 App init 重試發放。
    func focusCompleted(
        duration: TimeInterval,
        plannedDuration: TimeInterval? = nil,
        startedAt: Date? = nil,
        activity: PetActivity = .generic,
        attached: FocusAttachedInfo? = nil
    ) {
        let minutes = max(1, Int(duration / 60))
        let moodBefore = pet.mood
        pet.finishWork(durationMinutes: minutes)
        recordFocusSession(
            duration: duration,
            plannedDuration: plannedDuration ?? duration,
            startedAt: startedAt ?? Date().addingTimeInterval(-duration),
            outcome: .completed,
            taskID: attached?.todoTaskID,
            subTaskID: attached?.subTaskID,
            activity: activity
        )
        // 與發獎同一次 save 記下本次補發 token，達成 exactly-once：
        // 即便 save 成功後、clearPendingReward() 前閃退，下次啟動的補發會發現
        // lastRedeemedRewardID 已等於此 token 而略過，不重複發放。
        if let pendingID = FocusTimerService.loadPendingReward()?.id {
            pet.lastRedeemedRewardID = pendingID
        }
        let saved = trySave()
        let coinsEarned = minutes * 2
        pendingReward = RewardEvent(coins: coinsEarned)
        lastSessionResult = FocusSessionResult(
            durationMinutes: minutes,
            coinsEarned: coinsEarned,
            moodBefore: moodBefore,
            moodAfter: pet.mood,
            attached: attached
        )
        // save 成功才清補發標記；失敗則保留，下次啟動補發
        if saved {
            FocusTimerService.clearPendingReward()
        }
        // streak 可能剛更新 → 檢查是否解鎖里程碑寵物
        _ = grantMilestonePetsIfEligible()
    }

    func focusInterrupted(
        elapsed: TimeInterval = 0,
        plannedDuration: TimeInterval = 0,
        startedAt: Date = Date(),
        taskID: UUID? = nil,
        subTaskID: UUID? = nil,
        activity: PetActivity = .generic
    ) {
        pet.interruptWork()
        recordFocusSession(
            duration: elapsed,
            plannedDuration: plannedDuration,
            startedAt: startedAt,
            outcome: .abandoned,
            taskID: taskID,
            subTaskID: subTaskID,
            activity: activity
        )
        save()
    }

    /// 專注中切換 App 超過 10 秒緩衝 → 輕度心情扣點
    ///
    /// **純機械懲罰路徑**：本方法不問 `recoveryCoordinator`，是否要挽救請走 `handleFocusDistracted(sessionElapsed:)`。
    /// 保留此方法的理由：
    /// 1. 給 `handleFocusDistracted` 在挽救 `.declined` 分支使用
    /// 2. 給 unit test / debug 直接觸發懲罰邏輯用
    func focusDistracted(sessionElapsed: TimeInterval = 0, activity: PetActivity = .generic) {
        pet.distractedByApp()
        recordFocusSession(
            duration: sessionElapsed,
            plannedDuration: sessionElapsed,
            startedAt: Date().addingTimeInterval(-sessionElapsed),
            outcome: .distracted,
            activity: activity
        )
        save()
    }

    /// Stage 7：有挽救機會的中斷處理入口。由 `FocusTimerService.onDistracted` 轉接過來。
    ///
    /// 流程：
    /// 1. 組 `RecoveryContext`（攜帶 coins / exp / mood 供 delegate 決策）
    /// 2. 若有 `recoveryCoordinator` → 送出 `.focusInterrupted` event
    ///    - `.recovered`：略過扣分（log 供 analytics）
    ///    - `.declined`：走預設 `focusDistracted()`
    /// 3. 若無 coordinator（未注入）→ 直接走預設 `focusDistracted()`（向下相容）
    ///
    /// - Parameter sessionElapsed: 本次專注已累積秒數（= totalTime - timeRemaining）
    /// - Returns: true 代表已被挽救（未扣分）；false 代表照常懲罰
    @discardableResult
    func handleFocusDistracted(sessionElapsed: TimeInterval) async -> Bool {
        guard let coordinator = recoveryCoordinator else {
            focusDistracted(sessionElapsed: sessionElapsed)
            return false
        }

        let context = RecoveryContext([
            .currentCoins: String(pet.coins),
            .petMood: String(pet.mood)
        ])
        let outcome = await coordinator.dispatch(
            .focusInterrupted(sessionElapsed: sessionElapsed, context: context)
        )
        switch outcome {
        case .recovered(let method):
            recordFocusSession(
                duration: sessionElapsed,
                plannedDuration: sessionElapsed,
                startedAt: Date().addingTimeInterval(-sessionElapsed),
                outcome: .recovered
            )
            save()
            Self.logger.info("Focus interrupt recovered via \(String(describing: method), privacy: .public)")
            return true
        case .declined:
            focusDistracted(sessionElapsed: sessionElapsed)
            return false
        }
    }

    // MARK: - Streak 守護（Stage 7）

    /// 由 App 進入前景時呼叫（建議 scenePhase .active）。
    ///
    /// 觸發條件（AND）：
    /// - `pet.streakDays > 0`（沒連續天數就沒東西可保護）
    /// - 今日尚未 focus（`hasFocusedToday(now:) == false`）
    /// - 現在小時 >= `streakGuardStartHour`（20:00）
    /// - 今日尚未提示過（UserDefaults dedup）
    ///
    /// 達成後發送 `.streakAtRisk` event：
    /// - `.recovered`：自動替使用者登記一次 focus day（視同「streak freeze」），不斷連續
    /// - `.declined`：不做事（保留原 streak 到期自然掉的機制）
    ///
    /// - Returns: true 代表彈窗已觸發（無論是否挽救）；false 代表條件未滿足
    @discardableResult
    func checkStreakAtRisk(now: Date = Date()) async -> Bool {
        guard let coordinator = recoveryCoordinator else { return false }
        guard pet.streakDays > 0 else { return false }
        guard !pet.hasFocusedToday(now: now) else { return false }

        let hour = Calendar.current.component(.hour, from: now)
        guard hour >= Self.streakGuardStartHour else { return false }

        // 一日一次 dedup
        let todayEpoch = Calendar.current.startOfDay(for: now).timeIntervalSince1970
        let defaults = UserDefaults.standard
        let lastPromptDay = defaults.double(forKey: Self.streakGuardLastPromptDayKey)
        if lastPromptDay == todayEpoch {
            return false
        }
        defaults.set(todayEpoch, forKey: Self.streakGuardLastPromptDayKey)

        let context = RecoveryContext([
            .currentCoins: String(pet.coins),
            .petMood: String(pet.mood)
        ])
        let outcome = await coordinator.dispatch(
            .streakAtRisk(currentStreak: pet.streakDays, context: context)
        )

        switch outcome {
        case .recovered(let method):
            // Streak freeze：替使用者登記一次 focus day，不斷連續
            pet.registerFocusDay(now: now)
            save()
            Self.logger.info("Streak saved via \(String(describing: method), privacy: .public) (streak=\(self.pet.streakDays))")
        case .declined:
            Self.logger.debug("Streak at risk: user declined save (streak=\(self.pet.streakDays))")
        }
        return true
    }

    // MARK: - 待辦完成獎勵（每日上限，原子帳本）

    /// 每日「待辦完成金幣」上限（= 5 件 × 15）。專注計時金幣不受此限。
    /// 防止「新增任務 → 勾完成 → 再新增」無限刷金幣與心情。
    static let dailyTaskRewardCap = 75
    private static let taskRewardCoinsPerTask = 15

    /// 今日尚可發放的待辦金幣額度（唯讀，不改狀態；供結算 sheet 預覽用）。跨日視為已歸零。
    func remainingTaskRewardBudget(now: Date = Date()) -> Int {
        let used = (pet.taskRewardDayKey == PetStatus.dayKey(now)) ? pet.taskRewardCoinsToday : 0
        return max(0, Self.dailyTaskRewardCap - used)
    }

    /// 在進行「isCompleted + 發獎」這組原子操作前，先把 context 內可能殘留的其他未存變更落盤，
    /// 使後續 save 失敗時的 `rollback()` 只會還原本次操作，不依賴「呼叫前 context 必然乾淨」的隱性前置條件。
    /// 必須在呼叫端設定 isCompleted **之前**呼叫。
    private func flushPendingChangesBeforeAtomicGrant() {
        if modelContext.hasChanges { _ = trySave() }
    }

    /// 在每日上限內原子地發放待辦完成獎勵。
    /// - 呼叫前：呼叫端已先 `flushPendingChangesBeforeAtomicGrant()` 並套用 isCompleted 變更。
    /// - 金幣、心情、當日帳本都在 PetStatus 上，與 isCompleted 同一次 `trySave()` 原子提交。
    /// - save 失敗：`rollback()` 還原本次未存變更（已 flush 先前變更，故範圍即本次操作），回傳 `.saveFailed`。
    /// - 超過上限：仍標記完成並 save，但金幣 0、不加心情、不觸發浮動動畫，回傳 `.completed(coins: 0)`。
    private func grantTaskCompletionReward() -> TaskCompletionOutcome {
        let grant = pet.grantTaskRewardWithinDailyCap(
            cap: Self.dailyTaskRewardCap,
            perTask: Self.taskRewardCoinsPerTask
        )
        guard trySave() else {
            modelContext.rollback()
            return .saveFailed
        }
        if grant > 0 { pendingReward = RewardEvent(coins: grant) }
        return .completed(coins: grant)
    }

    // MARK: - 待辦完成（一般路徑）

    @discardableResult
    func taskCompleted() -> TaskCompletionOutcome {
        flushPendingChangesBeforeAtomicGrant()
        return grantTaskCompletionReward()
    }

    // MARK: - 專注結算時的「勾選完成」

    /// 使用者在專注結算彈窗中確認完成某個任務/子任務時呼叫。
    /// - 若有子任務：勾選子任務；若該子任務的所有兄弟都已完成，也把主任務標成完成。
    /// - 若僅主任務：直接把主任務標成完成。
    /// - 已完成者：冪等，不會重複發獎（回傳 `.alreadyCompleted`）。
    /// - Returns: `TaskCompletionOutcome`（成功/已完成/存檔失敗）。
    @discardableResult
    func applyTaskCompletion(taskID: UUID?, subTaskID: UUID?) -> TaskCompletionOutcome {
        // 先落盤殘留變更，確保下方 isCompleted + 發獎是本 context 唯一的未存變更（rollback 範圍隔離）。
        flushPendingChangesBeforeAtomicGrant()
        if let subID = subTaskID {
            var fd = FetchDescriptor<SubTask>(predicate: #Predicate { $0.id == subID })
            fd.fetchLimit = 1
            guard let sub = try? modelContext.fetch(fd).first else { return .alreadyCompleted }
            guard !sub.isCompleted else { return .alreadyCompleted }
            sub.isCompleted = true
            // 若此子任務的父任務所有子任務都完成了 → 父任務也標成完成
            if let parent = sub.parentTask,
               !parent.isCompleted,
               parent.subTasks.allSatisfy(\.isCompleted) {
                parent.isCompleted = true
            }
            return grantTaskCompletionReward()
        }

        if let tID = taskID {
            var fd = FetchDescriptor<TodoTask>(predicate: #Predicate { $0.id == tID })
            fd.fetchLimit = 1
            guard let task = try? modelContext.fetch(fd).first else { return .alreadyCompleted }
            guard !task.isCompleted else { return .alreadyCompleted }
            task.isCompleted = true
            return grantTaskCompletionReward()
        }
        return .alreadyCompleted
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

    // MARK: - 啟動時補發（閃退保護）

    /// App init 階段呼叫。若有尚未發放的 pendingReward，則補發一次並清除標記。
    /// 注意：此為同步方法，不會觸發 result sheet（只補 exp/coins 與寵物狀態，避免啟動時突然彈窗打擾使用者）。
    @discardableResult
    func redeemPendingRewardIfAny() -> Bool {
        guard let pending = FocusTimerService.loadPendingReward() else { return false }
        // exactly-once：若此 token 已兌換（focusCompleted 或前次補發已記，但崩在 clear 之前），
        // 只清標記、不重複發放。舊版無 id 的記錄（id == nil）退回原本「發一次」行為。
        if let pendingID = pending.id, pet.lastRedeemedRewardID == pendingID {
            FocusTimerService.clearPendingReward()
            Self.logger.info("Pending reward already redeemed (token match), skip re-grant")
            return false
        }
        let minutes = max(1, Int(pending.seconds / 60))
        pet.finishWork(durationMinutes: minutes)
        if let pendingID = pending.id { pet.lastRedeemedRewardID = pendingID }
        // 補發獎勵（coins/mood/token）與 session log 放進同一次 save，
        // 避免「發獎成功但統計遺失」或 token 與發獎不同步。
        recordFocusSession(
            duration: pending.seconds,
            plannedDuration: pending.seconds,
            startedAt: pending.writtenAt.addingTimeInterval(-pending.seconds),
            outcome: .completed,
            taskID: pending.taskID,
            subTaskID: pending.subID
        )
        guard trySave() else {
            // save 失敗：rollback 未存的 coins/mood/token/session log，避免畫面短暫呈現未持久化狀態；
            // 未清 key，下次啟動會重試（exactly-once 不受影響）。
            modelContext.rollback()
            Self.logger.error("Redeem pending reward: save failed, will retry next launch")
            return false
        }
        FocusTimerService.clearPendingReward()
        Self.logger.info("Redeemed pending reward: \(minutes) min (from \(pending.writtenAt, privacy: .public))")
        // 冷啟動補發也可能推升 streak，檢查里程碑
        _ = grantMilestonePetsIfEligible()
        return true
    }

    // MARK: - 商店（P2-2 / Stage 6-Pre）

    /// 購買道具。行為依 `ShopItem.unlock` 分發：
    /// - `.coins`：扣 coins + 加入 ownership（寵物 or 裝飾）+ save
    /// - `.milestone`：若條件已達成則免費授予；否則回傳 `.lockedByMilestone`
    /// - `.iap`：目前 Stage 6 尚未接 StoreKit，回傳 `.requiresIAP`
    @discardableResult
    func purchase(itemID: String, effectiveCoinPrice: Int? = nil) -> PurchaseResult {
        guard let item = ShopCatalog.item(for: itemID) else {
            return .itemNotFound
        }
        if isOwned(item) {
            return .alreadyOwned
        }

        switch item.unlock {
        case .coins(let price):
            let checkoutPrice = max(0, effectiveCoinPrice ?? price)
            guard pet.coins >= checkoutPrice else {
                return .insufficientCoins(need: checkoutPrice, have: pet.coins)
            }
            pet.coins -= checkoutPrice
            addOwnership(of: item)
            save()
            Self.logger.info("Purchased \(itemID, privacy: .public) for \(checkoutPrice) coins")
            return .success(remainingCoins: pet.coins)

        case .milestone(let req):
            // 里程碑不透過購買；此處只是為了讓 UI 提示有統一出口。
            // 真正的授予走 grantMilestonePetsIfEligible()（在 focusCompleted / redeemPendingRewardIfAny 之後）
            if meetsMilestone(req) {
                addOwnership(of: item)
                save()
                Self.logger.info("Granted milestone item \(itemID, privacy: .public) on explicit request")
                return .success(remainingCoins: pet.coins)
            }
            return .lockedByMilestone(requirement: req)

        case .iap(let productID):
            return .requiresIAP(productID: productID)
        }
    }

    /// Stage 7：授予 IAP 解鎖的商品（對應 `UnlockType.iap` 分支）。
    ///
    /// **雙重驗證原則**（設計文件 §2.4 / QA 建議採納）：
    /// 本方法不信任 caller「已購買成功」的宣稱，自行掃 `Transaction.all` 二次驗證。
    /// 成功條件：找到一筆 `.verified` 且 `revocationDate == nil` 且 productID 相符的交易。
    /// 失敗時拒絕授權並 log error，UI 不會看到「已解鎖」但後端實際未生效的破窗情境。
    ///
    /// 冪等性：若 item 已擁有，不重複 addOwnership，直接回 true。
    ///
    /// - Parameter itemID: catalog 中的 ShopItem ID
    /// - Returns: true 代表授權成功（或早已擁有）；false 代表驗證失敗或商品不存在
    @discardableResult
    func grantIAPItem(itemID: String) async -> Bool {
        guard let item = ShopCatalog.item(for: itemID) else {
            Self.logger.error("grantIAPItem: item not found: \(itemID, privacy: .public)")
            return false
        }
        guard case .iap(let productID) = item.unlock else {
            Self.logger.error("grantIAPItem: \(itemID, privacy: .public) is not an IAP item")
            return false
        }
        guard !productID.isEmpty else {
            Self.logger.error("grantIAPItem: \(itemID, privacy: .public) has empty productID")
            return false
        }

        // 冪等：已擁有直接回 true，不用再打 StoreKit
        if isOwned(item) {
            return true
        }

        // 雙重驗證：掃 Transaction.all 找對應 productID 且 verified 的交易
        var hasVerifiedPurchase = false
        for await result in Transaction.all {
            guard case .verified(let transaction) = result else { continue }
            guard transaction.productID == productID else { continue }
            guard transaction.revocationDate == nil else { continue }
            hasVerifiedPurchase = true
            break
        }
        guard hasVerifiedPurchase else {
            Self.logger.error("grantIAPItem 拒絕授予 \(itemID, privacy: .public)：找不到 verified transaction for \(productID, privacy: .public)")
            return false
        }

        addOwnership(of: item)
        save()
        Self.logger.info("IAP granted: \(itemID, privacy: .public) (product: \(productID, privacy: .public))")
        return true
    }

    /// 查詢是否已擁有某商品（自動依商品類別判斷要查 ownedPetIDs 還是 ownedItemIDs）。
    /// 若商品不在 catalog 中，退回到「兩個陣列都查」的保守行為。
    func owns(itemID: String) -> Bool {
        if let item = ShopCatalog.item(for: itemID) {
            return isOwned(item)
        }
        return pet.ownedItemIDs.contains(itemID) || pet.ownedPetIDs.contains(itemID)
    }

    // MARK: - 夥伴裝備

    /// 查詢某夥伴是否為目前使用中。
    func isActivePet(_ petID: String) -> Bool {
        pet.activePetID == petID
    }

    /// 切換目前使用中的夥伴。
    /// - Parameter itemID: 必須是 category == .pet 且已擁有
    @discardableResult
    func equipPet(itemID: String) -> EquipResult {
        guard let item = ShopCatalog.item(for: itemID) else { return .itemNotFound }
        guard item.category == .pet else { return .notAPet }
        guard pet.ownedPetIDs.contains(itemID) else { return .notOwned }
        pet.activePetID = itemID
        save()
        Self.logger.info("Equipped pet \(itemID, privacy: .public)")
        return .success(petID: itemID)
    }

    // MARK: - 里程碑自動解鎖

    /// 在 streak 可能發生變化後呼叫（focusCompleted / redeemPendingRewardIfAny / init 內部）。
    /// 把所有目前符合里程碑條件但尚未擁有的 .pet 類商品授予使用者。
    ///
    /// 設計原則——**一次授予，終身保留**：
    /// 本函式只「加入」 `ownedPetIDs`，不會因為 streak 之後掉回門檻以下而撤銷。
    /// 這是有意為之，讓里程碑寵物帶有「曾經達成過」的榮耀屬性，符合 Duolingo-style 情感設計。
    /// 若未來需要「季節性／時限寵物」這類會過期的機制，應另起新的 helper，不要修改此函式。
    ///
    /// 授予清單也會推進 `recentlyGrantedPetIDs`，供 UI 觀察做慶祝動畫；
    /// 觀察方應在動畫播完後呼叫 `acknowledgeGrantedPets(_:)` 清除。
    ///
    /// - Returns: 本次新增的寵物 ID 清單（同時 push 到 `recentlyGrantedPetIDs`）
    @discardableResult
    func grantMilestonePetsIfEligible() -> [String] {
        var granted: [String] = []
        for item in ShopCatalog.items(in: .pet) {
            guard case .milestone(let req) = item.unlock else { continue }
            guard !pet.ownedPetIDs.contains(item.id) else { continue }
            if meetsMilestone(req) {
                pet.ownedPetIDs.append(item.id)
                granted.append(item.id)
                Self.logger.info("Milestone granted: \(item.id, privacy: .public) (\(req.displayText, privacy: .public))")
            }
        }
        if !granted.isEmpty {
            save()
            // 合併到待慶祝清單（若 UI 尚未消費上一批，這批也排進來）
            recentlyGrantedPetIDs.append(contentsOf: granted)
        }
        return granted
    }

    /// UI 播完慶祝動畫後呼叫，從待慶祝清單中移除指定 ID。
    /// 傳 nil 則清空全部，用於使用者忽略 / 離開頁面時。
    func acknowledgeGrantedPets(_ ids: [String]? = nil) {
        if let ids {
            recentlyGrantedPetIDs.removeAll(where: { ids.contains($0) })
        } else {
            recentlyGrantedPetIDs.removeAll()
        }
    }

    // MARK: - Active Pet 解析（含孤兒自癒）

    /// 回傳目前使用中的寵物對應的 `ShopItem`；若 `activePetID` 孤兒化（catalog 中找不到），
    /// 會自動 fallback 到「第一隻擁有的寵物」→「starter」→「catalog 中第一隻寵物」，並把 `activePetID` 就地修復。
    ///
    /// 設計緣由：`activePetID` 儲存在 SwiftData，而商品定義在 bundled JSON。
    /// 若未來版本把某隻寵物的 id 改名，舊使用者的 `activePetID` 會指向不存在的項目。
    /// 所有需要「取目前寵物視覺／名字」的 callsite（如 PetView、Widget snapshot）應透過此方法取得。
    @discardableResult
    func resolvedActivePet() -> ShopItem? {
        if let id = pet.activePetID, let item = ShopCatalog.item(for: id) {
            return item
        }

        // 孤兒或未設定 → 依序找 fallback
        let fallback: ShopItem? =
            pet.ownedPetIDs.lazy.compactMap { ShopCatalog.item(for: $0) }.first
            ?? ShopCatalog.item(for: ShopCatalog.starterPetID)
            ?? ShopCatalog.items(in: .pet).first

        if let healed = fallback, pet.activePetID != healed.id {
            Self.logger.warning("activePetID 孤兒化，自癒為 \(healed.id, privacy: .public)")
            pet.activePetID = healed.id
            save()
        }
        return fallback
    }

    // MARK: - 初始夥伴 bootstrap

    /// App 啟動時呼叫一次：
    /// - 若 ownedPetIDs 為空，自動授予 starter pet（新使用者與未遷移的舊使用者都適用）
    /// - 若 activePetID 為 nil，設為 starter（或第一隻已擁有的寵物）
    func ensureStarterPet() {
        let starter = ShopCatalog.starterPetID
        var didChange = false
        if pet.ownedPetIDs.isEmpty {
            pet.ownedPetIDs = [starter]
            didChange = true
        }
        if pet.activePetID == nil {
            pet.activePetID = pet.ownedPetIDs.first ?? starter
            didChange = true
        }
        if didChange {
            save()
        }
    }

    // MARK: - R3 裝飾品換裝（Q3：全寵物共用飾品）

    /// 裝備一個飾品（需已擁有；pets 類別走 equipPet）
    func equipItem(itemID: String) {
        guard pet.ownedItemIDs.contains(itemID) else { return }
        guard !pet.equippedItemIDs.contains(itemID) else { return }
        pet.equippedItemIDs.append(itemID)
        save()
    }

    /// 卸下一個飾品
    func unequipItem(itemID: String) {
        guard pet.equippedItemIDs.contains(itemID) else { return }
        pet.equippedItemIDs.removeAll { $0 == itemID }
        save()
    }

    /// 是否已裝備指定飾品
    func isItemEquipped(_ itemID: String) -> Bool {
        pet.equippedItemIDs.contains(itemID)
    }

    /// 更新目前夥伴暱稱。空白輸入會清除自訂名稱，回到 catalog 預設名稱。
    func updatePetName(_ name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        pet.customName = String(trimmed.prefix(18))
        save()
    }

    /// 夥伴頁互動用：讓使用者直接預覽不同心情下的寵物動畫。
    func cycleMoodPreview() {
        switch pet.moodState {
        case .happy:
            pet.mood = 65
        case .normal:
            pet.mood = 35
        case .sad:
            pet.mood = 10
        case .disappointed:
            pet.mood = 90
        }
        save()
    }

    // MARK: - R2 TaskTag Seeding

    /// 首次啟動時補種四個預設 TaskTag（isBuiltIn = true）。
    /// 已存在時不重複插入（以 isBuiltIn 欄位判斷）。
    private func seedBuiltInTagsIfNeeded() {
        let descriptor = FetchDescriptor<TaskTag>(
            predicate: #Predicate { $0.isBuiltIn == true }
        )
        let existing = (try? modelContext.fetch(descriptor)) ?? []
        guard existing.isEmpty else { return }
        for tag in TaskTag.builtInSeeds {
            modelContext.insert(tag)
        }
        try? modelContext.save()
    }

    // MARK: - Private helpers

    private func isOwned(_ item: ShopItem) -> Bool {
        switch item.category {
        case .pet:
            return pet.ownedPetIDs.contains(item.id)
        case .hat, .accessory, .food, .decoration:
            return pet.ownedItemIDs.contains(item.id)
        }
    }

    private func addOwnership(of item: ShopItem) {
        switch item.category {
        case .pet:
            pet.ownedPetIDs.append(item.id)
            // 若尚未設定 active，剛購入的寵物自動成為 active
            if pet.activePetID == nil {
                pet.activePetID = item.id
            }
        case .hat, .accessory, .food, .decoration:
            pet.ownedItemIDs.append(item.id)
        }
    }

    private func meetsMilestone(_ req: MilestoneRequirement) -> Bool {
        switch req {
        case .streakDays(let n): return pet.streakDays >= n
        }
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

#if DEBUG
    /// 本機 QA 專用：只在 Debug build 編譯。用來快速檢查商店、衣櫃、寵物切換與統計畫面。
    func grantDebugQAAccess() {
        pet.coins = max(pet.coins, 99_999)
        pet.streakDays = max(pet.streakDays, 14)
        pet.totalFocusMinutes = max(pet.totalFocusMinutes, 240)

        let allItems = ShopCatalog.items
        pet.ownedPetIDs = Array(Set(pet.ownedPetIDs + allItems.filter { $0.category == .pet }.map(\.id))).sorted()
        pet.ownedItemIDs = Array(Set(pet.ownedItemIDs + allItems.filter { $0.category != .pet }.map(\.id))).sorted()
        if pet.activePetID == nil {
            pet.activePetID = ShopCatalog.starterPetID
        }

        let existingSessions = (try? modelContext.fetch(FetchDescriptor<FocusSessionLog>())) ?? []
        if existingSessions.isEmpty {
            let now = Date()
            recordFocusSession(
                duration: 25 * 60,
                plannedDuration: 25 * 60,
                startedAt: now.addingTimeInterval(-25 * 60),
                outcome: .completed,
                activity: .study
            )
            recordFocusSession(
                duration: 50 * 60,
                plannedDuration: 50 * 60,
                startedAt: now.addingTimeInterval(-26 * 60 * 60),
                outcome: .completed,
                activity: .work
            )
        }

        save()
    }
#endif

    // MARK: - Private

    /// 不拋錯版 save，log 錯誤。給多數 callsite 使用。
    private func save() {
        _ = trySave()
    }

    private func recordFocusSession(
        duration: TimeInterval,
        plannedDuration: TimeInterval,
        startedAt: Date,
        outcome: FocusSessionOutcome,
        taskID: UUID? = nil,
        subTaskID: UUID? = nil,
        activity: PetActivity = .generic
    ) {
        let endedAt = startedAt.addingTimeInterval(max(0, duration))
        modelContext.insert(
            FocusSessionLog(
                startedAt: startedAt,
                endedAt: endedAt,
                durationSeconds: duration,
                plannedSeconds: plannedDuration,
                outcome: outcome,
                taskID: taskID,
                subTaskID: subTaskID,
                activity: activity
            )
        )
    }

    /// 回報成功與否的 save，給需要據此決定後續動作的路徑（例如清 pendingReward）使用。
    @discardableResult
    private func trySave() -> Bool {
        do {
            try modelContext.save()
            return true
        } catch {
            Self.logger.error("PetService save failed: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }
}
