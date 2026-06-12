import Foundation
import Combine
import UIKit

@MainActor
@Observable
final class FocusTimerService {

    // MARK: - State

    private(set) var timeRemaining: TimeInterval = 0
    private(set) var totalTime: TimeInterval = 0
    private(set) var isRunning: Bool = false
    private(set) var isPaused: Bool = false
    /// 切換 App 超過 10 秒緩衝後為 true；session 結束時清除
    private(set) var isDistracted: Bool = false
    /// 使用者剛切出 App、仍在 10 秒寬限期內。
    private(set) var isInGracePeriod: Bool = false
    /// 每次觸發分心（grace 到期）就遞增，ContentView 用此驅動全螢幕 overlay
    private(set) var distractionCount: Int = 0
    /// 每次使用者在寬限期內回來就遞增，ContentView 用此驅動溫柔復原 toast。
    private(set) var returnedInTimeCount: Int = 0
    /// 最近一次分心實際離開的秒數（從背景開始到回到前景）
    private(set) var lastDistractionSeconds: Int = 0

    static let gracePeriodSeconds: TimeInterval = 10

    /// 本次計時綁定的主任務 ID（可為空，代表單純專注）
    private(set) var attachedTodoTaskID: UUID?
    /// 本次計時綁定的子任務 ID（可為空；若非空，attachedTodoTaskID 通常也會有值）
    private(set) var attachedSubTaskID: UUID?
    /// 本次計時對應的寵物活動類型（由任務 tag 推導；預設 .generic）
    private(set) var currentActivity: PetActivity = .generic

    var progress: Double {
        guard totalTime > 0 else { return 1.0 }
        return timeRemaining / totalTime
    }

    // MARK: - Callbacks
    /// 專注完成。帶出實際已專注秒數與本次綁定的任務/子任務 ID（可為 nil）。
    var onFocusCompleted: ((TimeInterval, TimeInterval, Date, UUID?, UUID?, PetActivity) -> Void)?
    var onFocusInterrupted: ((TimeInterval, TimeInterval, Date, UUID?, UUID?, PetActivity) -> Void)?
    var onActivityUpdate: ((TimeInterval) -> Void)?
    /// 切換 App → 10 秒緩衝開始（觸發 Live Activity 警示）
    var onGracePeriodStart: (() -> Void)?
    /// 10 秒內回到 App（清除警示）
    var onReturnedInTime: (() -> Void)?
    /// 10 秒緩衝到期 → 輕度懲罰
    var onDistracted: (() -> Void)?

    // MARK: - Private

    private var targetDate: Date?
    private var sessionStartedAt: Date?
    private var timerTask: Task<Void, Never>?
    private var gracePeriodTask: Task<Void, Never>?
    private var backgroundDate: Date?
    private var observerTokens: [Any] = []

    // UserDefaults keys
    private let targetDateKey     = "FocusTimer.targetDate"
    private let totalTimeKey      = "FocusTimer.totalTime"
    private let isPausedKey       = "FocusTimer.isPaused"
    private let remainingTimeKey  = "FocusTimer.remainingTime"  // 暫停時精確存剩餘秒數
    private let attachedTaskIDKey = "FocusTimer.attachedTaskID"
    private let attachedSubIDKey  = "FocusTimer.attachedSubID"
    private let activityKey       = "FocusTimer.activity"

    /// 「完成專注但尚未發放獎勵」的補發標記（閃退保護）。
    /// 寫入時機：三處 completion handler 在 clearPersistedState 之前都會寫入。
    /// 清除時機：PetService 成功發獎 + save 之後呼叫 clearPendingReward()。
    static let pendingRewardKey = "FocusTimer.pendingReward.v1"

    // MARK: - Pending Reward（閃退保護）

    /// 完成尚未發獎的 session 資訊。以 JSON 存於 UserDefaults。
    struct PendingReward: Codable, Equatable {
        /// 補發 token：用於 exactly-once 冪等比對（PetStatus.lastRedeemedRewardID）。
        /// optional 以相容舊版（更新前寫入、無 id）的補發記錄；nil 時退回「發一次」行為。
        let id: String?
        let seconds: TimeInterval
        let taskIDString: String?
        let subIDString: String?
        /// 寫入時間（方便 debug / 未來可加過期策略）
        let writtenAt: Date

