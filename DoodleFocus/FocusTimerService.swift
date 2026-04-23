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
    /// 每次觸發分心（grace 到期）就遞增，ContentView 用此驅動全螢幕 overlay
    private(set) var distractionCount: Int = 0
    /// 最近一次分心實際離開的秒數（從背景開始到回到前景）
    private(set) var lastDistractionSeconds: Int = 0

    static let gracePeriodSeconds: TimeInterval = 10

    /// 本次計時綁定的主任務 ID（可為空，代表單純專注）
    private(set) var attachedTodoTaskID: UUID?
    /// 本次計時綁定的子任務 ID（可為空；若非空，attachedTodoTaskID 通常也會有值）
    private(set) var attachedSubTaskID: UUID?

    var progress: Double {
        guard totalTime > 0 else { return 1.0 }
        return timeRemaining / totalTime
    }

    // MARK: - Callbacks
    /// 專注完成。帶出實際已專注秒數與本次綁定的任務/子任務 ID（可為 nil）。
    var onFocusCompleted: ((TimeInterval, UUID?, UUID?) -> Void)?
    var onFocusInterrupted: (() -> Void)?
    var onActivityUpdate: ((TimeInterval) -> Void)?
    /// 切換 App → 10 秒緩衝開始（觸發 Live Activity 警示）
    var onGracePeriodStart: (() -> Void)?
    /// 10 秒內回到 App（清除警示）
    var onReturnedInTime: (() -> Void)?
    /// 10 秒緩衝到期 → 輕度懲罰
    var onDistracted: (() -> Void)?

    // MARK: - Private

    private var targetDate: Date?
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
        subTaskID: UUID? = nil
    ) {
        stop()
        totalTime = duration
        timeRemaining = duration
        targetDate = Date().addingTimeInterval(duration)
        isRunning = true
        isPaused = false
        attachedTodoTaskID = todoTaskID
        attachedSubTaskID = subTaskID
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
        distractionCount = 0
        lastDistractionSeconds = 0
        backgroundDate = nil
        let wasRunning = isRunning && !isPaused
        timerTask?.cancel()
        timerTask = nil
        isRunning = false
        isPaused = false
        timeRemaining = totalTime
        targetDate = nil
        attachedTodoTaskID = nil
        attachedSubTaskID = nil
        clearPersistedState()
        if wasRunning { onFocusInterrupted?() }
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
                        let taskID = self.attachedTodoTaskID
                        let subID  = self.attachedSubTaskID
                        self.timeRemaining = 0
                        self.isRunning = false
                        self.isPaused = false
                        self.attachedTodoTaskID = nil
                        self.attachedSubTaskID = nil
                        self.clearPersistedState()
                        self.onFocusCompleted?(completed, taskID, subID)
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
        if wasInGrace && triggerCallback {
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
            let taskID = attachedTodoTaskID
            let subID  = attachedSubTaskID
            timeRemaining = 0
            isRunning = false
            isPaused = false
            attachedTodoTaskID = nil
            attachedSubTaskID = nil
            clearPersistedState()
            onFocusCompleted?(completed, taskID, subID)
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
    }

    private func restoreStateIfNeeded() {
        let defaults = UserDefaults.standard
        let storedTotal = defaults.double(forKey: totalTimeKey)
        guard storedTotal > 0 else { return }

        totalTime = storedTotal

        // 還原附掛任務 ID
        attachedTodoTaskID = (defaults.string(forKey: attachedTaskIDKey)).flatMap(UUID.init(uuidString:))
        attachedSubTaskID  = (defaults.string(forKey: attachedSubIDKey)).flatMap(UUID.init(uuidString:))

        if defaults.bool(forKey: isPausedKey) {
            // 暫停狀態：優先讀取精確剩餘時間，無則退回 totalTime
            let stored = defaults.double(forKey: remainingTimeKey)
            timeRemaining = stored > 0 ? stored : storedTotal
            isRunning = true
            isPaused = true
        } else if let targetInterval = defaults.object(forKey: targetDateKey) as? Double {
            let target = Date(timeIntervalSince1970: targetInterval)
            let remaining = target.timeIntervalSinceNow
            if remaining > 0 {
                targetDate = target
                timeRemaining = remaining
                isRunning = true
                scheduleTimerLoop()
            } else {
                // 冷啟動時發現時間已到 → 延後到 app 首幀後觸發完成回呼
                // （callback 於 init 時尚未設定，需等 App 裝配完畢）
                let completed = storedTotal
                let taskID = attachedTodoTaskID
                let subID  = attachedSubTaskID
                totalTime = 0
                timeRemaining = 0
                attachedTodoTaskID = nil
                attachedSubTaskID = nil
                clearPersistedState()
                Task { @MainActor [weak self] in
                    // 給外層 App 一幀設定 onFocusCompleted
                    try? await Task.sleep(for: .milliseconds(50))
                    self?.onFocusCompleted?(completed, taskID, subID)
                }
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
    }
}
