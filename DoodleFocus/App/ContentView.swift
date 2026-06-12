//
//  ContentView.swift
//  DoodleFocus
//
//  R2 — 根容器
//
//  變更清單（相較 R1 前版本）：
//  1. 5-tab TabView → HandDrawnTabBar（3 tab：Shop / Home / Pet）
//  2. UIImpactFeedbackGenerator(style: .medium) → HapticService.shared.impact()
//  3. selectedTab: Int → selectedTab: AppTab
//  4. 維持原有 focus lock toast + distractionOverlay 邏輯
//

import SwiftUI

struct ContentView: View {

    @Environment(FocusTimerService.self) private var timerService
    @Environment(TimeOfDayThemeService.self) private var themeService

    @State private var selectedTab: AppTab = .home
    @State private var showLockToast: Bool = false
    @State private var showReturnToast: Bool = false
    @State private var toastTask: Task<Void, Never>?
    @State private var showDistractionOverlay: Bool = false
    @AppStorage("Onboarding.didComplete") private var didCompleteOnboarding = false

    private var isFocusLocked: Bool { timerService.isRunning }
    private var shouldShowOnboarding: Bool {
        !didCompleteOnboarding && !ProcessInfo.processInfo.arguments.contains("-ui-testing")
    }

    var body: some View {
        Group {
            if shouldShowOnboarding {
                OnboardingView {
                    didCompleteOnboarding = true
                }
            } else {
                mainContent
            }
        }
        // 根層鋪滿紙背景並忽略所有安全區，讓畫面一路填到螢幕最底（含 Home indicator），
        // 底部不再露出系統白邊，與頂部一致。
        .background(themeService.theme.paper.ignoresSafeArea())
    }

    private var mainContent: some View {
        GeometryReader { proxy in
            let bottomInset = proxy.safeAreaInsets.bottom
            let tabBarHeight = CGFloat(72) + bottomInset

            ZStack(alignment: .bottom) {

                // ── 三個 root view ──
                Group {
                    switch selectedTab {
                    case .shop: ShopView()
                    case .home: HomeView(bottomSafeInset: bottomInset)
                    case .pet:  PetView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.bottom, tabBarHeight)
                .ignoresSafeArea(edges: .bottom)

                // ── 素描風 Tab Bar ──
                HandDrawnTabBar(
                    selected: tabBinding,
                    isFocusLocked: isFocusLocked,
                    bottomInset: bottomInset
                ) {
                    // focus 鎖定時切換非 home tab → 觸發 haptic + toast
                    HapticService.shared.impact()
                    triggerLockToast()
                }
                .frame(height: tabBarHeight)
                .ignoresSafeArea(edges: .bottom)

                // ── Focus 鎖定 Toast ──
                if showLockToast {
                    lockToastBanner
                        .padding(.bottom, tabBarHeight + 10)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                if showReturnToast {
                    returnToastBanner
                        .padding(.bottom, tabBarHeight + 10)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
        }
        .animation(.spring(duration: 0.28), value: showLockToast)
        .animation(.spring(duration: 0.28), value: showReturnToast)
        // 計時開始時自動切到首頁
        .onChange(of: timerService.isRunning) { _, isRunning in
            if isRunning { selectedTab = .home }
        }
        // 分心偵測 → 全屏 overlay
        .onChange(of: timerService.distractionCount) { _, count in
            if count > 0 {
                withAnimation(.spring(duration: 0.4)) {
                    showDistractionOverlay = true
                }
            }
        }
        .onChange(of: timerService.returnedInTimeCount) { _, count in
            if count > 0 {
                triggerReturnToast()
            }
        }
        .overlay {
            if timerService.isInGracePeriod {
                gracePeriodOverlay
                    .transition(.opacity)
            } else if showDistractionOverlay {
                distractionOverlay
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: showDistractionOverlay)
    }

    // MARK: - Tab Binding（Focus Lock）

    /// HandDrawnTabBar 的 selected binding，攔截 focus 鎖定期間切換非 home tab
    private var tabBinding: Binding<AppTab> {
        Binding(
            get: { selectedTab },
            set: { newTab in
                guard newTab != .home, isFocusLocked else {
                    withAnimation(.spring(duration: 0.22)) {
                        selectedTab = newTab
                    }
                    return
                }
                // focus 鎖定：不切換，改由 HandDrawnTabBar.onLockedSwitch callback 觸發
            }
        )
    }

    // MARK: - Lock Toast

    private var lockToastBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "lock.fill")
            Text("專注中，請先完成或停止計時")
                .font(.footnote)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(.orange, in: Capsule())
        .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
    }

    private var returnToastBanner: some View {
        HStack(spacing: 8) {
            Image(systemName: "heart.circle.fill")
            Text("回來得正好，專注還在")
                .font(.footnote)
        }
        .foregroundStyle(DSColor.inkDay)
        .padding(.horizontal, 18)
        .padding(.vertical, 12)
        .background(DSColor.ribbonMint, in: Capsule())
        .shadow(color: .black.opacity(0.15), radius: 8, y: 4)
    }

    private func triggerLockToast() {
        showLockToast = true
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2), clock: .continuous)
            guard !Task.isCancelled else { return }
            await MainActor.run { showLockToast = false }
        }
    }