        var taskID: UUID? { taskIDString.flatMap(UUID.init(uuidString:)) }
        var subID: UUID? { subIDString.flatMap(UUID.init(uuidString:)) }
    }

    // MARK: - Init

    init() {
        restoreStateIfNeeded()
        registerNotifications()
    }

    // 註：本 service 由 @main App struct 持有，與 App 同生命週期，
    // 不會於 runtime 被釋放，因此不需 deinit 清理 observer。
    // Notification 閉包內皆使用 [weak self]，即便真的被釋放也不會 crash。

    // MARK: - Public API

    /// 啟動專注計時。
    /// - Parameters:
    ///   - duration: 秒數
    ///   - todoTaskID: 綁定的主任務 ID（可選）
    ///   - subTaskID: 綁定的子任務 ID（可選；若非 nil，建議同時傳入 todoTaskID）
    func start(
        duration: TimeInterval,
        todoTaskID: UUID? = nil,
        subTaskID: UUID? = nil,
        activity: PetActivity = .generic
    ) {
        stop()
        totalTime = duration
        timeRemaining = duration
        sessionStartedAt = Date()
        targetDate = Date().addingTimeInterval(duration)
        isRunning = true
        isPaused = false
        attachedTodoTaskID = todoTaskID
        attachedSubTaskID = subTaskID
        currentActivity = activity
        persistState()
        scheduleTimerLoop()
    }

    func pause() {
        guard isRunning, !isPaused else { return }
        timerTask?.cancel()
        isPaused = true
        // 保留剩餘時間，清除 targetDate
        targetDate = nil
        UserDefaults.standard.removeObject(forKey: targetDateKey)
        UserDefaults.standard.set(true, forKey: isPausedKey)
    }

    func resume() {
        guard isPaused else { return }
        targetDate = Date().addingTimeInterval(timeRemaining)
        isPaused = false
        persistState()
        scheduleTimerLoop()
    }

    func stop() {
        cancelGracePeriod(triggerCallback: false)
        isDistracted = false
        isInGracePeriod = false
        distractionCount = 0
        lastDistractionSeconds = 0
        backgroundDate = nil
        let wasRunning = isRunning && !isPaused
        let interruptedStartedAt = sessionStartedAt ?? Date()
        let elapsed = wasRunning ? max(0, totalTime - timeRemaining) : 0
        let planned = totalTime
        let taskID = attachedTodoTaskID
        let subID = attachedSubTaskID
        let activity = currentActivity
        timerTask?.cancel()
        timerTask = nil
        isRunning = false
        isPaused = false
        timeRemaining = totalTime
        targetDate = nil
        sessionStartedAt = nil
        attachedTodoTaskID = nil
        attachedSubTaskID = nil
        currentActivity = .generic
        clearPersistedState()
        if wasRunning { onFocusInterrupted?(elapsed, planned, interruptedStartedAt, taskID, subID, activity) }
    }

    // MARK: - Timer Loop

