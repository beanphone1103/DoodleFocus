//
//  SunlightOverlay.swift
//  DoodleFocus
//
//  R3 — 日間窗戶斜光效果
//
//  設計規格（SESSION_HANDOFF §五）：
//  - 只在 TimeOfDayThemeService.Phase == .day 時顯示
//  - peach gradient 由右上角斜射而下（模擬窗光）
//  - .blendMode(.screen) 自然疊加於 PaperBackground 上
//  - 光線帶數量：3 條，寬度、角度、透明度各異以增加真實感
//

import SwiftUI

struct SunlightOverlay: View {

    /// 光線整體強度（0–1），供外層依時段或使用者偏好調整
    var intensity: Double = 1.0

    var body: some View {
        Canvas { context, size in
            // 三條光線帶（右上 → 左下，模擬窗框切割後的光束）
            let beams: [(offsetX: CGFloat, width: CGFloat, opacity: Double)] = [
                (0.72, 0.18, 0.28),
                (0.50, 0.10, 0.18),
                (0.82, 0.06, 0.14),
            ]

            for beam in beams {
                var path = Path()
                let slant: CGFloat = size.height * 0.55   // 斜切量

                let x0 = size.width * beam.offsetX
                let w  = size.width * beam.width

                // 四個頂點（平行四邊形往左下方傾斜）
                path.move(to:    CGPoint(x: x0,          y: 0))
                path.addLine(to: CGPoint(x: x0 + w,      y: 0))
                path.addLine(to: CGPoint(x: x0 + w - slant, y: size.height))
                path.addLine(to: CGPoint(x: x0 - slant,  y: size.height))
                path.closeSubpath()

                let gradient = Gradient(stops: [
                    .init(color: .init(red: 1.0, green: 0.82, blue: 0.60)
                                 .opacity(beam.opacity * intensity), location: 0),
                    .init(color: .init(red: 1.0, green: 0.78, blue: 0.52)
                                 .opacity(beam.opacity * intensity * 0.4), location: 0.55),
                    .init(color: .clear, location: 1.0),
                ])

                context.fill(
                    path,
                    with: .linearGradient(
                        gradient,
                        startPoint: CGPoint(x: x0, y: 0),
                        endPoint: CGPoint(x: x0 - slant, y: size.height)
                    )
                )
            }
        }
        .blendMode(.screen)
        .allowsHitTesting(false)
    }
}

// MARK: - Preview

#Preview("SunlightOverlay") {
    ZStack {
        DSColor.paperDay
            .ignoresSafeArea()
        SunlightOverlay(intensity: 1.0)
            .ignoresSafeArea()
    }
}
