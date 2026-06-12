//
//  PetAnimationView.swift
//  DoodleFocus
//
//  Stage 8：PNG 精靈渲染（R5）。
//
//  R5 規格改為「表情烘焙進 body sprite」：
//    1. Body — {species}_{state}_{activity}_{frame}.png
//
//  新 hatch-pet 寵物可改走 8x9 atlas，支援每個狀態不同幀數。
//  舊 R5 動畫：優先循環播放 4 幀；若只有 2 幀資產則回退為 01 ↔ 02。
//  Fallback：找不到對應精靈時回退 SF Symbol placeholder。
//

import SwiftUI

struct PetAnimationView: View {

    let item: ShopItem?
    let mood: PetStatus.MoodState
    let isWorking: Bool
    /// 目前專注任務的活動類型；預設 .generic（兼容舊呼叫端）
    var workActivity: PetActivity = .generic
    /// 目前裝備中的飾品 ID 清單；預設空陣列（兼容舊呼叫端）
    var equippedItemIDs: [String] = []

    @State private var coordinator = PetAnimationCoordinator()
    @State private var loopStartedAt = Date()
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    // MARK: - Body

    var body: some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 3600 : 1.0 / 24.0)) { timeline in
            renderedFrame(at: timeline.date)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityLabel)
        .onAppear {
            prepareLoop()
        }
        .onChange(of: animationContextKey()) { _, _ in
            prepareLoop()
        }
        .onDisappear {
            coordinator.teardown()
        }
    }

    private func renderedFrame(at date: Date) -> some View {
        let frame = currentFrame(at: date)
        return spriteContent(frame: frame, date: date)
            .id(animationSegmentKey())
            .transition(.opacity.combined(with: .scale(scale: 0.985)))
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.16), value: animationSegmentKey())
    }

    // MARK: - Sprite rendering

    // MARK: - Sprite size
    /// 渲染尺寸。所有 PNG 的原始畫布皆為 400×400，顯示時等比縮放至此。
    private let spriteSize: CGFloat = 200

    @ViewBuilder
    private func spriteContent(frame: Int, date: Date) -> some View {
        if let atlasDefinition = resolveAtlasDefinition(),
           let atlasState = resolveAtlasState(in: atlasDefinition),
           let atlasImage = loadAtlasFrame(definition: atlasDefinition, state: atlasState, frame: frame) {
            ZStack {
                Image(uiImage: atlasImage)
                    .resizable()
                    .interpolation(.medium)
                    .frame(width: spriteSize, height: spriteSize)

                ForEach(resolveAccImageNames(), id: \.self) { accName in
                    if let accImage = loadSprite(accName) {
                        Image(uiImage: accImage)
                            .resizable()
                            .interpolation(.medium)
                            .frame(width: spriteSize, height: spriteSize)
                            .scaleEffect(accessoryPlacement(for: accName).scale)
                            .offset(accessoryPlacement(for: accName).offset)
                    }
                }
            }
            .frame(width: spriteSize, height: spriteSize)
            .modifier(PetMotionModifier(profile: motionProfile(), elapsed: elapsedTime(at: date), reduceMotion: reduceMotion))
        } else if let bodyImage = loadSprite(resolveBodyName(frame: frame)) {
            ZStack {
                // 底層：寵物 body sprite
                Image(uiImage: bodyImage)
                    .resizable()
                    .interpolation(.medium)
                    .frame(width: spriteSize, height: spriteSize)

                // 飾品疊加層：依序渲染已裝備的 acc_*.png
                ForEach(resolveAccImageNames(), id: \.self) { accName in
                    if let accImage = loadSprite(accName) {
                        Image(uiImage: accImage)
                            .resizable()
                            .interpolation(.medium)
                            .frame(width: spriteSize, height: spriteSize)
                            .scaleEffect(accessoryPlacement(for: accName).scale)
                            .offset(accessoryPlacement(for: accName).offset)
                    }
                }
            }
            .frame(width: spriteSize, height: spriteSize)
            .modifier(PetMotionModifier(profile: motionProfile(), elapsed: elapsedTime(at: date), reduceMotion: reduceMotion))
        } else {
            // Fallback：找不到精靈時顯示 SF Symbol
            placeholderContent
        }
    }

    // MARK: - Accessory image name resolution

    /// 將 equippedItemIDs 映射到 Sprites/ 資料夾中的 acc_*.png 檔名（不含副檔名）。
    /// 依 itemID 順序回傳，保留裝備疊加的 z-order；food_* / deco_* 無對應 PNG，自動略過。
    private func resolveAccImageNames() -> [String] {
        equippedItemIDs.compactMap { Self.accImageName(for: $0) }
    }

    /// Shop itemID → acc_*.png 檔名對應表（與 PROGRESS_AND_HANDOFF.md R6 段落一致）。
    private static func accImageName(for itemID: String) -> String? {
        switch itemID {
        case "hat_crown":      return "acc_head_crown"
        case "hat_graduation": return "acc_head_graduation"
        case "hat_party":      return "acc_head_party"
        case "acc_glasses":    return "acc_eye_glasses"
        case "acc_bowtie":     return "acc_neck_bowtie"
        case "acc_headphones": return "acc_ear_headphones"
        default:               return nil   // food_* / deco_* 用 SF Symbol 呈現，不疊加
        }
    }

    private struct AccessoryPlacement {
        let scale: CGFloat
        let offset: CGSize
    }

    private func accessoryPlacement(for imageName: String) -> AccessoryPlacement {
        guard resolveAtlasDefinition() != nil else {
            return AccessoryPlacement(scale: 1.0, offset: .zero)
        }

        switch imageName {
        case "acc_head_crown":
            return AccessoryPlacement(scale: 0.84, offset: CGSize(width: 0, height: 16))
        case "acc_head_graduation":
            return AccessoryPlacement(scale: 0.86, offset: CGSize(width: 0, height: 18))
        case "acc_head_party":
            return AccessoryPlacement(scale: 0.84, offset: CGSize(width: 0, height: 18))
        case "acc_eye_glasses":
            return AccessoryPlacement(scale: 0.90, offset: CGSize(width: 0, height: 30))
        case "acc_neck_bowtie":
            return AccessoryPlacement(scale: 0.88, offset: CGSize(width: 0, height: 36))
        case "acc_ear_headphones":
            return AccessoryPlacement(scale: 0.88, offset: CGSize(width: 0, height: 18))
        default:
            return AccessoryPlacement(scale: 1.0, offset: .zero)
        }
    }

    /// 從 Sprites 資料夾載入 PNG；優先查子目錄，再試 Asset Catalog。
    private func loadSprite(_ name: String) -> UIImage? {
        SpriteImageCache.shared.image(named: name)
    }

    private func loadAtlasFrame(
        definition: PetAtlasDefinition,
        state: PetAtlasDefinition.State,
        frame: Int
    ) -> UIImage? {
        SpriteImageCache.shared.atlasFrame(
            imageName: definition.imageName,
            row: state.row,
            column: max(0, min(frame, state.frameCount) - 1),
            columns: definition.columns,
            rows: definition.rows
        )
    }

    // MARK: - Name resolution

    /// 解析 body 精靈檔名（不含副檔名）
    /// 從 item.id 取出物種名稱（去掉 "pet_" 前綴）
    private func resolveSpecies() -> String {
        guard let id = item?.id, id.hasPrefix("pet_") else { return "bear" }
        return String(id.dropFirst(4))   // "pet_bear" → "bear"
    }

    private func resolveAtlasDefinition() -> PetAtlasDefinition? {
        PetAtlasDefinition.definition(for: item?.id ?? "pet_bear")
    }

    private func resolveAtlasStateName() -> String {
        if isWorking {
            switch workActivity {
            case .study:    return "review"
            case .work:     return "running"
            case .life:     return "jumping"
            case .exercise: return "running-right"
            case .generic:  return "waiting"
            }
        }

        switch mood {
        case .happy, .normal:           return "idle"
        case .sad, .disappointed:       return "failed"
        }
    }

    private func resolveAtlasState(in definition: PetAtlasDefinition) -> PetAtlasDefinition.State? {
        definition.states[resolveAtlasStateName()]
    }

    /// 待機動作段（mood → idle sub-state）
    private func resolveIdleState() -> String {
        switch mood {
        case .happy:                    return "happy"
        case .normal:                   return "default"
        case .sad, .disappointed:       return "sad"
        }
    }

    /// 工作活動段；bear 支援全部 4 種，其他物種只有 generic / study / work
    private func resolveActivitySegment(species: String) -> String {
        switch workActivity {
        case .study:    return "study"
        case .work:     return "work"
        case .life:     return species == "bear" ? "life"     : "generic"
        case .exercise: return species == "bear" ? "exercise" : "generic"
        case .generic:  return "generic"
        }
    }

    // MARK: - Animation timing

    private func preloadCurrentLoop() {
        if let definition = resolveAtlasDefinition(),
           let state = resolveAtlasState(in: definition) {
            for column in 0..<state.frameCount {
                _ = SpriteImageCache.shared.atlasFrame(
                    imageName: definition.imageName,
                    row: state.row,
                    column: column,
                    columns: definition.columns,
                    rows: definition.rows
                )
            }
            return
        }

        let maxFrame = max(availableFrameCount(), 1)
        let names = (1...maxFrame).map { resolveBodyName(frame: $0) } + resolveAccImageNames()
        SpriteImageCache.shared.preload(names: names)
    }

    private func availableFrameCount() -> Int {
        if let definition = resolveAtlasDefinition(),
           let state = resolveAtlasState(in: definition) {
            return state.frameCount
        }

        if spriteExists(resolveBodyName(frame: 4)) {
            return 4
        }
        if spriteExists(resolveBodyName(frame: 2)) {
            return 2
        }
        return 1
    }

    private func frameInterval(for frameCount: Int) -> TimeInterval {
        if let definition = resolveAtlasDefinition(),
           let state = resolveAtlasState(in: definition) {
            return state.frameInterval
        }

        if isWorking {
            return frameCount >= 4 ? 0.35 : 0.7
        }
        return frameCount >= 4 ? 0.45 : 0.9
    }

    private func currentFrame(at date: Date) -> Int {
        let frameCount = max(availableFrameCount(), 1)
        guard frameCount > 1, !reduceMotion else { return 1 }

        let elapsed = max(0, date.timeIntervalSince(loopStartedAt))
        let interval = frameInterval(for: frameCount)
        return Int(elapsed / interval).positiveModulo(frameCount) + 1
    }

    private func elapsedTime(at date: Date) -> TimeInterval {
        max(0, date.timeIntervalSince(loopStartedAt))
    }

    private func resetLoop() {
        loopStartedAt = Date()
    }

    private func prepareLoop() {
        coordinator.bind(item: item, mood: mood, isWorking: isWorking)
        preloadCurrentLoop()
        resetLoop()
    }

    private func motionProfile() -> PetMotionModifier.Profile {
        if isWorking {
            switch resolveAtlasStateName() {
            case "review": return .review
            case "running", "running-right", "running-left": return .working
            case "jumping": return .jumping
            default: return .waiting
            }
        }

        switch mood {
        case .happy: return .happyIdle
        case .normal: return .calmIdle
        case .sad, .disappointed: return .sad
        }
    }

    private var accessibilityLabel: String {
        let petName = item?.name ?? "專注夥伴"
        if isWorking {
            return "\(petName)正在\(workActivity.accessibilityName)專注"
        }
        return "\(petName)，心情\(mood.description)"
    }

    private func spriteExists(_ name: String) -> Bool {
        SpriteImageCache.shared.spriteExists(named: name)
    }

    private func resolveBodyName(frame: Int) -> String {
        let species = resolveSpecies()
        let frameName = String(format: "%02d", frame)

        if isWorking {
            let activity = resolveActivitySegment(species: species)
            return "\(species)_work_\(activity)_\(frameName)"
        } else {
            let idleState = resolveIdleState()
            return "\(species)_idle_\(idleState)_\(frameName)"
        }
    }

    private func animationSegmentKey() -> String {
        let species = resolveSpecies()
        if resolveAtlasDefinition() != nil {
            return "\(species)_atlas_\(resolveAtlasStateName())"
        }
        if isWorking {
            return "\(species)_work_\(resolveActivitySegment(species: species))"
        }
        return "\(species)_idle_\(resolveIdleState())"
    }

    private func animationContextKey() -> String {
        let moodKey = switch mood {
        case .happy: "happy"
        case .normal: "normal"
        case .sad: "sad"
        case .disappointed: "disappointed"
        }
        return "\(item?.id ?? "pet_bear")|\(moodKey)|\(isWorking)|\(workActivity.rawValue)|\(equippedItemIDs.sorted().joined(separator: ","))"
    }

    // MARK: - SF Symbol fallback

    @ViewBuilder
    private var placeholderContent: some View {
        ZStack {
            Circle()
                .fill((isWorking ? Color.orange : moodColor).opacity(0.15))
                .frame(width: 180, height: 180)

            Image(systemName: isWorking ? "figure.run" : mood.systemImage)
                .font(.system(size: 80))
                .foregroundStyle(isWorking ? Color.orange : moodColor)
                .symbolEffect(.bounce.byLayer, options: .repeating, value: isWorking)
        }
    }

    private var moodColor: Color {
        switch mood {
        case .happy:        .yellow
        case .normal:       .green
        case .sad:          .blue
        case .disappointed: .gray
        }
    }
}

