//
//  PremiumRecoveryDelegate.swift
//  DoodleFocus
//
//  Stage 7 / Commit 6：以 Premium entitlement 為依據的 RecoveryDelegate 實作。
//
//  策略（對應 STAGE7_PLAN.md §2.2 Premium 權益）：
//    - `.streakAtRisk` + Premium active → `.recovered(.premiumEntitlement)`（自動 streak freeze）
//    - `.streakAtRisk` + 未訂閱     → `.declined`（之後上層可加廣告續命邏輯）
//    - `.focusInterrupted`           → 一律 `.declined`
//      理由：Premium 不應讓使用者「免費分心」，否則破壞專注核心激勵；
//            未來若要加「Premium 用戶看廣告免扣分」這類混合策略，請另起 layer，不要修改本檔。
//
//  此 delegate 純邏輯、無 UI 依賴，可在 App init 期直接建立。
//  PremiumStore 以 weak 持有，避免循環引用——store 由 App root strongly retain，永遠不會先死。
//

import Foundation

@MainActor
final class PremiumRecoveryDelegate: FocusRecoveryDelegate {

    private weak var premiumStore: PremiumStore?

    init(premiumStore: PremiumStore) {
        self.premiumStore = premiumStore
    }

    func handleRecoveryEvent(_ event: FocusRecoveryEvent) async -> FocusRecoveryOutcome {
        switch event {
        case .streakAtRisk:
            // Premium 訂閱用戶享有 streak freeze 權益
            guard premiumStore?.entitlement.isActive == true else {
                return .declined
            }
            return .recovered(method: .premiumEntitlement)

        case .focusInterrupted:
            // 所有使用者（含 Premium）皆走預設懲罰路徑
            return .declined
        }
    }
}
