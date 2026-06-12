import Foundation
import SwiftUI
import os.log

// MARK: - Unlock Type

/// 解鎖機制。以 tagged union 方式編碼，未來新增類型（例如廣告解鎖）只要加 case 即可。
enum UnlockType: Hashable {
    case coins(price: Int)
    case milestone(MilestoneRequirement)
    case iap(productID: String)
}

extension UnlockType: Codable {
    private enum Kind: String, Codable { case coins, milestone, iap }
    private enum CodingKeys: String, CodingKey { case kind, price, milestone, productID }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try c.decode(Kind.self, forKey: .kind)
        switch kind {
        case .coins:
            let price = try c.decode(Int.self, forKey: .price)
            self = .coins(price: price)
        case .milestone:
            let req = try c.decode(MilestoneRequirement.self, forKey: .milestone)
            self = .milestone(req)
        case .iap:
            let pid = try c.decode(String.self, forKey: .productID)
            self = .iap(productID: pid)
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .coins(let p):
            try c.encode(Kind.coins, forKey: .kind)
            try c.encode(p, forKey: .price)
        case .milestone(let req):
            try c.encode(Kind.milestone, forKey: .kind)
            try c.encode(req, forKey: .milestone)
        case .iap(let pid):
            try c.encode(Kind.iap, forKey: .kind)
            try c.encode(pid, forKey: .productID)
        }
    }
}

extension UnlockType {
    /// 該商品若以 coins 販售時的金額；其他類型回傳 0（供向下相容舊 UI）。
    var coinPrice: Int {
        if case .coins(let p) = self { return p }
        return 0
    }
}

// MARK: - Milestone Requirement

/// 里程碑解鎖條件。目前只支援連續專注天數；未來可擴充累積時數、完成任務數等。
enum MilestoneRequirement: Hashable {
    case streakDays(Int)
}

extension MilestoneRequirement: Codable {
    private enum Kind: String, Codable { case streakDays }
    private enum CodingKeys: String, CodingKey { case kind, days }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try c.decode(Kind.self, forKey: .kind)
        switch kind {
        case .streakDays:
            let d = try c.decode(Int.self, forKey: .days)
            self = .streakDays(d)
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .streakDays(let d):
            try c.encode(Kind.streakDays, forKey: .kind)
            try c.encode(d, forKey: .days)
        }
    }
}

extension MilestoneRequirement {
    /// 商店卡片上顯示的簡短要求文字。
    var displayText: String {
        switch self {
        case .streakDays(let n): return "連續 \(n) 天專注解鎖"
        }
    }
}

// MARK: - Color Name (Codable bridge)

/// Codable 不支援 SwiftUI.Color，所以 JSON 中用 ColorName 字串表示。
enum ColorName: String, Codable, Hashable {
    case yellow, indigo, pink, brown, red, blue, orange, green, purple, cyan, mint, teal, gray

    var color: Color {
        switch self {
        case .yellow: .yellow
        case .indigo: .indigo
        case .pink:   .pink
        case .brown:  .brown
        case .red:    .red
        case .blue:   .blue
        case .orange: .orange
        case .green:  .green
        case .purple: .purple
        case .cyan:   .cyan
        case .mint:   .mint
        case .teal:   .teal
        case .gray:   .gray
        }
    }
}

// MARK: - Category

enum ShopCategory: String, Codable, CaseIterable, Identifiable {
    case pet         // 寵物夥伴（新）
    case hat         // 帽飾
    case accessory   // 配件
    case food        // 點心（純裝飾）
    case decoration  // 場景裝飾

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .pet:        return "夥伴"
        case .hat:        return "帽飾"
        case .accessory:  return "配件"
        case .food:       return "點心"
        case .decoration: return "裝飾"
        }
    }

    var systemImage: String {
        switch self {
        case .pet:        return "pawprint.fill"
        case .hat:        return "graduationcap.fill"
        case .accessory:  return "sparkles"
        case .food:       return "fork.knife"
        case .decoration: return "house.fill"
        }
    }
}

// MARK: - Item Model

struct ShopItem: Codable, Identifiable, Hashable {
    let id: String
    let name: String
    let itemDescription: String
    let iconName: String        // SF Symbol
    let tint: ColorName
    let category: ShopCategory
    let unlock: UnlockType

    /// 給 UI 使用的 SwiftUI.Color（非 Codable，不會進入 JSON）
    var tintColor: Color { tint.color }

    /// 向下相容：舊程式碼讀 `.price` 時仍可運作（非 coins 解鎖回傳 0）。
    var price: Int { unlock.coinPrice }

    /// CodingKeys 顯式列出以排除 computed property，避免 Codable 自動產生錯誤欄位。
    enum CodingKeys: String, CodingKey {
        case id, name, itemDescription, iconName, tint, category, unlock
    }
}

// MARK: - Promotions

/// 商店促銷資料。
///
/// v1.0 先使用本地固定企劃：UI、扣款與測試共用同一份模型，避免 banner 顯示折扣但購買仍扣原價。
/// 未來若要接遠端配置，可以保留這個 value model，只替換 `ShopPromotions.currentOffers` 的資料來源。
struct ShopPromotion: Identifiable, Hashable {
    enum Kind: String, Hashable {
        case weeklyNew
        case todayDeal
    }

    let kind: Kind
    let itemID: String
    let title: String
    let subtitle: String
    let discountPercent: Int
    let accent: ColorName

    var id: String { "\(kind.rawValue).\(itemID)" }

    var badgeText: String {
        switch kind {
        case .weeklyNew:
            return "本週新品"
        case .todayDeal:
            return "今日優惠"
        }
    }

