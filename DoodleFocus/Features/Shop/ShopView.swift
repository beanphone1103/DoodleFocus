import SwiftUI
import StoreKit
import MarkdownUI

private enum ShopShelfCategory: String, CaseIterable, Identifiable {
    case pets
    case outfit
    case decor

    static let visibleCases: [ShopShelfCategory] = [.pets]

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .pets: return "寵物"
        case .outfit: return "服裝"
        case .decor: return "擺飾"
        }
    }

    var accessibilityIdentifier: String {
        switch self {
        case .pets: return "shopCategory.pet"
        case .outfit: return "shopCategory.hat"
        case .decor: return "shopCategory.decoration"
        }
    }

    func includes(_ category: ShopCategory) -> Bool {
        switch self {
        case .pets:
            return category == .pet
        case .outfit:
            return category == .hat || category == .accessory
        case .decor:
            return category == .food || category == .decoration
        }
    }

    static func containing(_ category: ShopCategory) -> ShopShelfCategory? {
        allCases.first { $0.includes(category) }
    }
}

struct ShopView: View {
    @Environment(PetService.self) private var petService
    @Environment(TimeOfDayThemeService.self) private var themeService
    /// Stage 7：注入 Premium store 供 IAP 解鎖 flow。
    /// UnlockType.iap 商品 tap 後會走 premiumStore.purchaseConsumable → petService.grantIAPItem。
    @Environment(PremiumStore.self) private var premiumStore

    @State private var selectedCategory: ShopShelfCategory = .pets
    @State private var pendingPurchase: ShopItem?
    @State private var purchaseFeedback: PurchaseFeedback?
    @State private var showPremiumPaywall = false
    @State private var showPrivacySupport = false
    /// 正在 IAP 購買中的 item.id；用於 disable 按鈕避免重複點擊
    @State private var iapInflight: String? = nil
    /// App Store 審核要求訂閱 / IAP 需提供明確的還原購買入口。
    @State private var isRestoringPurchases = false
    /// R3：購買成功後觸發開箱動畫
    @State private var giftBoxItem: ShopItem? = nil

