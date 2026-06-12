//
//  GiftBoxOpenView.swift
//  DoodleFocus
//
//  R3 — 商店購買後的開箱動畫
//
//  呈現方式：.sheet + PhaseAnimator 多段動畫
//  動畫時序：
//    .idle     → 禮物盒靜止等待（進場後 0.4s 自動觸發）
//    .shaking  → 抖動（連續 bounce，表示盒子裡有東西要出來）
//    .opening  → 蓋子掀開（scale + 旋轉）
//    .revealed → 商品圖示 + 名稱浮現，撒彩帶粒子
//

import SwiftUI

// MARK: - GiftPhase

private enum GiftPhase: CaseIterable {
    case idle, shaking, opening, revealed
}

// MARK: - GiftBoxOpenView

struct GiftBoxOpenView: View {

    let itemName: String
    let itemIcon: String        // SF Symbol name
    let itemTint: Color
    let onDismiss: () -> Void

    @State private var phase: GiftPhase = .idle
    @State private var confettiVisible = false

    var body: some View {
        ZStack {
            // 背景
            DSColor.paperDay
                .ignoresSafeArea()

            VStack(spacing: 32) {
                Spacer()

                // 禮物盒 / 商品圖示
                giftVisual
                    .frame(height: 180)

                // 商品名稱（revealed 時浮現）
                if phase == .revealed {
                    VStack(spacing: 6) {
                        Text("獲得了！")
                            .font(.system(size: 14))
                            .foregroundStyle(DSColor.inkSecondaryDay)
                        Text(itemName)
                            .font(.system(size: 26, weight: .bold))
                            .foregroundStyle(DSColor.inkDay)
                    }
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.7).combined(with: .opacity),
                        removal: .opacity
                    ))
                }

                Spacer()

                // 關閉按鈕（revealed 後才出現）
                if phase == .revealed {
                    Button {
                        HapticService.shared.tap()
                        onDismiss()
                    } label: {
                        Text("收下了！")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(DSColor.inkDay)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(DSColor.ribbonCream, in: RoundedRectangle(cornerRadius: 14))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14)
                                    .strokeBorder(DSColor.inkDay.opacity(0.18), lineWidth: 1)
                            )
                    }
                    .padding(.horizontal, 40)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }

                Spacer().frame(height: 16)
            }
        }
        .onAppear {
            runAnimation()
        }
    }

    // MARK: - Gift Visual

    @ViewBuilder
    private var giftVisual: some View {
        ZStack {
            switch phase {
            case .idle:
                giftBox(offset: 0, rotation: 0)
            case .shaking:
                giftBox(offset: 0, rotation: 0)
                    .keyframeAnimator(
                        initialValue: CGFloat(0),
                        repeating: true
                    ) { view, angle in
                        view.rotationEffect(.degrees(angle))
                    } keyframes: { _ in
                        KeyframeTrack {
                            LinearKeyframe(0,    duration: 0.05)
                            LinearKeyframe(-12,  duration: 0.08)
                            LinearKeyframe(12,   duration: 0.08)
                            LinearKeyframe(-8,   duration: 0.08)
                            LinearKeyframe(8,    duration: 0.08)
                            LinearKeyframe(0,    duration: 0.08)
                        }
                    }
            case .opening:
                Image(systemName: "giftcard.fill")
                    .font(.system(size: 90))
                    .foregroundStyle(itemTint.opacity(0.85))
                    .scaleEffect(1.25)
                    .rotationEffect(.degrees(-15))
                    .opacity(0.6)
            case .revealed:
                ZStack {
                    // 光暈
                    Circle()
                        .fill(
                            RadialGradient(
                                colors: [itemTint.opacity(0.25), .clear],
                                center: .center,
                                startRadius: 20,
                                endRadius: 90
                            )
                        )
                        .frame(width: 180, height: 180)

                    // 商品圖示
                    Image(systemName: itemIcon)
                        .font(.system(size: 72))
                        .foregroundStyle(itemTint)
                        .symbolEffect(.bounce, value: phase == .revealed)
                }

                // 簡易彩帶粒子（4 個）
                if confettiVisible {
                    ConfettiParticles()
                }
            }
        }
        .animation(.spring(response: 0.4, dampingFraction: 0.6), value: phase)
    }

    private func giftBox(offset: CGFloat, rotation: Double) -> some View {
        VStack(spacing: -4) {
            Image(systemName: "giftcard")
                .font(.system(size: 36))
                .foregroundStyle(itemTint)
                .offset(y: offset)
            Image(systemName: "shippingbox.fill")
                .font(.system(size: 72))
                .foregroundStyle(itemTint.opacity(0.75))
        }
        .rotationEffect(.degrees(rotation))
    }

    // MARK: - Animation Sequence

    private func runAnimation() {
        Task {
            // 稍停後開始抖動
            try? await Task.sleep(for: .milliseconds(500), clock: .continuous)
            withAnimation(.spring(duration: 0.3)) { phase = .shaking }

            try? await Task.sleep(for: .seconds(1.2), clock: .continuous)
            withAnimation(.spring(response: 0.35, dampingFraction: 0.5)) {
                phase = .opening
            }
            HapticService.shared.impact()

            try? await Task.sleep(for: .milliseconds(450), clock: .continuous)
            withAnimation(.spring(response: 0.4, dampingFraction: 0.6)) {
                phase = .revealed
            }
            HapticService.shared.success()
            try? await Task.sleep(for: .milliseconds(100), clock: .continuous)
            withAnimation { confettiVisible = true }
        }
    }
}

// MARK: - Confetti Particles（輕量版）

private struct ConfettiParticles: View {
    private struct Particle: Identifiable {
        let id = UUID()
        let x: CGFloat; let y: CGFloat
        let rotation: Double; let color: Color; let size: CGFloat
    }

    private let particles: [Particle] = (0..<18).map { i in
        let angle = Double(i) / 18.0 * 360.0
        let r = CGFloat.random(in: 60...110)
        return Particle(
            x: cos(angle * .pi / 180) * r,
            y: sin(angle * .pi / 180) * r - 20,
            rotation: Double.random(in: 0...360),
            color: [DSColor.ribbonPink, DSColor.ribbonMint, DSColor.ribbonBlue,
                    DSColor.ribbonCream, DSColor.premiumGold].randomElement()!,
            size: CGFloat.random(in: 6...11)
        )
    }

    var body: some View {
        ZStack {
            ForEach(particles) { p in
                RoundedRectangle(cornerRadius: 2)
                    .fill(p.color)
                    .frame(width: p.size, height: p.size * 0.5)
                    .rotationEffect(.degrees(p.rotation))
                    .offset(x: p.x, y: p.y)
            }
        }
        .transition(.asymmetric(
            insertion: .scale(scale: 0.1).combined(with: .opacity),
            removal: .opacity
        ))
    }
}

// MARK: - Preview

#Preview("GiftBoxOpenView") {
    GiftBoxOpenView(
        itemName: "小熊公仔帽",
        itemIcon: "graduationcap.fill",
        itemTint: DSColor.ribbonBlue
    ) {}
}