    var discountText: String {
        let percent = max(0, min(discountPercent, 100))
        let payablePercent = 100 - percent
        if payablePercent % 10 == 0 {
            return "\(payablePercent / 10) 折"
        }
        return "\(payablePercent) 折"
    }

    func effectiveCoinPrice(for item: ShopItem) -> Int? {
        guard item.id == itemID, case .coins(let originalPrice) = item.unlock else {
            return nil
        }
        guard discountPercent > 0 else {
            return originalPrice
        }
        if originalPrice == 0 {
            return 0
        }
        let clampedDiscount = max(0, min(discountPercent, 100))
        return max(1, originalPrice * (100 - clampedDiscount) / 100)
    }
}

enum ShopPromotions {
    static let weeklyNewItemID = "deco_plant"

    static var currentOffers: [ShopPromotion] {
        [
            ShopPromotion(
                kind: .weeklyNew,
                itemID: weeklyNewItemID,
                title: "本週新品 / 今日優惠 - 小盆栽 8 折",
                subtitle: "把書桌添一點綠，今天入手更划算",
                discountPercent: 20,
                accent: .orange
            )
        ]
    }

    static func promotion(for item: ShopItem) -> ShopPromotion? {
        currentOffers.first { $0.itemID == item.id && $0.effectiveCoinPrice(for: item) != nil }
    }

    static func effectiveCoinPrice(for item: ShopItem) -> Int? {
        promotion(for: item)?.effectiveCoinPrice(for: item)
    }
}

// MARK: - Catalog

/// 商店目錄：從 App Bundle 的 `shop_catalog.json` 讀取；失敗時回落到空清單 + assertionFailure。
/// 未來若要切到遠端 Remote Config，只需把 `loadFromBundle()` 換成網路讀取即可。
enum ShopCatalog {

    private static let logger = Logger(subsystem: "name.ben.DoodleFocus", category: "ShopCatalog")

    /// 預設寵物 ID——新使用者啟動時會自動擁有並設為 active。
    /// 注意：此常數必須與 `shop_catalog.json` 中某一件 `category == "pet"` 的項目 id 一致；
    ///       `loadFromBundle` 會在載入時驗證，不一致會在 debug 觸發 assertionFailure。
    static let starterPetID: String = "pet_bear"

    /// 目前 loader 能處理的 catalog JSON 版本號。
    /// JSON 結構若有破壞性變更（例如 UnlockType 新增無法向下相容的 case），
    /// 應將 JSON 的 "version" 同步提昇，並在此加上相應的 decoder 路徑或拒絕載入。
    private static let supportedVersion: Int = 1

    /// 目錄資料。lazy 靜態一次性載入。
    private static let storage: [ShopItem] = loadFromBundle()

    static var items: [ShopItem] { storage }

    static func item(for id: String) -> ShopItem? {
        storage.first(where: { $0.id == id })
    }

    static func items(in category: ShopCategory) -> [ShopItem] {
        storage.filter { $0.category == category }
    }

    // MARK: - Loader

    private struct CatalogWrapper: Decodable {
        let version: Int
        let items: [ShopItem]
    }

    private static func loadFromBundle() -> [ShopItem] {
        guard let url = Bundle.main.url(forResource: "shop_catalog", withExtension: "json") else {
            assertionFailure("shop_catalog.json 未在 bundle 中（確認已加入 DoodleFocus target 的 Copy Bundle Resources）")
            logger.error("shop_catalog.json not found in bundle")
            return []
        }
        do {
            let data = try Data(contentsOf: url)
            let wrapper = try JSONDecoder().decode(CatalogWrapper.self, from: data)

            // Gate 1：版本相容性——不相容就直接拒絕載入避免以舊 decoder 解新格式造成隱性錯誤
            guard wrapper.version == supportedVersion else {
                assertionFailure("shop_catalog.json 版本 \(wrapper.version) 不被支援（loader 期待 \(supportedVersion)）")
                logger.error("Unsupported catalog version: \(wrapper.version), expected \(supportedVersion)")
                return []
            }

            // Gate 2：初始夥伴存在性——PetService.ensureStarterPet 依賴此項目
            if !wrapper.items.contains(where: { $0.id == starterPetID }) {
                assertionFailure("shop_catalog.json 缺少初始夥伴項目 '\(starterPetID)'")
                logger.error("Catalog missing starter pet: \(starterPetID, privacy: .public)")
            }

            // Gate 3：重複 ID 偵測——避免 ownership 邏輯依 id 查找時取到錯的那一筆
            let idCounts = Dictionary(wrapper.items.map { ($0.id, 1) }, uniquingKeysWith: +)
            let duplicates = idCounts.filter { $0.value > 1 }.map(\.key)
            if !duplicates.isEmpty {
                assertionFailure("shop_catalog.json 含重複 ID: \(duplicates)")
                logger.error("Duplicate item IDs: \(duplicates, privacy: .public)")
            }

            // Gate 4：IAP productID 非空——Stage 7 接 StoreKit 前就把這道防線建起來
            for item in wrapper.items {
                if case .iap(let pid) = item.unlock, pid.isEmpty {
                    assertionFailure("IAP 商品 '\(item.id)' 的 productID 為空")
                    logger.error("Empty IAP productID for item: \(item.id, privacy: .public)")
                }
            }

            logger.info("Loaded shop catalog v\(wrapper.version) with \(wrapper.items.count) items")
            return wrapper.items
        } catch {
            assertionFailure("shop_catalog.json 解碼失敗:\(error)")
            logger.error("Failed to decode shop_catalog.json: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }
}