private struct PetMotionModifier: ViewModifier {
    enum Profile {
        case calmIdle
        case happyIdle
        case waiting
        case review
        case working
        case jumping
        case sad
    }

    let profile: Profile
    let elapsed: TimeInterval
    let reduceMotion: Bool

    func body(content: Content) -> some View {
        content
            .scaleEffect(scale, anchor: .bottom)
            .rotationEffect(.degrees(rotation))
            .offset(x: xOffset, y: yOffset)
    }

    private var scale: CGSize {
        guard !reduceMotion else { return CGSize(width: 1, height: 1) }
        let breath = sin(elapsed * .pi * 2 / period)
        switch profile {
        case .calmIdle:
            return CGSize(width: 1 + breath * 0.010, height: 1 - breath * 0.008)
        case .happyIdle:
            return CGSize(width: 1 + breath * 0.014, height: 1 - breath * 0.010)
        case .waiting:
            return CGSize(width: 1 + breath * 0.008, height: 1 - breath * 0.006)
        case .review:
            return CGSize(width: 1.012, height: 0.994)
        case .working:
            return CGSize(width: 1 + breath * 0.006, height: 1 - breath * 0.004)
        case .jumping:
            return CGSize(width: 1 - max(0, breath) * 0.008, height: 1 + max(0, breath) * 0.010)
        case .sad:
            return CGSize(width: 1.004, height: 0.988)
        }
    }