    private func triggerReturnToast() {
        showReturnToast = true
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2), clock: .continuous)
            guard !Task.isCancelled else { return }
            await MainActor.run { showReturnToast = false }
        }
    }

    // MARK: - Distraction Full-Screen Overlay（邏輯與 R1 前相同）

    private var gracePeriodOverlay: some View {
        ZStack {
            Color.black.opacity(0.38)
                .ignoresSafeArea()

            VStack(spacing: 18) {
                Image(systemName: "timer")
                    .font(.system(size: 46, weight: .semibold))
                    .foregroundStyle(DSColor.premiumGold)

                VStack(spacing: 6) {
                    Text("小熊在等你回來")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(DSColor.inkDay)
                    Text("10 秒內回到 DoodleFocus，就不會扣心情。")
                        .font(.subheadline)
                        .multilineTextAlignment(.center)
                        .foregroundStyle(DSColor.inkSecondaryDay)
                }
            }
            .padding(28)
            .background(DSColor.notebookPaper, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .strokeBorder(DSColor.premiumGold.opacity(0.35), lineWidth: 1.4)
            )
            .shadow(color: .black.opacity(0.20), radius: 20, y: 8)
            .padding(.horizontal, 30)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("小熊在等你回來，十秒內回到 DoodleFocus 就不會扣心情")
    }

    private var distractionOverlay: some View {
        ZStack {
            Color.black.opacity(0.55)
                .ignoresSafeArea()

            VStack(spacing: 28) {
                Text("😰")
                    .font(.system(size: 72))

                VStack(spacing: 6) {
                    Text("剛剛被分心帶走了一下")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("\(timerService.lastDistractionSeconds) 秒")
                        .font(.system(size: 48, weight: .bold, design: .rounded))
                }

                HStack(spacing: 6) {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(.red)
                    Text("小熊有點擔心你，心情 -5")
                        .fontWeight(.medium)
                }
                .font(.subheadline)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.red.opacity(0.12), in: Capsule())

                VStack(spacing: 12) {
                    Button {
                        withAnimation { showDistractionOverlay = false }
                    } label: {
                        Text("繼續專注")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 16)
                            .background(Color.accentColor, in: RoundedRectangle(cornerRadius: 16))
                    }

                    Button(role: .destructive) {
                        withAnimation { showDistractionOverlay = false }
                        timerService.stop()
                    } label: {
                        Text("放棄此次專注")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .padding(32)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28))
            .shadow(color: .black.opacity(0.2), radius: 24, y: 8)
            .padding(.horizontal, 28)
        }
    }
}
