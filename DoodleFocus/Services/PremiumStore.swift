//
//  PremiumStore.swift
//  DoodleFocus
//
//  Stage 7 / Commit 3：StoreKit 2 Premium 訂閱 store。
//
//  職責：
//    - 載入 Premium 訂閱產品（Product.products(for:)）
//    - 訂閱 Transaction.updates 並持續刷新 entitlement
//    - 提供 purchase(_:) 給 UI
//    - 提供 purchaseConsumable(productID:) 供 UnlockType.iap 的非訂閱商品使用（Stage 7 只預留 API）
//    - 提供 restore() 給「還原購買」按鈕
//
//  SSOT 原則：
//    不自行快取 entitlement 至 UserDefaults。每次 refresh 都從 Transaction.currentEntitlements
//    重新計算，完全信任 StoreKit 2 對離線 / 過期 / 家庭共享的判斷。
//
//  執行緒：
//    @MainActor。Transaction.updates 的 detached task 內部呼叫 MainActor-isolated 方法時會自動 hop。
//
//  生命週期：
//    `start()` 由 App init 最早期呼叫一次。updatesTask 會跟 App 同生命週期持續跑。
//    無需 deinit 清理：PremiumStore 由 @main App 持有，不會被釋放。
//

import Foundation
import StoreKit
import os.log

/// Premium store 錯誤。
enum PremiumStoreError: Error, LocalizedError {
    case productNotFound(productID: String)
    case notImplemented
    case purchaseFailed(underlying: Error)
    case restoreFailed(underlying: Error)
    case verificationFailed

    var errorDescription: String? {
        switch self {
        case .productNotFound(let id): return "找不到產品：\(id)"
        case .notImplemented: return "此功能尚未開放"
        case .purchaseFailed(let err): return "購買失敗：\(err.localizedDescription)"
        case .restoreFailed(let err): return "還原購買失敗：\(err.localizedDescription)"
        case .verificationFailed: return "交易驗證失敗"
        }
    }
}

@MainActor
@Observable
final class PremiumStore {

    // MARK: - Published state

    /// 目前 Premium 權益。App 啟動時預設 inactive，start() 完成 refresh 後才是真實值。
    private(set) var entitlement: PremiumEntitlement = .inactive

    /// 可購買的 Premium 訂閱商品（由 StoreKit 於 start() 時載入）。
    /// UI 可據此呈現定價、本地化名稱。
    private(set) var availableSubscriptions: [Product] = []

    /// entitlement 是否已完成至少一次 refresh（避免 UI 在 inactive 初始值上錯判未訂閱）。
    private(set) var isEntitlementResolved: Bool = false

    // MARK: - Private

    @ObservationIgnored
    private var updatesTask: Task<Void, Never>?

    @ObservationIgnored
    private static let logger = Logger(subsystem: "name.ben.DoodleFocus", category: "PremiumStore")

    init() {}

    // MARK: - Lifecycle

    /// 由 App init 最早期呼叫一次。做三件事：
    /// 1. 啟動 Transaction.updates 監聽（處理訂閱續期 / 退款 / 家庭共享變動）
    /// 2. 載入訂閱產品 metadata
    /// 3. Refresh 目前 entitlement
    ///
    /// 若已呼叫過（updatesTask 存在），會取消舊 task 再重建——方便 hot reload / unit test。
    func start() async {
        updatesTask?.cancel()
        updatesTask = Task.detached { [weak self] in
            for await result in Transaction.updates {
                guard let self else { return }
                await self.handle(verificationResult: result)
            }
        }
        await loadProducts()
        await refreshEntitlement()
    }

    /// 取消背景 Transaction.updates 監聽。正常情境不會用到（App 生命週期同 store），
    /// 主要給 unit test tearDown 呼叫。
    func stop() {
        updatesTask?.cancel()
        updatesTask = nil
    }

    // MARK: - Product loading

    /// 從 App Store / .storekit 檔載入訂閱產品 metadata。
    /// 失敗時 `availableSubscriptions` 保持空陣列，UI 需自行處理「無法載入商品」情況。
    func loadProducts() async {
        do {
            let products = try await Product.products(for: PremiumProduct.allSubscriptions)
            // 依價格由低到高排序，UI 顯示一致
            availableSubscriptions = products.sorted { $0.price < $1.price }
            Self.logger.info("Loaded \(self.availableSubscriptions.count) Premium products")
        } catch {
            Self.logger.error("loadProducts failed: \(error.localizedDescription, privacy: .public)")
            availableSubscriptions = []
        }
    }

    // MARK: - Entitlement refresh