    private var yOffset: CGFloat {
        guard !reduceMotion else { return 0 }
        let wave = sin(elapsed * .pi * 2 / period)
        switch profile {
        case .calmIdle: return wave * 2.0
        case .happyIdle: return wave * 3.0
        case .waiting: return wave * 1.5
        case .review: return 4 + wave * 1.0
        case .working: return wave * 2.4
        case .jumping: return -abs(wave) * 6
        case .sad: return 6 + wave * 0.8
        }
    }

    private var xOffset: CGFloat {
        guard !reduceMotion else { return 0 }
        switch profile {
        case .working:
            return sin(elapsed * .pi * 2 / 0.88) * 1.6
        default:
            return 0
        }
    }

    private var rotation: Double {
        guard !reduceMotion else { return 0 }
        switch profile {
        case .happyIdle:
            return sin(elapsed * .pi * 2 / 1.6) * 1.2
        case .review:
            return -1.0 + sin(elapsed * .pi * 2 / 2.4) * 0.45
        case .working:
            return sin(elapsed * .pi * 2 / 0.9) * 0.7
        case .sad:
            return sin(elapsed * .pi * 2 / 3.4) * 0.35
        default:
            return 0
        }
    }

    private var period: TimeInterval {
        switch profile {
        case .calmIdle: return 2.8
        case .happyIdle: return 1.9
        case .waiting: return 3.2
        case .review: return 2.4
        case .working: return 1.0
        case .jumping: return 1.1
        case .sad: return 3.6
        }
    }
}

