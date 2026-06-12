//
//  PencilBorder.swift
//  DoodleFocus
//
//  R1 設計系統 — 鉛筆描邊 ViewModifier
//
//  視覺 DNA：所有「卡片 / 容器」邊框需呈現鉛筆素描感
//  做法：JitterShape + 雙線疊圖，模擬「畫過兩次」的鉛筆筆觸
//
//  使用：
//      VStack { ... }
//          .pencilBordered(cornerRadius: 16)
//
//      // 加 fill 底色：
//      VStack { ... }
//          .pencilBordered(cornerRadius: 16, fill: DSColor.paperDay)
//

import SwiftUI

/// 鉛筆描邊樣式
struct PencilBorderStyle {
    /// 圓角（0 = 直角矩形）
    var cornerRadius: CGFloat = 12
    /// 線寬
    var lineWidth: CGFloat = 1.2
    /// 線色（預設深棕黑墨）
    var strokeColor: Color = DSColor.inkDay
    /// 填色（nil = 透明）
    var fillColor: Color? = nil
    /// 抖動幅度
    var amplitude: CGFloat = 1.2
    /// 是否畫雙線（疊兩條 seed 不同的線，模擬「描了兩次」）
    var doubleStroke: Bool = true
    /// 主線種子；雙線模式下副線會用 `seed &+ 1`
    var seed: UInt64 = 42
}

/// 鉛筆邊框 ViewModifier
struct PencilBorderModifier: ViewModifier {
    let style: PencilBorderStyle

    func body(content: Content) -> some View {
        content
            .background {
                if let fill = style.fillColor {
                    JitterRoundedRectangle(
                        cornerRadius: style.cornerRadius,
                        amplitude: style.amplitude,
                        seed: style.seed
                    )
                    .fill(fill)
                }
            }
            .overlay {
                ZStack {
                    JitterRoundedRectangle(
                        cornerRadius: style.cornerRadius,
                        amplitude: style.amplitude,
                        seed: style.seed
                    )
                    .stroke(style.strokeColor, lineWidth: style.lineWidth)

                    if style.doubleStroke {
                        // 副線：稍微錯開的 seed + 略低不透明度，模擬「描兩次」
                        JitterRoundedRectangle(
                            cornerRadius: style.cornerRadius,
                            amplitude: style.amplitude * 0.8,
                            seed: style.seed &+ 1
                        )
                        .stroke(style.strokeColor.opacity(0.5), lineWidth: style.lineWidth * 0.8)
                    }
                }
            }
    }
}

// MARK: - View 便利擴充

extension View {
    /// 加上鉛筆描邊（圓角矩形）
    /// - Parameters:
    ///   - cornerRadius: 圓角半徑
    ///   - lineWidth: 線寬
    ///   - strokeColor: 線色
    ///   - fill: 底色（nil = 透明）
    ///   - amplitude: 抖動幅度（pt）
    ///   - doubleStroke: 是否畫雙線
    ///   - seed: 隨機種子
    func pencilBordered(
        cornerRadius: CGFloat = 12,
        lineWidth: CGFloat = 1.2,
        strokeColor: Color = DSColor.inkDay,
        fill: Color? = nil,
        amplitude: CGFloat = 1.2,
        doubleStroke: Bool = true,
        seed: UInt64 = 42
    ) -> some View {
        modifier(PencilBorderModifier(style: PencilBorderStyle(
            cornerRadius: cornerRadius,
            lineWidth: lineWidth,
            strokeColor: strokeColor,
            fillColor: fill,
            amplitude: amplitude,
            doubleStroke: doubleStroke,
            seed: seed
        )))
    }

    /// 套用完整樣式物件版本（給需要外部組裝樣式的場景）
    func pencilBordered(_ style: PencilBorderStyle) -> some View {
        modifier(PencilBorderModifier(style: style))
    }
}

// MARK: - Preview

#if DEBUG
#Preview("PencilBorder Gallery") {
    VStack(spacing: 20) {
        Text("透明底 + 雙線")
            .padding()
            .pencilBordered(cornerRadius: 16, seed: 1)

        Text("米色底 + 單線")
            .padding()
            .pencilBordered(
                cornerRadius: 12,
                fill: DSColor.paperDay,
                doubleStroke: false,
                seed: 2
            )

        Text("緞帶藍底 + 粗線")
            .padding()
            .pencilBordered(
                cornerRadius: 8,
                lineWidth: 2,
                fill: DSColor.ribbonBlue.opacity(0.4),
                amplitude: 2.0,
                seed: 3
            )

        // 同樣式不同 seed → 視覺多樣
        HStack {
            ForEach(0..<3) { i in
                Text("\(i + 1)")
                    .frame(width: 50, height: 50)
                    .pencilBordered(cornerRadius: 25, seed: UInt64(i + 50))
            }
        }
    }
    .padding(40)
    .background(DSColor.paperDay)
}
#endif