    private func scheduleTimerLoop() {
        timerTask?.cancel()
        timerTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, let target = self.targetDate else { return }

                let remaining = target.timeIntervalSinceNow
                if remaining <= 0 {
                    await MainActor.run {
                        let completed = self.totalTime
                        let planned = self.totalTime
                        let startedAt = self.sessionStartedAt ?? Date().addingTimeInterval(-completed)
                        let taskID = self.attachedTodoTaskID
                        let subID  = self.attachedSubTaskID
                        let activity = self.currentActivity
                        self.timeRemaining = 0
                        self.isRunning = false
                        self.isPaused = false
                        self.sessionStartedAt = nil
                        self.attachedTodoTaskID = nil
                        self.attachedSubTaskID = nil
                        // 閃退保護：先寫入 pendingReward，再清 session state
                        Self.writePendingReward(
                            seconds: completed,
                            taskID: taskID,
                            subID: subID
                        )
                        self.clearPersistedState()
                        self.onFocusCompleted?(completed, planned, startedAt, taskID, subID, activity)
                    }
                    return
                }

                await MainActor.run {
                    self.timeRemaining = remaining
                    self.onActivityUpdate?(remaining)
                }

                do {
                    try await Task.sleep(until: .now + .milliseconds(500), clock: .continuous)
                } catch {
                    return
                }
            }
        }
    }

    // MARK: - Background / Foreground Notifications

    private func registerNotifications() {
        let foregroundToken = NotificationCenter.default.addObserver(
            forName: UIApplication.willEnterForegroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.cancelGracePeriod(triggerCallback: true)
                self.recalculateOnForeground()
            }
        }

        let backgroundToken = NotificationCenter.default.addObserver(
            forName: UIApplication.didEnterBackgroundNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.persistState()
                if self.isRunning && !self.isPaused {
                    self.backgroundDate = Date()
                    self.startGracePeriod()
                }
            }
        }

        observerTokens = [foregroundToken, backgroundToken]
    }

    // MARK: - Grace Period（深度專注防護）

    private func startGracePeriod() {
        gracePeriodTask?.cancel()
        isInGracePeriod = true
        onGracePeriodStart?()
        gracePeriodTask = Task { [weak self] in
            do {
                try await Task.sleep(
                    until: .now + .seconds(FocusTimerService.gracePeriodSeconds),
                    clock: .continuous
                )
            } catch {
                return  // 被 cancel = 使用者及時回來
            }
            await MainActor.run { [weak self] in
                guard let self, self.isRunning, !self.isPaused else { return }
                self.isInGracePeriod = false
                self.isDistracted = true
                self.distractionCount += 1
                self.gracePeriodTask = nil
                self.onDistracted?()
            }
        }
    }

    private func cancelGracePeriod(triggerCallback: Bool) {
        let wasInGrace = gracePeriodTask != nil
        gracePeriodTask?.cancel()
        gracePeriodTask = nil
        isInGracePeriod = false
        if wasInGrace && triggerCallback {
            returnedInTimeCount += 1
            onReturnedInTime?()
        } else if isDistracted, let bgDate = backgroundDate {
            // grace 已到期後才返回 → 計算實際離開秒數供 overlay 顯示
            lastDistractionSeconds = max(Int(FocusTimerService.gracePeriodSeconds),
                                         Int(Date().timeIntervalSince(bgDate)))
        }
        backgroundDate = nil
    }

    private func recalculateOnForeground() {
        guard isRunning, !isPaused, let target = targetDate else { return }
        let remaining = target.timeIntervalSinceNow
        if remaining <= 0 {
            // 在背景期間時間到了 → 觸發完成回呼，補發獎勵
            let completed = totalTime
            let planned = totalTime
            let startedAt = sessionStartedAt ?? Date().addingTimeInterval(-completed)
            let taskID = attachedTodoTaskID
            let subID  = attachedSubTaskID
            let activity = currentActivity
            timeRemaining = 0
            isRunning = false
            isPaused = false
            sessionStartedAt = nil
            attachedTodoTaskID = nil
            attachedSubTaskID = nil
            // 閃退保護：先寫入 pendingReward，再清 session state
            Self.writePendingReward(
                seconds: completed,
                taskID: taskID,
                subID: subID
            )
            clearPersistedState()
            onFocusCompleted?(completed, planned, startedAt, taskID, subID, activity)
        } else {
            timeRemaining = remaining
            scheduleTimerLoop()
        }
    }

    // MARK: - Persistence（冷啟動恢復）

    private func persistState() {
        let defaults = UserDefaults.standard
        defaults.set(targetDate?.timeIntervalSince1970, forKey: targetDateKey)
        defaults.set(totalTime, forKey: totalTimeKey)
        defaults.set(isPaused, forKey: isPausedKey)
        if isPaused { defaults.set(timeRemaining, forKey: remainingTimeKey) }
        defaults.set(attachedTodoTaskID?.uuidString, forKey: attachedTaskIDKey)
        defaults.set(attachedSubTaskID?.uuidString, forKey: attachedSubIDKey)
        defaults.set(currentActivity.rawValue, forKey: activityKey)
    }

    private func restoreStateIfNeeded() {
        let defaults = UserDefaults.standard
        let storedTotal = defaults.double(forKey: totalTimeKey)
        guard storedTotal > 0 else { return }

        totalTime = storedTotal

        // 還原附掛任務 ID
        attachedTodoTaskID = (defaults.string(forKey: attachedTaskIDKey)).flatMap(UUID.init(uuidString:))
        attachedSubTaskID  = (defaults.string(forKey: attachedSubIDKey)).flatMap(UUID.init(uuidString:))
        currentActivity = defaults.string(forKey: activityKey).flatMap(PetActivity.init(rawValue:)) ?? .generic

        if defaults.bool(forKey: isPausedKey) {
            // 暫停狀態：優先讀取精確剩餘時間，無則退回 totalTime
            let stored = defaults.double(forKey: remainingTimeKey)
            timeRemaining = stored > 0 ? stored : storedTotal
            isRunning = true
            isPaused = true
            sessionStartedAt = Date().addingTimeInterval(-(storedTotal - timeRemaining))
        } else if let targetInterval = defaults.object(forKey: targetDateKey) as? Double {
            let target = Date(timeIntervalSince1970: targetInterval)
            let remaining = target.timeIntervalSinceNow
            if remaining > 0 {
                targetDate = target
                timeRemaining = remaining
                isRunning = true
                sessionStartedAt = Date().addingTimeInterval(-(storedTotal - remaining))
                scheduleTimerLoop()
            } else {
                // 冷啟動時發現時間已到 → 只寫 pendingReward + 清 state；
                // 實際補發由 DoodleFocusApp init 在所有 service 裝配完畢後統一執行。
                // 如此避免與「App init 補發檢查」造成雙重發獎競態。
                let completed = storedTotal
                let taskID = attachedTodoTaskID
                let subID  = attachedSubTaskID
                totalTime = 0
                timeRemaining = 0
                attachedTodoTaskID = nil
                attachedSubTaskID = nil
                currentActivity = .generic
                Self.writePendingReward(
                    seconds: completed,
                    taskID: taskID,
                    subID: subID
                )
                clearPersistedState()
            }
        }
    }

    private func clearPersistedState() {
        let defaults = UserDefaults.standard
        defaults.removeObject(forKey: targetDateKey)
        defaults.removeObject(forKey: totalTimeKey)
        defaults.removeObject(forKey: isPausedKey)
        defaults.removeObject(forKey: remainingTimeKey)
        defaults.removeObject(forKey: attachedTaskIDKey)
        defaults.removeObject(forKey: attachedSubIDKey)
        defaults.removeObject(forKey: activityKey)
        // 注意：不清 pendingRewardKey，該 key 由 PetService 成功發獎後自行清除。
    }

    // MARK: - Pending Reward Helpers（static：讓 App init 未建立 service 實例時也可讀取）

    /// 寫入補發標記。session 資訊以 JSON 存於單一 key，避免半寫半清。
    static func writePendingReward(seconds: TimeInterval, taskID: UUID?, subID: UUID?) {
        let record = PendingReward(
            id: UUID().uuidString,
            seconds: seconds,
            taskIDString: taskID?.uuidString,
            subIDString: subID?.uuidString,
            writtenAt: Date()
        )
        guard let data = try? JSONEncoder().encode(record) else { return }
        UserDefaults.standard.set(data, forKey: pendingRewardKey)
    }

    /// 讀取補發標記。若無則回傳 nil。
    static func loadPendingReward() -> PendingReward? {
        guard let data = UserDefaults.standard.data(forKey: pendingRewardKey) else { return nil }
        return try? JSONDecoder().decode(PendingReward.self, from: data)
    }

    /// 清除補發標記（PetService save 成功後呼叫）。
    static func clearPendingReward() {
        UserDefaults.standard.removeObject(forKey: pendingRewardKey)
    }
}