    private let gridColumns = [
        GridItem(.flexible(), spacing: 18),
        GridItem(.flexible(), spacing: 18)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    basketHeader
                    dividerScribble
                    if ShopShelfCategory.visibleCases.count > 1 {
                        categoryPicker
                    }
                    if featuredOfferItem?.category == .pet {
                        weeklyOfferBanner
                    }
                    shopIntroCard
                    itemGrid
                }
                .padding(.horizontal, 22)
                .padding(.top, 22)
                .padding(.bottom, 34)
            }
            .background(PaperBackground(theme: themeService.theme).ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.hidden, for: .navigationBar)
            .alert(
                pendingPurchase.map { "購買「\($0.name)」？" } ?? "",
                isPresented: purchaseAlertBinding,
                presenting: pendingPurchase
            ) { item in
                Button("確認購買") { confirmPurchase(item) }
                Button("取消", role: .cancel) { pendingPurchase = nil }
            } message: { item in
                let originalPrice = item.unlock.coinPrice
                let checkoutPrice = effectiveCoinPrice(for: item) ?? originalPrice
                let remainingCoins = petService.pet.coins - checkoutPrice
                let savingsLine = originalPrice > checkoutPrice ? "\n今日優惠省下 \(originalPrice - checkoutPrice) 金幣" : ""
                Text("將花費 \(checkoutPrice) 金幣\(savingsLine)\n剩餘:\(remainingCoins) 金幣")
            }
            .overlay(alignment: .top) {
                if let feedback = purchaseFeedback {
                    feedbackBanner(feedback)
                        .transition(.move(edge: .top).combined(with: .opacity))
                }
            }
            .animation(.spring(duration: 0.3), value: purchaseFeedback)
            // R3：購買成功後的開箱動畫
            .sheet(item: $giftBoxItem) { item in
                GiftBoxOpenView(
                    itemName: item.name,
                    itemIcon: item.iconName,
                    itemTint: item.tintColor
                ) {
                    giftBoxItem = nil
                }
                .presentationDetents([.fraction(0.70)])
                .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showPremiumPaywall) {
                PremiumPaywallView()
                    .presentationDetents([.large])
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showPrivacySupport) {
                PrivacySupportView()
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
        }
    }

    // MARK: - Basket Header

    private var basketHeader: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    Circle()
                        .fill(DSColor.ribbonCream.opacity(0.45))
                        .frame(width: 48, height: 48)
                    Image(systemName: "basket.fill")
                        .font(.system(size: 25, weight: .semibold))
                        .foregroundStyle(themeService.theme.ink.opacity(0.78))
                        .rotationEffect(.degrees(-8))
                }

                Text("小提籃")
                    .font(.system(size: 34, weight: .bold, design: .rounded))
                    .foregroundStyle(themeService.theme.ink.opacity(0.78))
                    .minimumScaleFactor(0.75)
                    .lineLimit(1)
                    .accessibilityAddTraits(.isHeader)

                Spacer(minLength: 8)

                coinBadge
            }

            HStack(spacing: 8) {
                Spacer(minLength: 0)
#if DEBUG
                Button {
                    grantDebugQAAccess()
                } label: {
                    Image(systemName: "wand.and.stars")
                        .font(.system(size: 14, weight: .semibold))
                }
                .accessibilityLabel("QA 解鎖測試模式")
                .accessibilityIdentifier("qaUnlockButton")
#endif

                Button {
                    showPremiumPaywall = true
                } label: {
                    Image(systemName: "crown.fill")
                        .font(.system(size: 14, weight: .semibold))
                }
                .accessibilityLabel("Premium")
                .accessibilityIdentifier("premiumPaywallButton")

                Button {
                    restorePurchases()
                } label: {
                    if isRestoringPurchases {
                        ProgressView()
                            .controlSize(.small)
                            .frame(width: 18, height: 18)
                    } else {
                        Image(systemName: "arrow.clockwise")
                            .font(.system(size: 14, weight: .semibold))
                    }
                }
                .disabled(isRestoringPurchases)
                .accessibilityLabel("還原購買")
                .accessibilityIdentifier("restorePurchasesButton")

                Button {
                    showPrivacySupport = true
                } label: {
                    Image(systemName: "info.circle")
                        .font(.system(size: 14, weight: .semibold))
                }
                .accessibilityLabel("隱私與支援")
                .accessibilityIdentifier("privacySupportButton")
            }
            .foregroundStyle(themeService.theme.ink.opacity(0.78))
        }
    }

    private var coinBadge: some View {
        HStack(spacing: 8) {
            Image(systemName: "cup.and.saucer.fill")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(DSColor.premiumGold)
            Text(compactCoinText)
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.72)
                .fixedSize(horizontal: true, vertical: false)
                .contentTransition(.numericText())
        }
        .foregroundStyle(themeService.theme.ink.opacity(0.78))
        .padding(.horizontal, 16)
        .padding(.vertical, 9)
        .background(
            Capsule()
                .fill(DSColor.ribbonCream.opacity(0.32))
                .overlay(
                    Capsule()
                        .strokeBorder(themeService.theme.ink.opacity(0.42), lineWidth: 1.4)
                )
        )
        .accessibilityLabel("金幣 \(petService.pet.coins)")
        .fixedSize(horizontal: true, vertical: false)
    }

    private var compactCoinText: String {
        let coins = petService.pet.coins
        if coins >= 10_000 {
            return "\(coins / 1_000)K"
        }
        return "\(coins)"
    }

    private var dividerScribble: some View {
        Capsule()
            .fill(themeService.theme.ink.opacity(0.40))
            .frame(width: 160, height: 2)
            .rotationEffect(.degrees(-1.2))
            .overlay {
                Capsule()
                    .stroke(DSColor.notebookPaper.opacity(0.38), lineWidth: 1)
                    .offset(x: -8, y: -1)
            }
    }

    private var shopIntroCard: some View {
        HStack(alignment: .center, spacing: 14) {
            ZStack {
                Circle()
                    .fill(DSColor.ribbonMint.opacity(0.30))
                    .frame(width: 48, height: 48)
                Image(systemName: "pawprint.fill")
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(DSColor.ribbonBlue)
                    .rotationEffect(.degrees(-7))
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("用專注金幣迎接新夥伴")
                    .font(DSFont.title(17))
                    .foregroundStyle(themeService.theme.ink.opacity(0.82))
                Text("完成專注與待辦會累積金幣；擁有後點卡片就能切換陪伴你的角色。")
                    .font(DSFont.caption(12))
                    .foregroundStyle(themeService.theme.inkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(DSColor.notebookPaper.opacity(themeService.currentPhase == .night ? 0.88 : 0.66))
        )
        .overlay {
            JitterRoundedRectangle(cornerRadius: 18, amplitude: 1.0, seed: 806)
                .stroke(themeService.theme.ink.opacity(0.28), lineWidth: 1.2)
                .padding(1)
                .allowsHitTesting(false)
        }
    }

    // MARK: - Category Picker

    private var categoryPicker: some View {
        HStack(spacing: 14) {
            ForEach(ShopShelfCategory.visibleCases) { category in
                categoryChip(category)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func categoryChip(_ category: ShopShelfCategory) -> some View {
        let isSelected = selectedCategory == category
        return Button {
            withAnimation(.spring(duration: 0.25)) {
                selectedCategory = category
            }
        } label: {
            Text(category.displayName)
                .font(.system(size: 17, weight: .semibold, design: .rounded))
                .padding(.horizontal, 20)
                .padding(.vertical, 10)
                .foregroundStyle(isSelected ? DSColor.inkDay : DSColor.inkSecondaryDay.opacity(0.78))
            .background(
                Capsule()
                    .fill(isSelected ? DSColor.ribbonCream.opacity(0.92) : DSColor.notebookPaper.opacity(0.64))
                    .overlay(
                        Capsule()
                            .strokeBorder(DSColor.inkDay.opacity(isSelected ? 0.74 : 0.26), lineWidth: isSelected ? 1.8 : 1.2)
                    )
                    .shadow(color: DSColor.inkDay.opacity(isSelected ? 0.10 : 0), radius: 3, y: 2)
            )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(category.accessibilityIdentifier)
        .accessibilityLabel(category.displayName)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private var weeklyOfferBanner: some View {
        Button {
            if let item = featuredOfferItem,
               let shelfCategory = ShopShelfCategory.containing(item.category) {
                withAnimation(.spring(duration: 0.25)) {
                    selectedCategory = shelfCategory
                }
            }
        } label: {
            HStack(alignment: .center, spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundStyle(DSColor.premiumGold)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(featuredOffer?.badgeText ?? "本週新品")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .foregroundStyle(DSColor.warningOrange.opacity(0.95))
                            .background(DSColor.warningOrange.opacity(0.12), in: Capsule())

                        Text(featuredOffer?.discountText ?? "8 折")
                            .font(.system(size: 12, weight: .bold, design: .rounded))
                            .foregroundStyle(DSColor.inkDay.opacity(0.62))
                    }

                    Text(featuredOffer?.title ?? "今日優惠")
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                        .foregroundStyle(DSColor.inkDay.opacity(0.72))
                    Text(featuredOffer?.subtitle ?? "挑一件小物，陪今天的專注開場")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(DSColor.inkSecondaryDay.opacity(0.72))
                }

                Spacer(minLength: 6)

                if let offerPriceText {
                    Text(offerPriceText)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(DSColor.inkDay.opacity(0.70))
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(DSColor.warningOrange.opacity(0.82))
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(DSColor.ribbonCream.opacity(0.20))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(
                                DSColor.warningOrange.opacity(0.76),
                                style: StrokeStyle(lineWidth: 1.5, dash: [7, 5])
                            )
                        )
                )
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("shopWeeklyOfferBanner")
        .accessibilityLabel(featuredOfferAccessibilityText)
    }

    // MARK: - Item Grid

    private var itemGrid: some View {
        LazyVGrid(columns: gridColumns, spacing: 20) {
            ForEach(itemsForSelectedCategory) { item in
                ShopItemCard(
                    item: item,
                    isOwned: petService.owns(itemID: item.id),
                    isActivePet: item.category == .pet && petService.isActivePet(item.id),
                    coinsAvailable: petService.pet.coins,
                    streakDays: petService.pet.streakDays,
                    promotion: ShopPromotions.promotion(for: item),
                    onTap: { handleTap(item) }
                )
            }
        }
    }

    private var itemsForSelectedCategory: [ShopItem] {
        ShopCatalog.items.filter { $0.category == .pet && selectedCategory.includes($0.category) }
    }

    private var featuredOffer: ShopPromotion? {
        ShopPromotions.currentOffers.first
    }

    private var featuredOfferItem: ShopItem? {
        guard let itemID = featuredOffer?.itemID else { return nil }
        return ShopCatalog.item(for: itemID)
    }

    private var offerPriceText: String? {
        guard let item = featuredOfferItem,
              let effectivePrice = featuredOffer?.effectiveCoinPrice(for: item)
        else { return nil }
        let originalPrice = item.unlock.coinPrice
        if originalPrice == effectivePrice {
            return "\(effectivePrice)"
        }
        return "\(originalPrice) -> \(effectivePrice)"
    }

    private var featuredOfferAccessibilityText: String {
        guard let offer = featuredOffer else {
            return "本週新品與今日優惠"
        }
        return "\(offer.badgeText)，\(offer.title)，\(offer.subtitle)"
    }

    // MARK: - Actions

    private func handleTap(_ item: ShopItem) {
        // 已擁有的寵物 → 切換 active；已擁有的裝飾 → 不動作
        if petService.owns(itemID: item.id) {
            if item.category == .pet && !petService.isActivePet(item.id) {
                let result = petService.equipPet(itemID: item.id)
                if case .success(let petID) = result,
                   let equipped = ShopCatalog.item(for: petID) {
                    showFeedback(.equipped(name: equipped.name))
                }
            }
            return
        }

        switch item.unlock {
        case .coins(let price):
            let checkoutPrice = effectiveCoinPrice(for: item) ?? price
            if petService.pet.coins < checkoutPrice {
                showFeedback(.insufficient(need: checkoutPrice, have: petService.pet.coins))
                return
            }
            pendingPurchase = item

        case .milestone(let req):
            showFeedback(.locked(text: req.displayText))

        case .iap(let productID):
            attemptIAPPurchase(item: item, productID: productID)
        }
    }

    /// Stage 7：對 UnlockType.iap 商品發起 StoreKit 購買。
    ///
    /// 流程：
    /// 1. 呼叫 premiumStore.purchaseConsumable(productID:)
    /// 2. 成功 → petService.grantIAPItem(itemID:)（內部還會做 Transaction.all 雙重驗證）
    /// 3. notImplemented（Stage 7 現況：purchaseConsumable 未開放）→ 退回 iapComingSoon feedback
    /// 4. 其他錯誤 → iapFailed feedback
    ///
    /// iapInflight 追蹤用：防重複點擊；成功或失敗都會清除。
    private func attemptIAPPurchase(item: ShopItem, productID: String) {
        guard iapInflight == nil else { return }  // 已有進行中的購買
        iapInflight = item.id

        Task { @MainActor in
            defer { iapInflight = nil }
            do {
                let result = try await premiumStore.purchaseConsumable(productID: productID)
                switch result {
                case .success:
                    // purchaseConsumable 內部已 finish transaction 並 refresh entitlement。
                    // 這裡呼叫 grantIAPItem 做最終授權（含 Transaction.all 雙重驗證）。
                    let granted = await petService.grantIAPItem(itemID: item.id)
                    if granted {
                        showFeedback(.success(name: item.name, remaining: petService.pet.coins))
                    } else {
                        showFeedback(.iapFailed(message: "購買成功但授權驗證失敗，請稍後重試或聯繫支援"))
                    }
                case .userCancelled:
                    break  // 靜默取消
                case .pending:
                    showFeedback(.iapFailed(message: "購買待審核（例如家長同意），完成後會自動解鎖"))
                @unknown default:
                    break
                }
            } catch PremiumStoreError.notImplemented {
                // Stage 7 現況：catalog 本身沒 .iap 商品；此分支純為架構完整性保留
                showFeedback(.iapComingSoon)
            } catch {
                showFeedback(.iapFailed(message: error.localizedDescription))
            }
        }
    }

    private func confirmPurchase(_ item: ShopItem) {
        let result = petService.purchase(itemID: item.id, effectiveCoinPrice: effectiveCoinPrice(for: item))
        pendingPurchase = nil
        switch result {
        case .success(let remaining):
            // R3：觸發開箱動畫（寵物 tab 直接裝備，飾品才需要「拆禮物」儀式感）
            if item.category != .pet {
                giftBoxItem = item
            } else {
                showFeedback(.success(name: item.name, remaining: remaining))
            }
        case .insufficientCoins(let need, let have):
            showFeedback(.insufficient(need: need, have: have))
        case .alreadyOwned:
            showFeedback(.alreadyOwned)
        case .lockedByMilestone(let req):
            showFeedback(.locked(text: req.displayText))
        case .requiresIAP:
            showFeedback(.iapComingSoon)
        case .itemNotFound:
            break
        }
    }

    private func restorePurchases() {
        guard !isRestoringPurchases else { return }
        isRestoringPurchases = true

        Task { @MainActor in
            defer { isRestoringPurchases = false }
            do {
                try await premiumStore.restore()
                if premiumStore.entitlement.isActive {
                    showFeedback(.restoreComplete)
                } else {
                    showFeedback(.iapFailed(message: "目前沒有可還原的 Premium 訂閱"))
                }
            } catch {
                showFeedback(.iapFailed(message: error.localizedDescription))
            }
        }
    }

#if DEBUG
    private func grantDebugQAAccess() {
        petService.grantDebugQAAccess()
        premiumStore.enableDebugEntitlement()
        showFeedback(.qaUnlocked)
    }
#endif

    private func showFeedback(_ feedback: PurchaseFeedback) {
        purchaseFeedback = feedback
        Task {
            try? await Task.sleep(for: .seconds(2))
            await MainActor.run {
                if purchaseFeedback == feedback { purchaseFeedback = nil }
            }
        }
    }

    private var purchaseAlertBinding: Binding<Bool> {
        Binding(
            get: { pendingPurchase != nil },
            set: { if !$0 { pendingPurchase = nil } }
        )
    }

    private func effectiveCoinPrice(for item: ShopItem) -> Int? {
        ShopPromotions.effectiveCoinPrice(for: item)
    }

    // MARK: - Feedback Banner

    private func feedbackBanner(_ feedback: PurchaseFeedback) -> some View {
        HStack(spacing: 10) {
            Image(systemName: feedback.iconName)
                .font(.title3)
            Text(feedback.text)
                .font(.subheadline.bold())
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(feedback.tint, in: Capsule())
        .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
        .padding(.top, 8)
    }
}

// MARK: - Premium Paywall

private struct PremiumPaywallView: View {
    @Environment(PremiumStore.self) private var premiumStore
    @Environment(\.dismiss) private var dismiss

    private static let manageSubscriptionsURL = URL(string: "https://apps.apple.com/account/subscriptions")!

    @State private var purchasingProductID: String?
    @State private var isRestoring = false
    @State private var statusMessage: String?

    private var isBusy: Bool {
        purchasingProductID != nil || isRestoring
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    benefits
                    productSection
                    restoreSection
                    manageSubscriptionSection
                    finePrint
                }
                .padding(20)
            }
            .background(DSColor.paperDay.ignoresSafeArea())
            .navigationTitle("DoodleFocus Premium")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .task {
                if premiumStore.availableSubscriptions.isEmpty {
                    await premiumStore.loadProducts()
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 12) {
            ZStack {
                Circle()
                    .fill(DSColor.premiumGold.opacity(0.18))
                    .frame(width: 72, height: 72)
                Image(systemName: "crown.fill")
                    .font(.system(size: 34, weight: .semibold))
                    .foregroundStyle(DSColor.premiumGold)
            }

            VStack(alignment: .leading, spacing: 6) {
                Text("讓專注夥伴陪你撐更久")
                    .font(.title2.bold())
                    .foregroundStyle(DSColor.inkDay)
                Text("解鎖 streak 保護、Premium 專屬夥伴與後續高階陪伴功能。")
                    .font(.subheadline)
                    .foregroundStyle(DSColor.inkSecondaryDay)
            }

            if premiumStore.entitlement.isActive {
                Label(activeSubscriptionText, systemImage: "checkmark.seal.fill")
                    .font(.subheadline.bold())
                    .foregroundStyle(.green)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(.green.opacity(0.12), in: Capsule())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var benefits: some View {
        VStack(alignment: .leading, spacing: 12) {
            PremiumBenefitRow(icon: "shield.lefthalf.filled", title: "Streak Freeze", detail: "錯過一天時可保護連續專注紀錄。", tint: DSColor.ribbonBlue)
            PremiumBenefitRow(icon: "pawprint.fill", title: "專屬夥伴", detail: "保留給 Premium 的寵物與裝飾解鎖路徑。", tint: DSColor.ribbonPink)
            PremiumBenefitRow(icon: "sparkles", title: "更多陪伴感", detail: "後續高階任務、主題與復原事件優先加入。", tint: DSColor.ribbonMint)
        }
        .padding(16)
        .background(.white.opacity(0.56), in: RoundedRectangle(cornerRadius: 14))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke(DSColor.inkDay.opacity(0.10), lineWidth: 1)
        )
    }

    private var productSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("選擇方案")
                .font(.headline)
                .foregroundStyle(DSColor.inkDay)

            if premiumStore.availableSubscriptions.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Label("正在載入 App Store 商品資訊", systemImage: "hourglass")
                        .font(.subheadline)
                        .foregroundStyle(DSColor.inkSecondaryDay)
                    Button {
                        Task { await premiumStore.loadProducts() }
                    } label: {
                        Label("重新載入", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .disabled(isBusy)
                }
                .padding(16)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.white.opacity(0.50), in: RoundedRectangle(cornerRadius: 14))
            } else {
                ForEach(premiumStore.availableSubscriptions, id: \.id) { product in
                    PremiumProductRow(
                        product: product,
                        isCurrent: premiumStore.entitlement.isActive(for: product.id),
                        isPurchasing: purchasingProductID == product.id,
                        isDisabled: isBusy
                    ) {
                        purchase(product)
                    }
                    .accessibilityIdentifier("premiumProduct_\(product.id)")
                }
            }

            if let statusMessage {
                Text(statusMessage)
                    .font(.footnote)
                    .foregroundStyle(DSColor.inkSecondaryDay)
                    .accessibilityIdentifier("premiumPaywallStatusMessage")
            }
        }
    }

    private var restoreSection: some View {
        Button {
            restore()
        } label: {
            HStack {
                if isRestoring {
                    ProgressView()
                        .controlSize(.small)
                } else {
                    Image(systemName: "arrow.clockwise")
                }
                Text("還原購買")
                    .fontWeight(.semibold)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .disabled(isBusy)
        .accessibilityIdentifier("premiumPaywallRestoreButton")
        .accessibilityLabel("還原 Premium 購買")
    }

    private var manageSubscriptionSection: some View {
        Link(destination: Self.manageSubscriptionsURL) {
            HStack(spacing: 10) {
                Image(systemName: "person.crop.circle.badge.checkmark")
                    .font(.title3)
                VStack(alignment: .leading, spacing: 3) {
                    Text("管理訂閱")
                        .font(.subheadline.bold())
                    Text("開啟 Apple ID 訂閱頁面，可取消或變更 Premium 方案。")
                        .font(.caption)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 8)
                Image(systemName: "arrow.up.right")
                    .font(.caption.bold())
            }
            .foregroundStyle(DSColor.inkDay)
            .padding(14)
            .background(.white.opacity(0.52), in: RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(DSColor.inkDay.opacity(0.10), lineWidth: 1)
            )
        }
        .accessibilityIdentifier("premiumManageSubscriptionsLink")
        .accessibilityLabel("管理 Premium 訂閱")
        .accessibilityHint("開啟 Apple ID 的訂閱管理頁面")
    }

    private var finePrint: some View {
        Text("購買會透過 App Store 帳號付款並自動續訂；可隨時在 Apple ID 的訂閱管理中取消。")
            .font(.caption)
            .foregroundStyle(DSColor.inkSecondaryDay)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var activeSubscriptionText: String {
        guard let expiry = premiumStore.entitlement.expirationDate else {
            return "Premium 已啟用"
        }
        return "Premium 已啟用，訂閱至 \(expiry.formatted(date: .abbreviated, time: .omitted))"
    }

    private func purchase(_ product: Product) {
        guard !isBusy else { return }
        purchasingProductID = product.id
        statusMessage = nil

        Task { @MainActor in
            defer { purchasingProductID = nil }
            do {
                let result = try await premiumStore.purchase(product)
                switch result {
                case .success:
                    statusMessage = "Premium 已啟用。"
                case .userCancelled:
                    statusMessage = nil
                case .pending:
                    statusMessage = "購買正在等待核准（Ask to Buy）。核准完成後會自動啟用 Premium。"
                @unknown default:
                    statusMessage = "購買狀態已更新，請稍後確認。"
                }
            } catch {
                statusMessage = userFacingStoreKitError(error)
            }
        }
    }

    private func restore() {
        guard !isBusy else { return }
        if ProcessInfo.processInfo.arguments.contains("-ui-testing") {
            statusMessage = "UI 測試還原購買入口可用。"
            return
        }
        isRestoring = true
        statusMessage = nil

        Task { @MainActor in
            defer { isRestoring = false }
            do {
                try await premiumStore.restore()
                statusMessage = premiumStore.entitlement.isActive ? "購買已還原。" : "目前沒有可還原的 Premium 訂閱。"
            } catch {
                statusMessage = userFacingStoreKitError(error)
            }
        }
    }

    private func userFacingStoreKitError(_ error: Error) -> String {
        let message = error.localizedDescription
        if message.isEmpty {
            return "無法連接 App Store，請確認網路後再試一次。"
        }
        return message
    }
}

// MARK: - Privacy and Support

private struct PrivacySupportView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                // 透過 MarkdownUI（SPM 套件）渲染隱私 / 支援說明，
                // 內容與 App Store 隱私・支援草稿同源，方便單一處維護。
                Markdown(Self.privacySupportMarkdown)
                    .markdownTheme(.doodleFocus)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
            }
            .background(DSColor.paperDay.ignoresSafeArea())
            .navigationTitle("隱私與支援")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .accessibilityIdentifier("privacySupportSheet")
    }

    /// 隱私 / 購買 / 支援說明（Markdown 原始字串）。
    private static let privacySupportMarkdown = """
    ## 🙌 隱私政策

    DoodleFocus 的**任務、專注紀錄、寵物狀態與商店狀態**都儲存在裝置本機。App 不建立帳號、不上傳個人資料、不使用第三方追蹤，也不販售資料。

    ## 🛒 購買與訂閱

    Premium 透過 App Store 付款。你可以：

    - 在 Premium 頁面**還原購買**
    - 用**管理訂閱**開啟 Apple ID 訂閱管理頁面

    ## 🛟 支援

    若專注計時、通知、購買或還原購買遇到問題，請在 App Store 支援頁提供下列資訊：

    1. 裝置型號
    2. iOS 版本
    3. DoodleFocus 版本
    4. 重現步驟

    > 我們會盡快回覆，謝謝你幫忙讓 DoodleFocus 變得更好。
    """
}

private extension MarkdownUI.Theme {
    /// 對齊 DoodleFocus 手繪紙感風格的 Markdown 主題。
    static let doodleFocus = MarkdownUI.Theme()
        .text {
            ForegroundColor(DSColor.inkSecondaryDay)
            FontSize(16)
        }
        .heading2 { configuration in
            configuration.label
                .markdownMargin(top: 18, bottom: 8)
                .markdownTextStyle {
                    FontWeight(.bold)
                    FontSize(20)
                    ForegroundColor(DSColor.inkDay)
                }
        }
        .blockquote { configuration in
            configuration.label
                .padding(12)
                .markdownTextStyle { ForegroundColor(DSColor.inkSecondaryDay) }
                .background(.white.opacity(0.52), in: RoundedRectangle(cornerRadius: 14))
                .overlay(
                    RoundedRectangle(cornerRadius: 14)
                        .stroke(DSColor.inkDay.opacity(0.10), lineWidth: 1)
                )
        }
}

private struct PremiumBenefitRow: View {
    let icon: String
    let title: String
    let detail: String
    let tint: Color

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .background(tint.opacity(0.14), in: Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.bold())
                    .foregroundStyle(DSColor.inkDay)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(DSColor.inkSecondaryDay)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

private struct PremiumProductRow: View {
    let product: Product
    let isCurrent: Bool
    let isPurchasing: Bool
    let isDisabled: Bool
    let onPurchase: () -> Void

    private var isAnnual: Bool {
        product.id == PremiumProduct.annual
    }

    var body: some View {
        Button(action: onPurchase) {
            HStack(spacing: 14) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        Text(product.displayName)
                            .font(.headline)
                            .foregroundStyle(DSColor.inkDay)
                        if isAnnual {
                            Text("推薦")
                                .font(.caption2.bold())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(DSColor.premiumGold, in: Capsule())
                        }
                    }

                    Text(product.description)
                        .font(.caption)
                        .foregroundStyle(DSColor.inkSecondaryDay)
                        .lineLimit(2)
                }

                Spacer(minLength: 8)

                if isPurchasing {
                    ProgressView()
                        .controlSize(.small)
                } else if isCurrent {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.title3)
                        .foregroundStyle(.green)
                } else {
                    Text(product.displayPrice)
                        .font(.subheadline.bold())
                        .foregroundStyle(DSColor.inkDay)
                }
            }
            .padding(16)
            .background(.white.opacity(isCurrent ? 0.72 : 0.54), in: RoundedRectangle(cornerRadius: 14))
            .overlay(
                RoundedRectangle(cornerRadius: 14)
                    .stroke(isCurrent ? Color.green.opacity(0.45) : DSColor.inkDay.opacity(0.10), lineWidth: 1)
            )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled || isCurrent)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: Text {
        if isCurrent {
            return Text("\(product.displayName)，目前方案")
        }
        return Text("\(product.displayName)，\(product.displayPrice)")
    }
}

// MARK: - Feedback Types

private enum PurchaseFeedback: Equatable {
    case success(name: String, remaining: Int)
    case equipped(name: String)
    case insufficient(need: Int, have: Int)
    case alreadyOwned
    case locked(text: String)
    case iapComingSoon
    case restoreComplete
    case qaUnlocked
    /// Stage 7：IAP 購買流程失敗（Pending 待審、驗證失敗、StoreKit 錯誤）
    case iapFailed(message: String)

    var text: String {
        switch self {
        case .success(let name, let remaining):
            return "購買成功:\(name)（剩 \(remaining)）"
        case .equipped(let name):
            return "切換夥伴:\(name)"
        case .insufficient(let need, let have):
            return "金幣不足:需 \(need)，現有 \(have)"
        case .alreadyOwned:
            return "你已經擁有這個道具了"
        case .locked(let text):
            return "尚未達成:\(text)"
        case .iapComingSoon:
            return "敬請期待!即將開放"
        case .restoreComplete:
            return "購買已還原"
        case .qaUnlocked:
            return "QA 測試模式已啟用"
        case .iapFailed(let message):
            return message
        }
    }

    var iconName: String {
        switch self {
        case .success:       return "checkmark.seal.fill"
        case .equipped:      return "pawprint.fill"
        case .insufficient:  return "exclamationmark.circle.fill"
        case .alreadyOwned:  return "info.circle.fill"
        case .locked:        return "lock.fill"
        case .iapComingSoon: return "sparkles"
        case .restoreComplete: return "arrow.clockwise.circle.fill"
        case .qaUnlocked:      return "wand.and.stars"
        case .iapFailed:     return "exclamationmark.triangle.fill"
        }
    }

    var tint: Color {
        switch self {
        case .success:       return .green
        case .equipped:      return .pink
        case .insufficient:  return .orange
        case .alreadyOwned:  return .blue
        case .locked:        return .gray
        case .iapComingSoon: return .purple
        case .restoreComplete: return .green
        case .qaUnlocked:      return .purple
        case .iapFailed:     return .red
        }
    }
}

// MARK: - Item Card

private struct ShopItemCard: View {
    let item: ShopItem
    let isOwned: Bool
    let isActivePet: Bool
    let coinsAvailable: Int
    let streakDays: Int
    let promotion: ShopPromotion?
    let onTap: () -> Void

    private var effectiveCoinPrice: Int? {
        promotion?.effectiveCoinPrice(for: item)
    }

    private var canAfford: Bool {
        if case .coins(let price) = item.unlock {
            return coinsAvailable >= (effectiveCoinPrice ?? price)
        }
        return false
    }

    /// 商品是否「無法點擊購買」（裝備切換不算 disabled，所以 active pet 以外的已擁有寵物仍可點）
    private var isTapDisabled: Bool {
        if isOwned {
            // 已擁有的寵物可切換成 active；裝飾品已擁有則不可再動作
            return item.category != .pet || isActivePet
        }
        switch item.unlock {
        case .coins:     return !canAfford
        case .milestone: return false   // 可點，點擊後會顯示解鎖條件 toast
        case .iap:       return false   // 可點，顯示 coming soon
        }
    }

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 12) {
                ZStack(alignment: .topLeading) {
                    iconView
                    if let promotion {
                        Text(promotion.badgeText)
                            .font(.system(size: 11, weight: .bold, design: .rounded))
                            .foregroundStyle(DSColor.warningOrange.opacity(0.95))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 5)
                            .background(DSColor.ribbonCream.opacity(0.86), in: Capsule())
                            .overlay(
                                Capsule()
                                    .strokeBorder(DSColor.warningOrange.opacity(0.46), lineWidth: 1)
                            )
                            .padding(8)
                    }
                }

                Text(item.name)
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundStyle(DSColor.inkDay.opacity(0.86))
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)

                HStack(alignment: .center, spacing: 8) {
                    priceView
                    Spacer(minLength: 4)
                    statusBadge
                }
            }
            .frame(maxWidth: .infinity)
            .padding(10)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(DSColor.notebookPaper.opacity(0.90))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(DSColor.inkDay.opacity(0.60), lineWidth: isActivePet ? 2.2 : 1.6)
                    )
            )
            .overlay {
                JitterRoundedRectangle(cornerRadius: 20, amplitude: 1.2, seed: UInt64(abs(item.id.hashValue)))
                    .stroke(DSColor.inkDay.opacity(0.46), lineWidth: 1.1)
                    .padding(3)
                    .allowsHitTesting(false)
            }
            .opacity(isTapDisabled && !isOwned ? 0.62 : 1.0)
        }
        .buttonStyle(.plain)
        .disabled(isTapDisabled)
        .accessibilityIdentifier("shopItem.\(item.id)")
        .accessibilityLabel(accessibilityText)
    }

    private var iconView: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(item.tintColor.opacity(isOwned ? 0.12 : 0.22))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .stroke(DSColor.inkDay.opacity(0.14), lineWidth: 1.2)
                )
                .frame(height: 118)

            if item.category == .pet {
                ShopPetPreview(item: item)
                    .frame(width: 112, height: 112)
                    .opacity(isOwned ? 0.72 : 1.0)
            } else {
                Image(systemName: item.iconName)
                    .font(.system(size: 54, weight: .regular))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(item.tintColor.opacity(isOwned ? 0.62 : 0.92))
            }

            if isLockedByMilestone && !isOwned {
                Image(systemName: "lock.fill")
                    .font(.caption.bold())
                    .foregroundStyle(.white)
                    .padding(5)
                    .background(Circle().fill(DSColor.inkDay.opacity(0.55)))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    .padding(10)
            }
        }
    }

    @ViewBuilder
    private var priceView: some View {
        switch item.unlock {
        case .coins(let price):
            HStack(spacing: 5) {
                Image(systemName: "cup.and.saucer.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(DSColor.premiumGold)
                if let effectiveCoinPrice, effectiveCoinPrice < price {
                    HStack(spacing: 4) {
                        Text("\(price)")
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .strikethrough(true, color: DSColor.inkSecondaryDay.opacity(0.55))
                            .foregroundStyle(DSColor.inkSecondaryDay.opacity(0.48))
                        Text("\(effectiveCoinPrice)")
                            .font(.system(size: 14, weight: .bold, design: .rounded))
                            .foregroundStyle(canAfford || isOwned ? DSColor.warningOrange.opacity(0.86) : DSColor.inkSecondaryDay.opacity(0.50))
                    }
                    .monospacedDigit()
                } else {
                    Text(price == 0 ? "免費" : "\(price)")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(canAfford || isOwned ? DSColor.inkDay.opacity(0.66) : DSColor.inkSecondaryDay.opacity(0.50))
                }
            }

        case .milestone(let req):
            Label(shortMilestoneText(req), systemImage: "lock.fill")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(DSColor.inkSecondaryDay.opacity(0.62))

        case .iap:
            Label("Premium", systemImage: "sparkles")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(DSColor.premiumGold)
        }
    }

    private var isLockedByMilestone: Bool {
        if case .milestone = item.unlock { return true }
        return false
    }

    // MARK: - 下緣徽章：依擁有狀態 / unlock 類型分支

    @ViewBuilder
    private var statusBadge: some View {
        if isActivePet {
            badgeCapsule(
                text: "使用中",
                fg: DSColor.notebookPaper,
                bg: DSColor.inkDay.opacity(0.76),
                stroke: DSColor.inkDay.opacity(0.76)
            )
        } else if isOwned {
            if item.category == .pet {
                badgeCapsule(
                    text: "裝備",
                    fg: DSColor.inkDay.opacity(0.72),
                    bg: DSColor.ribbonCream.opacity(0.62),
                    stroke: DSColor.inkDay.opacity(0.42)
                )
            } else {
                badgeCapsule(
                    text: "已擁有",
                    fg: DSColor.inkSecondaryDay.opacity(0.76),
                    bg: DSColor.notebookPaper.opacity(0.70),
                    stroke: DSColor.inkSecondaryDay.opacity(0.28)
                )
            }
        } else {
            switch item.unlock {
            case .coins:
                badgeCapsule(
                    text: "入手",
                    fg: DSColor.inkDay.opacity(canAfford ? 0.78 : 0.42),
                    bg: DSColor.ribbonCream.opacity(canAfford ? 0.78 : 0.36),
                    stroke: DSColor.inkDay.opacity(canAfford ? 0.52 : 0.20)
                )
            case .milestone:
                badgeCapsule(
                    text: "未解鎖",
                    fg: DSColor.inkSecondaryDay.opacity(0.70),
                    bg: DSColor.notebookPaper.opacity(0.62),
                    stroke: DSColor.inkSecondaryDay.opacity(0.26)
                )
            case .iap:
                badgeCapsule(
                    text: "敬請期待",
                    fg: DSColor.premiumGold,
                    bg: DSColor.premiumGold.opacity(0.12),
                    stroke: DSColor.premiumGold.opacity(0.35)
                )
            }
        }
    }

    private func shortMilestoneText(_ req: MilestoneRequirement) -> String {
        switch req {
        case .streakDays(let n): return "\(streakDays)/\(n) 天"
        }
    }

    private func badgeCapsule(
        text: String,
        fg: Color,
        bg: Color,
        stroke: Color
    ) -> some View {
        Text(text)
            .font(.system(size: 13, weight: .bold, design: .rounded))
            .foregroundStyle(fg)
            .padding(.horizontal, 12)
            .padding(.vertical, 6)
            .background(
                Capsule()
                    .fill(bg)
                    .overlay(Capsule().strokeBorder(stroke, lineWidth: 1.1))
            )
    }

    private var accessibilityText: Text {
        if isActivePet {
            return Text("\(item.name)，使用中")
        }
        if isOwned {
            return Text(item.category == .pet ? "\(item.name)，點擊裝備" : "\(item.name)，已擁有")
        }
        switch item.unlock {
        case .coins(let p):
            if let effectiveCoinPrice, effectiveCoinPrice < p {
                return Text("\(item.name)，今日優惠，原價 \(p) 金幣，優惠價 \(effectiveCoinPrice) 金幣")
            }
            return Text("\(item.name)，\(p) 金幣")
        case .milestone(let r): return Text("\(item.name)，\(r.displayText)")
        case .iap:            return Text("\(item.name)，敬請期待")
        }
    }
}

private struct ShopPetPreview: View {
    let item: ShopItem

    var body: some View {
        if let image = previewImage {
            Image(uiImage: image)
                .resizable()
                .interpolation(.medium)
                .scaledToFit()
                .padding(item.id == "pet_bear" ? 0 : 8)
        } else {
            Image(systemName: item.iconName)
                .font(.system(size: 54, weight: .regular))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(item.tintColor.opacity(0.92))
        }
    }

    private var previewImage: UIImage? {
        if let definition = PetAtlasDefinition.definition(for: item.id),
           let idle = definition.states["idle"] {
            return SpriteImageCache.shared.atlasFrame(
                imageName: definition.imageName,
                row: idle.row,
                column: 0,
                columns: definition.columns,
                rows: definition.rows
            )
        }

        let species = item.id.hasPrefix("pet_") ? String(item.id.dropFirst(4)) : item.id
        return SpriteImageCache.shared.image(named: "\(species)_idle_default_01")
            ?? SpriteImageCache.shared.image(named: "\(species)_idle_happy_01")
            ?? SpriteImageCache.shared.image(named: "\(species)_idle_sad_01")
    }
}

// MARK: - Preview

#if DEBUG
#Preview {
    ShopView()
}
#endif
