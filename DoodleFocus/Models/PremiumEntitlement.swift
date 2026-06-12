//
//  PremiumEntitlement.swift
//  DoodleFocus
//
//  Stage 7 / Commit 3：Premium 權益結果 struct。
//
//  設計原則（來自 Stage 7 設計文件 §2.6）：
//    不自行快取至 UserDefaults。entitlement 的唯一真相來源是 StoreKit 2 的
//    `Transaction.currentEntitlements`。本 struct 只是把它翻譯成「業務邏輯好用」的形式。
//

import Foundation

/// Premium 權益目前狀態。由 `PremiumStore.entitlement` 發佈。
struct PremiumEntitlement: Equatable {

    /// 是否目前有效（尚未過期、未被退款）
    let isActive: Bool

    /// 訂閱到期時間。nil 代表沒有有效訂閱、或來源未提供時間（極少數情境）。
    /// UI 可用於顯示「訂閱至 YYYY/MM/DD」。
    let expirationDate: Date?

    /// 目前生效的訂閱 productID。
    /// 主要用於：UI 顯示「您正在使用月訂閱/年訂閱」、升降級提示。
    let productID: String?

    /// 預設值：未訂閱 / App 啟動早期尚未驗證完的狀態。
    static let inactive = PremiumEntitlement(
        isActive: false,
        expirationDate: nil,
        productID: nil
    )

    /// 便利屬性：判斷特定產品是否正在生效。
    func isActive(for productID: String) -> Bool {
        isActive && self.productID == productID
    }

    /// 便利屬性：距離到期剩餘秒數。已過期或無訂閱時為 nil。
    var secondsUntilExpiration: TimeInterval? {
        guard isActive, let expiry = expirationDate else { return nil }
        let remaining = expiry.timeIntervalSinceNow
        return remaining > 0 ? remaining : nil
    }
}
