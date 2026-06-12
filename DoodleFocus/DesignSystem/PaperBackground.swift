//
//  PaperBackground.swift
//  DoodleFocus
//
//  R1 設計系統 — 紙張紋理底
//
//  視覺 DNA：所有畫面底層為「紙」，需有些微紋理感，避免純色平面
//
//  策略：
//  - R1 placeholder：用 Canvas 程序化生成雜訊點（無需外部資產）
//  - R4 升級路徑：當設計師交付 paper texture PNG 後，
//    把 procedural noise 改為 Image(asset).resizable() + .blendMode(.multiply) 即可
//
//  使用：
//      ZStack {
//          PaperBackground(theme: .themeDay)
//          // ... 上層內容
//      }
//
//      // 或作為 view modifier：
//      VStack { ... }
//          .paperBackground(theme: .themeNight)
//

import SwiftUI

/// 紙張背景視圖
///
/// 由「底色 + 程序化雜訊」組成；當有真實紋理 PNG 時可改為圖片來源。
struct PaperBackground: View {
    /// 套用哪一組時段色組
    var theme: DSColor.Theme = DSColor.themeDay
    /// 雜訊密度（0–1）；0 = 純色，1 = 最濃
    var noiseDensity: CGFloat = 0.6
    /// 雜訊種子；改 seed 可換不同雜訊樣態
    var seed: UInt64 = 42
    /// 是否顯示邊角陰影（模擬紙張捲翹）
    var cornerShadow: Bool = false

    var body: some View {
        ZStack {
            // 底色
            theme.paper
                .ignoresSafeArea()

            // 雜訊層（程序化）
            if noiseDensity > 0 {
                NoiseOverlay(seed: seed, density: noiseDensity, isDarkPaper: isDarkPaper)
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }

            // 邊角微暈影
            if cornerShadow {
                cornerVignette
                    .ignoresSafeArea()
                    .allowsHitTesting(false)
            }
        }
    }

    /// 判斷紙底是否為暗色（夜間）→ 雜訊改用淺色才看得見
    private var isDarkPaper: Bool {
        theme == DSColor.themeNight
    }

    private var cornerVignette: some View {
        RadialGradient(
            colors: [.clear, theme.ink.opacity(0.08)],
            center: .center,
            startRadius: 200,
            endRadius: 600
        )
    }
}

/// 程序化雜訊覆蓋層
///
/// 用 SwiftUI Canvas 散佈大量微小點，模擬紙張纖維。
/// 點密度與 size 成正比；以 SeededRNG 確保位置穩定（不隨 redraw 跳動）。
private struct NoiseOverlay: View {
    let seed: UInt64
    let density: CGFloat
    let isDarkPaper: Bool

    var body: some View {
        Canvas { ctx, size in
            var rng = SeededRNG(seed: seed)

            // 每平方點密度：0.0008 是視覺上「淡淡有感」的基準
            let area = size.width * size.height
            let count = Int(area * 0.0008 * density)

            // 暗紙用淺色雜訊；亮紙用深色雜訊
            let dotColor: Color = isDarkPaper
                ? Color.white.opacity(0.06)
                : Color.black.opacity(0.05)

            for _ in 0..<count {
                let x = CGFloat(Double(rng.next() % 10_000)) / 10_000 * size.width
                let y = CGFloat(Double(rng.next() % 10_000)) / 10_000 * size.height
                let dotSize = 0.8 + abs(rng.jitter(amplitude: 0.6))
                let rect = CGRect(x: x, y: y, width: dotSize, height: dotSize)
                ctx.fill(Path(ellipseIn: rect), with: .color(dotColor))
            }
        }
        .blendMode(.softLight)
    }
}

// MARK: - View modifier 便利擴充

extension View {
    /// 在 view 後方鋪一張紙
    func paperBackground(
        theme: DSColor.Theme = DSColor.themeDay,
        noiseDensity: CGFloat = 0.6,
        seed: UInt64 = 42,
        cornerShadow: Bool = false
    ) -> some View {
        background {
            PaperBackground(
                theme: theme,
                noiseDensity: noiseDensity,
                seed: seed,
                cornerShadow: cornerShadow
            )
        }
    }
}

// MARK: - Preview

#if DEBUG
#Preview("PaperBackground — Day") {
    ZStack {
        PaperBackground(theme: DSColor.themeDay, cornerShadow: true)
        Text("DoodleFocus 在紙上")
            .font(DSFont.title())
            .foregroundStyle(DSColor.inkDay)
    }
}

#Preview("PaperBackground — Sunset") {
    ZStack {
        PaperBackground(theme: DSColor.themeSunset, cornerShadow: true)
        Text("黃昏微光")
            .font(DSFont.title())
            .foregroundStyle(DSColor.inkSunset)
    }
}

#Preview("PaperBackground — Night") {
    ZStack {
        PaperBackground(theme: DSColor.themeNight, cornerShadow: true)
        Text("夜燈下")
            .font(DSFont.title())
            .foregroundStyle(DSColor.inkNight)
    }
}
#endif