private extension Int {
    func positiveModulo(_ divisor: Int) -> Int {
        guard divisor > 0 else { return 0 }
        let remainder = self % divisor
        return remainder >= 0 ? remainder : remainder + divisor
    }
}

// MARK: - Previews

#Preview("Idle - Happy (Bear)") {
    PetAnimationView(
        item: ShopItem(
            id: "pet_bear", name: "小熊", itemDescription: "活潑的小熊夥伴",
            iconName: "pawprint.circle.fill", tint: .brown,
            category: .pet, unlock: .coins(price: 0)
        ),
        mood: .happy, isWorking: false
    )
}

#Preview("Working - Study (Bear)") {
    PetAnimationView(
        item: ShopItem(
            id: "pet_bear", name: "小熊", itemDescription: "活潑的小熊夥伴",
            iconName: "pawprint.circle.fill", tint: .brown,
            category: .pet, unlock: .coins(price: 0)
        ),
        mood: .normal, isWorking: true, workActivity: .study
    )
}

#Preview("Idle - Sad (Fox)") {
    PetAnimationView(
        item: ShopItem(
            id: "pet_fox", name: "小狐", itemDescription: "靈活的小狐夥伴",
            iconName: "flame.fill", tint: .orange,
            category: .pet, unlock: .coins(price: 800)
        ),
        mood: .sad, isWorking: false
    )
}

