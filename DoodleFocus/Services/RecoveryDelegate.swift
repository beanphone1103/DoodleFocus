//
//  RecoveryDelegate.swift
//  DoodleFocus
//
//  Stage 7 / Commit 1：專注挽救協議。
//
//  設計目的：
//    把「專注被中斷」、「Streak 即將斷掉」這兩個可挽救時刻，從 PetService 的懲罰邏輯中解耦。
//    Service 端只負責「發生了什麼事 + 照預設流程懲罰」，是否有挽救方案則由 delegate 決定。
//    Delegate 由 UI layer（App root）指派，可以是 Premium 續命、看廣告、或 no-op。
//
//  執行緒：
//    所有 public 介面皆 @MainActor。Async handler 為未來廣告 SDK 預留非同步模型。
//
//  冪等性：
//    - `focusInterrupted` 由 FocusTimerService 的 grace-period task 保證單次觸發。
//    - `streakAtRisk` 呼叫端用 UserDefaults 每日去重（見 PetService.checkStreakAtRisk）。
//
//  擴充性：
//    每個 event 附 RecoveryContext（字典型 payload），新增欄位不破壞既有 delegate 實作。
//

import Foundation

// MARK: - RecoveryContext

/// 傳遞給 delegate 的擴充資訊。採字典（強類型 key）而非 struct，以便新增欄位不破壞既有 delegate。
///
/// 取值以 `String` 為底層儲存（方便未來序列化）；常用整數欄位另提供 typed getter。
/// 新增欄位時請在 `RecoveryContextKey` 加 case 並於下方可選地提供 typed getter。
struct RecoveryContext: Equatable {
    private var storage: [RecoveryContextKey: String]

    init(_ pairs: [RecoveryContextKey: String] = [:]) {
        self.storage = pairs
    }

    subscript(key: RecoveryContextKey) -> String? {
        get { storage[key] }
        set { storage[key] = newValue }
    }

    // MARK: Typed getters（新增欄位時依需要補）

    var currentCoins: Int? { storage[.currentCoins].flatMap(Int.init) }
    var petMood: Int? { storage[.petMood].flatMap(Int.init) }

    // MARK: Convenience

    var isEmpty: Bool { storage.isEmpty }
}

/// RecoveryContext 強類型 key。
/// 新增 case **不會** 破壞既有 delegate：未知 key 讀到 nil 即可。
enum RecoveryContextKey: String, Hashable {
    case currentCoins
    case petMood
}

// MARK: - FocusRecoveryEvent

/// 可挽救事件。每個 case 都附 `RecoveryContext` 供 delegate 決策。
enum FocusRecoveryEvent: Equatable {
    /// 專注被中斷（離開 App 超過 grace 期）。
    /// - `sessionElapsed`：本次專注已累積秒數（= totalTime - timeRemaining）
    case focusInterrupted(sessionElapsed: TimeInterval, context: RecoveryContext)

    /// Streak 即將於今日結束斷掉（本日尚未專注、已過警戒時點）。
    /// - `currentStreak`：目前連續天數，方便 delegate 在彈窗顯示「不想斷掉 N 天連續專注吧？」
    case streakAtRisk(currentStreak: Int, context: RecoveryContext)

    /// 取出 context（未來新增 case 別忘了在此補）。
    var context: RecoveryContext {
        switch self {
        case .focusInterrupted(_, let c), .streakAtRisk(_, let c):
            return c
        }
    }
}

// MARK: - FocusRecoveryOutcome

/// Delegate 回報的挽救結果。
enum FocusRecoveryOutcome: Equatable {
    /// 已挽救（例：Premium 用戶免費續命、看完廣告、購買續命消耗品）。
    /// 呼叫方應**略過**預設懲罰邏輯。
    case recovered(method: RecoveryMethod)

    /// 無法或不願處理。呼叫方繼續預設懲罰邏輯。
    case declined

    // 非同步 `.pending` path 保留給 Stage 8 真正接廣告 SDK 時擴充。
}

/// 挽救方式。用於 analytics 與未來 UI 呈現。
enum RecoveryMethod: Equatable {
    case premiumEntitlement   // Premium 訂閱用戶免費續命
    case rewardedAd           // 看廣告（Stage 7 預留，不實作）
    case iapConsumable        // 購買消耗性 IAP（Stage 7 預留）
}

// MARK: - FocusRecoveryDelegate

/// 專注挽救 delegate。所有方法必須在 MainActor 執行。
///
/// 實作方重點：
/// - **冪等性**：同一個 event 若因競態重複觸發，delegate 應自行 dedupe（呼叫端會盡量保證單次，但 defense in depth）。
/// - **快速回傳**：若需要長流程（廣告 SDK），應在 UI 內完成後才 resolve，不阻塞呼叫端過久。
@MainActor
protocol FocusRecoveryDelegate: AnyObject {
    /// 遇到可挽救事件時呼叫。若 delegate 願意處理，應在此方法內完成 UI 與副作用後回傳 `.recovered(...)`。
    /// 回傳 `.declined` 讓呼叫方走預設懲罰。
    func handleRecoveryEvent(_ event: FocusRecoveryEvent) async -> FocusRecoveryOutcome
}

// MARK: - NoOpRecoveryDelegate

/// 預設實作：永遠拒絕挽救。
/// 確保 App init 順序中 `RecoveryCoordinator.delegate` 為 nil 的窗口期行為安全。
final class NoOpRecoveryDelegate: FocusRecoveryDelegate {
    func handleRecoveryEvent(_ event: FocusRecoveryEvent) async -> FocusRecoveryOutcome {
        .declined
    }
}

// MARK: - RecoveryCoordinator

/// App 根層持有的挽救分派器。
///
/// 角色：
/// - `FocusTimerService` / `PetService` 都不直接依賴具體 delegate；透過此 coordinator 發送 event。
/// - UI layer（App root）在 view hierarchy 準備好之後，把真正的 delegate 設給 `delegate`。
/// - 若 `delegate` 尚未設定，會回退到 `NoOpRecoveryDelegate`，整條路徑不會 crash。
///
/// 持有關係：coordinator 對 delegate 為 `weak`，避免循環引用。
@MainActor
@Observable
final class RecoveryCoordinator {

    /// 由 UI layer 指派。weak 避免循環引用——delegate 通常是某個 view model / coordinator 物件。
    weak var delegate: FocusRecoveryDelegate?

    /// Coordinator 自己持有一份 NoOp 實例，確保 delegate 為 nil 時仍能提供一致行為。
    /// 標註 `@ObservationIgnored` 因 NoOp 本身是 immutable 常數、不需要被觀察。
    @ObservationIgnored
    private let noOpFallback: FocusRecoveryDelegate = NoOpRecoveryDelegate()

    init() {}

    /// Service 呼叫的入口。
    /// - delegate 為 nil 時退回 NoOp（永遠 declined）
    /// - delegate 存在時由其接手
    func dispatch(_ event: FocusRecoveryEvent) async -> FocusRecoveryOutcome {
        let target: FocusRecoveryDelegate = delegate ?? noOpFallback
        return await target.handleRecoveryEvent(event)
    }

    /// 測試 / Preview 專用：直接指派一個 strongly-held delegate（例如 closure-based fake）。
    /// Production 路徑請用 `delegate =` 賦值以保持 weak 語意。
    func setDelegateForTesting(_ testDelegate: FocusRecoveryDelegate) {
        self.delegate = testDelegate
    }
}
