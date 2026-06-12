//
//  PremiumProduct.swift
//  DoodleFocus
//
//  Stage 7 / Commit 3：Premium 訂閱產品 ID 常數。
//
//  為何獨立成檔：
//    1. Product ID 字串是「代碼 ↔ App Store Connect ↔ .storekit 檔」三方同步的唯一真相來源。
//      拆成獨立檔案後，未來調整 pricing tier / 新增產品時只改一處。
//    2. 方便 catalog JSON 中的 UnlockType.iap productID 欄位 cross-reference 檢查。
//

import Foundation

/// Premium 訂閱產品 ID 常數。
/// 必須與 App Store Connect 上設定的 Product ID 完全一致，也必須與 `DoodleFocus.storekit` 檔同步。
enum PremiumProduct {

    /// 月訂閱：30 NTD / 月
    static let monthly = "name.ben.DoodleFocus.premium.monthly"

    /// 年訂閱：300 NTD / 年（折扣價，相當於 2 個月免費）
    static let annual = "name.ben.DoodleFocus.premium.annual"

    /// Subscription group 名稱（同一 group 的訂閱互斥，使用者只能訂其中一個）
    /// StoreKit 2 會自動依 group 處理升降級邏輯。
    static let subscriptionGroup = "Premium"

    /// 所有 Premium 訂閱 productID（給 `Product.products(for:)` 用）
    static let allSubscriptions: [String] = [monthly, annual]

    /// 判斷某個 productID 是否為 Premium 訂閱（非訂閱 IAP 不算）
    static func isPremiumSubscription(_ productID: String) -> Bool {
        allSubscriptions.contains(productID)
    }
}