    /// 掃描 `Transaction.currentEntitlements`，找出目前生效的 Premium 訂閱並更新 `entitlement`。
    /// 完成後 `isEntitlementResolved` 為 true。
    ///
    /// 規則：
    /// - 優先取未退款、未過期的 verified transaction
    /// - 若有多筆（理論上不會，因為訂閱 group 互斥），取 expirationDate 最晚者
    /// - 無有效訂閱 → `.inactive`
    func refreshEntitlement() async {
        var best: (transaction: Transaction, expiry: Date?)? = nil

        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            guard PremiumProduct.isPremiumSubscription(transaction.productID) else { continue }
            guard transaction.revocationDate == nil else { continue }

            let expiry = transaction.expirationDate
            // 嚴格小於：expiry == Date() 的那一刻訂閱仍算有效，避免邊界誤判
            if let expiry, expiry < Date() { continue }

            if let current = best {
                // 取 expiry 較晚者（nil 視為無限久，排最前）
                let currentExpiry = current.expiry ?? .distantFuture
                let newExpiry = expiry ?? .distantFuture
                if newExpiry > currentExpiry {
                    best = (transaction, expiry)
                }
            } else {
                best = (transaction, expiry)
            }
        }

        if let (transaction, expiry) = best {
            entitlement = PremiumEntitlement(
                isActive: true,
                expirationDate: expiry,
                productID: transaction.productID
            )
            Self.logger.info("Entitlement active: \(transaction.productID, privacy: .public), expires: \(String(describing: expiry), privacy: .public)")
        } else {
            entitlement = .inactive
            Self.logger.info("Entitlement inactive")
        }
        isEntitlementResolved = true
    }

    // MARK: - Purchase

    /// 購買訂閱。呼叫者負責處理 throw 的錯誤與 UI 顯示。
    /// 成功（verified）後自動 refreshEntitlement 並 finish transaction。
    @discardableResult
    func purchase(_ product: Product) async throws -> Product.PurchaseResult {
        do {
            let result = try await product.purchase()
            switch result {
            case .success(let verification):
                try await handleSuccessfulVerification(verification)
            case .userCancelled:
                Self.logger.info("Purchase cancelled by user: \(product.id, privacy: .public)")
            case .pending:
                Self.logger.info("Purchase pending (e.g. Ask to Buy): \(product.id, privacy: .public)")
            @unknown default:
                break
            }
            return result
        } catch {
            Self.logger.error("Purchase error for \(product.id, privacy: .public): \(error.localizedDescription, privacy: .public)")
            throw PremiumStoreError.purchaseFailed(underlying: error)
        }
    }

    /// 購買非訂閱 IAP 商品（對應 UnlockType.iap 分支）。
    ///
    /// Stage 7 MVP：catalog 目前沒有任何 .iap 項目，此 API 僅為架構預留。
    /// 實際接入需要：
    /// 1. App Store Connect / .storekit 檔新增 consumable 或 non-consumable 商品
    /// 2. 購買成功後呼叫 `PetService.grantIAPItem(itemID:)` 完成授權
    ///
    /// - Throws: `PremiumStoreError.productNotFound` 若 productID 不在 availableSubscriptions 且也不是已知的非訂閱商品
    func purchaseConsumable(productID: String) async throws -> Product.PurchaseResult {
        // Stage 7 預留；接入時需 (a) 擴充 allProductIDs (b) 在 loadProducts 同步載入
        throw PremiumStoreError.notImplemented
    }

    // MARK: - Restore

    /// 還原購買。App Store 審核要求必須提供此功能（Guideline 3.1.1）。
    /// 通常接在「設定 → 還原購買」按鈕。
    func restore() async throws {
        do {
            try await AppStore.sync()
            Self.logger.info("AppStore.sync() completed")
        } catch {
            Self.logger.error("AppStore.sync() failed: \(error.localizedDescription, privacy: .public)")
            await refreshEntitlement()
            throw PremiumStoreError.restoreFailed(underlying: error)
        }
        await refreshEntitlement()
    }

#if DEBUG
    /// 本機 QA 專用：只在 Debug build 編譯，用來快速檢查 Premium UI 與 streak 保護流程。
    /// Release/App Store build 不包含此方法。
    func enableDebugEntitlement() {
        entitlement = PremiumEntitlement(
            isActive: true,
            expirationDate: Calendar.current.date(byAdding: .year, value: 1, to: Date()),
            productID: PremiumProduct.annual
        )
        isEntitlementResolved = true
    }
#endif

    // MARK: - Private

    private func handle(verificationResult result: VerificationResult<Transaction>) async {
        switch result {
        case .verified(let transaction):
            Self.logger.info("Transaction.updates verified: \(transaction.productID, privacy: .public)")
            await refreshEntitlement()
            await transaction.finish()
        case .unverified(_, let error):
            // JWS 驗證失敗：不授予權益。可能是被竄改或 sandbox / production 環境錯配。
            Self.logger.error("Transaction.updates unverified: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func handleSuccessfulVerification(_ result: VerificationResult<Transaction>) async throws {
        switch result {
        case .verified(let transaction):
            await refreshEntitlement()
            await transaction.finish()
        case .unverified:
            throw PremiumStoreError.verificationFailed
        }
    }
}
