//
//  HandDrawnTabBar.swift
//  DoodleFocus
//
//  R2 — 素描風三物件底部導覽列
//
//  三 tab 對應：
//    .shop → 編織小提籃（R4 換手繪 PNG；R2 先用 SF Symbol basket.fill）
//    .home → 手繪小房子（R4 換手繪 PNG；R2 先用 SF Symbol house.fill）
//    .pet  → 優雅領結  （R4 換手繪 PNG；R2 先用 SF Symbol pawprint.fill）
//
//  選中指示：ActiveTabHalo（圓形柔光暈），對應 mock「圓形柔光暈非色塊」
//  Focus 鎖定：切換至非 .home tab 時，若計時器運行，由 tabBinding 攔截並觸發 toast
//

import SwiftUI

// MARK: - AppTab

enum AppTab: Int, CaseIterable {
    case shop = 0
    case home = 1
    case pet  = 2

    var label: String {
        switch self {
        case .shop: return "商店"
        case .home: return "首頁"
        case .pet:  return "夥伴"
        }
    }

    /// R2 階段用 SF Symbol；R4 換手繪 PNG 後改為 Image("tab_\(rawValue)")
    var iconSystemName: String {
        switch self {
        case .shop: return "basket.fill"
        case .home: return "house.fill"
        case .pet:  return "pawprint.fill"
        }
    }

    var accessibilityIdentifier: String {
        switch self {
        case .shop: return "tab.shop"
        case .home: return "tab.home"
        case .pet:  return "tab.pet"
        }
    }
}

// MARK: - HandDrawnTabBar

struct HandDrawnTabBar: View {

    @Environment(TimeOfDayThemeService.self) private var themeService
    @Binding var selected: AppTab
    /// 計時器是否正在運行（由 ContentView 注入，控制 tab 鎖定）
    var isFocusLocked: Bool = false
    /// 由 ContentView 傳入，讓背景真正延伸到 Home indicator 底部。
    var bottomInset: CGFloat = 0
    /// 使用者在鎖定期間嘗試切換非 home tab 時的回調
    var onLockedSwitch: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(AppTab.allCases, id: \.rawValue) { tab in
                    tabButton(for: tab)
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 72)

            if bottomInset > 0 {
                Color.clear.frame(height: bottomInset)
            }
        }
        .background {
            ZStack(alignment: .top) {
                themeService.theme.paper

                // 頂部鉛筆細線分隔
                Rectangle()
                    .frame(height: 1)
                    .foregroundStyle(themeService.theme.ink.opacity(0.15))
            }
        }
    }

    // MARK: - Tab Button

    @ViewBuilder
    private func tabButton(for tab: AppTab) -> some View {
        let isSelected = selected == tab

        Button {
            if isSelected { return }
            // 計時器運行中且目標不是首頁 → 攔截並通知外層顯示 toast
            if isFocusLocked && tab != .home {
                onLockedSwitch?()
                return
            }
            withAnimation(.spring(duration: 0.22)) {
                selected = tab
            }
        } label: {
            VStack(spacing: 3) {
                ZStack {
                    // 柔光選中暈（R2：用 DSColor.ribbonCream radial gradient）
                    if isSelected {
                        ActiveTabHalo()
                    }

                    Image(systemName: tab.iconSystemName)
                        .font(.system(size: 22, weight: isSelected ? .semibold : .regular))
                        .foregroundStyle(
                            isSelected ? themeService.theme.ink : themeService.theme.inkSecondary
                        )
                        .scaleEffect(isSelected ? 1.08 : 1.0)
                }
                .frame(width: 48, height: 44)

                Text(tab.label)
                    .font(.system(size: 10, weight: isSelected ? .semibold : .regular))
                    .foregroundStyle(
                        isSelected ? themeService.theme.ink : themeService.theme.inkSecondary
                    )
            }
            .animation(.spring(duration: 0.22), value: isSelected)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.label)
        .accessibilityIdentifier(tab.accessibilityIdentifier)
    }
}

// MARK: - ActiveTabHalo

/// 選中 tab 的柔光圓形暈（對應 mock「圓形柔光暈非色塊」）
struct ActiveTabHalo: View {
    var body: some View {
        Circle()
            .fill(
                RadialGradient(
                    colors: [
                        DSColor.ribbonCream.opacity(0.80),
                        DSColor.ribbonCream.opacity(0.35),
                        DSColor.ribbonCream.opacity(0.00)
                    ],
                    center: .center,
                    startRadius: 0,
                    endRadius: 26
                )
            )
            .frame(width: 52, height: 52)
    }
}

// MARK: - Preview

#Preview("HandDrawnTabBar") {
    @Previewable @State var tab: AppTab = .home

    VStack {
        Spacer()
        HandDrawnTabBar(selected: $tab)
    }
    .background {
        PaperBackground(theme: DSColor.themeDay)
    }
    .environment(TimeOfDayThemeService())
}