#Preview("Idle - Happy (Rabbit)") {
    PetAnimationView(
        item: ShopItem(
            id: "pet_rabbit", name: "小兔", itemDescription: "活潑的小兔夥伴",
            iconName: "hare.fill", tint: .pink,
            category: .pet, unlock: .coins(price: 500)
        ),
        mood: .happy, isWorking: false
    )
}

#Preview("Idle - Sad (Rabbit)") {
    PetAnimationView(
        item: ShopItem(
            id: "pet_rabbit", name: "小兔", itemDescription: "活潑的小兔夥伴",
            iconName: "hare.fill", tint: .pink,
            category: .pet, unlock: .coins(price: 500)
        ),
        mood: .sad, isWorking: false
    )
}

#Preview("Working - Study (Rabbit)") {
    PetAnimationView(
        item: ShopItem(
            id: "pet_rabbit", name: "小兔", itemDescription: "活潑的小兔夥伴",
            iconName: "hare.fill", tint: .pink,
            category: .pet, unlock: .coins(price: 500)
        ),
        mood: .normal, isWorking: true, workActivity: .study
    )
}

#Preview("Working - Work (Rabbit)") {
    PetAnimationView(
        item: ShopItem(
            id: "pet_rabbit", name: "小兔", itemDescription: "活潑的小兔夥伴",
            iconName: "hare.fill", tint: .pink,
            category: .pet, unlock: .coins(price: 500)
        ),
        mood: .normal, isWorking: true, workActivity: .work
    )
}

// MARK: - 飾品疊加驗證

#Preview("Accessory - Crown + Glasses (Bear)") {
    PetAnimationView(
        item: ShopItem(
            id: "pet_bear", name: "小熊", itemDescription: "活潑的小熊夥伴",
            iconName: "pawprint.circle.fill", tint: .brown,
            category: .pet, unlock: .coins(price: 0)
        ),
        mood: .happy, isWorking: false,
        equippedItemIDs: ["hat_crown", "acc_glasses"]
    )
}

#Preview("Accessory - Graduation + Bowtie (Cat)") {
    PetAnimationView(
        item: ShopItem(
            id: "pet_cat", name: "貓咪", itemDescription: "慵懶的貓咪夥伴",
            iconName: "cat.fill", tint: .gray,
            category: .pet, unlock: .coins(price: 400)
        ),
        mood: .normal, isWorking: true, workActivity: .study,
        equippedItemIDs: ["hat_graduation", "acc_bowtie"]
    )
}

#Preview("Accessory - Headphones + Party (Fox)") {
    PetAnimationView(
        item: ShopItem(
            id: "pet_fox", name: "小狐", itemDescription: "靈活的小狐夥伴",
            iconName: "flame.fill", tint: .orange,
            category: .pet, unlock: .coins(price: 800)
        ),
        mood: .happy, isWorking: false,
        equippedItemIDs: ["acc_headphones", "hat_party"]
    )
}
