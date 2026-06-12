//
//  NotebookPaperTop.swift
//  DoodleFocus
//
//  R2 — 任務抽屜頂緣「打洞紙 / 撕邊」Shape
//
//  用法：
//    DSColor.notebookPaper
//        .clipShape(NotebookPaperTop(scallopWidth: 28))
//  或作為 overlay 蓋在容器頂部：
//    NotebookPaperTop(scallopWidth: 28)
//        .fill(DSColor.notebookPaper)
//        .frame(height: 28)
//

import SwiftUI

/// 頂緣帶上凸扇貝（半圓撕邊）的矩形形狀。
///
/// - `scallopWidth`：每個扇貝的寬度（= 直徑）；預設 30pt
///
/// 渲染邏輯：
///   從右往左沿頂緣繪製半圓弧，`clockwise: false` 在 SwiftUI（Y 朝下）座標系中
///   使弧線由右 → 上 → 左（凸向螢幕頂部），形成撕邊效果。
struct NotebookPaperTop: Shape {

    var scallopWidth: CGFloat = 30

    /// 支援 `withAnimation` 平滑插值
    var animatableData: CGFloat {
        get { scallopWidth }
        set { scallopWidth = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let r = scallopWidth / 2
        var path = Path()

        // 從左下角起，順時針環繞
        path.move(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX, y: r))

        // 從右往左：每隔 scallopWidth 畫一個上凸半圓
        // addArc 會從目前點自動接線到弧起始點；
        // 第一個 arc 起點 = (maxX, r)，與上方 addLine 終點完美對接。
        var x = rect.maxX
        while x > rect.minX + r {
            path.addArc(
                center: CGPoint(x: x - r, y: r),
                radius: r,
                startAngle: .degrees(0),
                endAngle: .degrees(180),
                clockwise: false        // false → 弧線朝上（SwiftUI Y↓ 座標系）
            )
            x -= scallopWidth
        }

        // 補齊左側殘餘寬度後收尾
        path.addLine(to: CGPoint(x: rect.minX, y: r))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        path.closeSubpath()

        return path
    }
}

// MARK: - Preview

#Preview("NotebookPaperTop") {
    VStack(spacing: 0) {
        DSColor.paperDay
            .frame(height: 100)

        NotebookPaperTop(scallopWidth: 28)
            .fill(DSColor.notebookPaper)
            .frame(height: 28)
            .shadow(color: DSColor.inkDay.opacity(0.10), radius: 4, y: -2)

        DSColor.notebookPaper
            .frame(height: 200)
    }
    .ignoresSafeArea()
}
