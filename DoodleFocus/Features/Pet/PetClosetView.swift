//
//  PetClosetView.swift
//  DoodleFocus
//
//  R3 — 寵物衣帽間：拖曳換裝 + MirrorView 鏡像
//
//  互動設計（SESSION_HANDOFF §二 + Q3）：
//  - 上半：MirrorView — 當前寵物 + 已裝備飾品徽章（點擊徽章可卸下）
//  - 下半：AccessoryGrid — 已擁有的非寵物商品（hat/accessory/food/decoration）
//  - 拖曳飾品卡片 → 放到鏡子區域 → 自動 equipItem
//  - 點擊已裝備的飾品卡片 → 切換裝備狀態
//  - Q3 決議：全寵物共用飾品（equippedItemIDs 統一存放）
//

import SwiftUI

struct PetClosetView: View {

    @Environment(PetService.self) private var petService
    @Environment(FocusTimerService.self) private var timerService
    @Environment(\.dismiss) private var dismiss

    @State private var isDropTargetActive = false

    private var pet: PetStatus { petService.pet }
    private var isWorking: Bool { timerService.isRunning && !timerService.isPaused }

    // 已擁有的非寵物飾品
    private var ownedAccessories: [ShopItem] {
        pet.ownedItemIDs.compactMap { ShopCatalog.item(for: $0) }
            .filter { $0.category != .pet }
            .sorted { $0.name < $1.name }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                DSColor.paperDay.ignoresSafeArea()

                VStack(spacing: 0) {
                    // ── 上半：鏡子 ──
                    mirrorZone
                        .frame(maxHeight: .infinity)

                    Divider()
                        .overlay(DSColor.inkDay.opacity(0.12))

                    // ── 下半：飾品格 ──
                    accessoryGrid
                        .frame(maxHeight: .infinity)
                }
            }
            .navigationTitle("衣帽間")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .foregroundStyle(DSColor.inkDay)
                }
            }
        }
    }

    // MARK: - Mirror Zone

    private var mirrorZone: some View {
        VStack(spacing: 16) {
            // 寵物 placeholder
            PetAnimationView(
                item: petService.resolvedActivePet(),
                mood: pet.moodState,
                isWorking: isWorking,
                equippedItemIDs: pet.equippedItemIDs
            )
            .frame(width: 140, height: 140)

            // 已裝備徽章
            if pet.equippedItemIDs.isEmpty {
                Text("把下方飾品拖到這裡")
                    .font(.system(size: 12))
                    .foregroundStyle(DSColor.inkSecondaryDay.opacity(0.55))
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(pet.equippedItemIDs, id: \.self) { id in
                            if let item = ShopCatalog.item(for: id) {
                                equippedBadge(item)
                            }
                        }
                    }
                    .padding(.horizontal, 20)
                }
            }
        }
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity)
        .background {
            // 拖曳目標高亮
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(
                    isDropTargetActive ? DSColor.ribbonBlue : DSColor.inkDay.opacity(0.10),
                    lineWidth: isDropTargetActive ? 2.5 : 1
                )
                .padding(.horizontal, 16)
                .animation(.spring(duration: 0.22), value: isDropTargetActive)
        }
        .padding(.horizontal, 16)
        .dropDestination(for: String.self) { itemIDs, _ in
            for id in itemIDs {
                withAnimation(.spring(duration: 0.3)) {
                    petService.equipItem(itemID: id)
                }
                HapticService.shared.success()
            }
            return true
        } isTargeted: { active in
            withAnimation(.spring(duration: 0.18)) {
                isDropTargetActive = active
            }
        }
    }

    // MARK: - Equipped Badge

    private func equippedBadge(_ item: ShopItem) -> some View {
        Button {
            withAnimation(.spring(duration: 0.25)) {
                petService.unequipItem(itemID: item.id)
            }
            HapticService.shared.tap()
        } label: {
            HStack(spacing: 5) {
                Image(systemName: item.iconName)
                    .font(.system(size: 12))
                    .foregroundStyle(item.tintColor)
                Text(item.name)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(DSColor.inkDay)
                Image(systemName: "xmark")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(DSColor.inkSecondaryDay)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(
                Capsule().fill(item.tintColor.opacity(0.15))
                    .overlay(Capsule().strokeBorder(item.tintColor.opacity(0.4), lineWidth: 1))
            )
        }
        .buttonStyle(.plain)
    }

    // MARK: - Accessory Grid

    private var accessoryGrid: some View {
        ScrollView {
            if ownedAccessories.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "hanger")
                        .font(.system(size: 32))
                        .foregroundStyle(DSColor.inkSecondaryDay.opacity(0.35))
                    Text("還沒有飾品\n去商店逛逛吧！")
                        .font(.system(size: 13))
                        .foregroundStyle(DSColor.inkSecondaryDay.opacity(0.55))
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.top, 40)
            } else {
                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 90), spacing: 10)],
                    spacing: 10
                ) {
                    ForEach(ownedAccessories) { item in
                        accessoryCard(item)
                    }
                }
                .padding(16)
            }
        }
    }

    // MARK: - Accessory Card

    private func accessoryCard(_ item: ShopItem) -> some View {
        let equipped = petService.isItemEquipped(item.id)

        return VStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(item.tintColor.opacity(equipped ? 0.30 : 0.12))
                    .frame(width: 54, height: 54)

                Image(systemName: item.iconName)
                    .font(.system(size: 26))
                    .foregroundStyle(item.tintColor)

                // 已裝備打勾
                if equipped {
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(DSColor.ribbonMint)
                        .background(Circle().fill(Color.white).frame(width: 12, height: 12))
                        .offset(x: 18, y: -18)
                }
            }

            Text(item.name)
                .font(.system(size: 10))
                .foregroundStyle(DSColor.inkDay)
                .lineLimit(1)
        }
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(equipped ? item.tintColor.opacity(0.08) : DSColor.notebookPaper)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .strokeBorder(
                            equipped ? item.tintColor.opacity(0.5) : DSColor.inkDay.opacity(0.10),
                            lineWidth: equipped ? 1.5 : 1
                        )
                )
        )
        // 點擊切換裝備
        .onTapGesture {
            withAnimation(.spring(duration: 0.25)) {
                if equipped {
                    petService.unequipItem(itemID: item.id)
                } else {
                    petService.equipItem(itemID: item.id)
                }
            }
            HapticService.shared.tap()
        }
        // 支援拖曳到鏡子區
        .draggable(item.id) {
            // 拖曳預覽
            HStack(spacing: 6) {
                Image(systemName: item.iconName)
                    .foregroundStyle(item.tintColor)
                Text(item.name)
                    .font(.system(size: 13))
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Capsule().fill(item.tintColor.opacity(0.18)))
        }
    }
}

// MARK: - Preview
// Note: Preview 需要完整 ModelContainer，請在 App 中預覽或使用 Simulator 測試。
