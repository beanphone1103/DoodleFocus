//
//  JitterShape.swift
//  DoodleFocus
//
//  R1 設計系統 — 手繪抖動形狀
//
//  視覺 DNA：規則的矩形/圓在素描風中要看起來像「徒手畫」，
//  做法是沿周長均勻取樣後對每個點加上 seeded 隨機偏移。
//
//  關鍵設計：
//  - 使用 seeded RNG（xorshift64）→ 每次 redraw 抖動一致，不會閃爍
//  - 改變 seed 即可換一張「重畫」的線條，給人「同一物件多次手繪」的感覺
//  - amplitude 控制抖動強度；建議 1–3 pt 之間
//

import SwiftUI

// MARK: - Seeded RNG（xorshift64）

/// 穩定隨機產生器：給定 seed 永遠產生相同序列。
///
/// SystemRandomNumberGenerator 無法播種，會導致 SwiftUI 每次 redraw 抖動跳動。
/// 此處用最輕量的 xorshift64 自製，足以滿足視覺隨機需求（非密碼學等級）。
struct SeededRNG: RandomNumberGenerator {
    private var state: UInt64

    init(seed: UInt64) {
        // 0 是 xorshift 的不動點，需避開
        self.state = seed == 0 ? 0xDEAD_BEEF_CAFE_BABE : seed
    }

    mutating func next() -> UInt64 {
        var x = state
        x ^= x << 13
        x ^= x >> 7
        x ^= x << 17
        state = x
        return x
    }

    /// 產生 [-amplitude, +amplitude] 範圍內的 jitter 值
    mutating func jitter(amplitude: CGFloat) -> CGFloat {
        // 取高 53 bit 轉 [0, 1) 再映射到 [-1, 1)
        let unit = Double(next() >> 11) / Double(1 << 53)
        return CGFloat(unit * 2 - 1) * amplitude
    }
}

// MARK: - JitterRectangle

/// 帶手繪抖動的矩形（無圓角）
struct JitterRectangle: Shape {
    /// 抖動幅度（pt）；建議 1–3
    var amplitude: CGFloat = 1.5
    /// 取樣間距（pt）；越小線條越「亂」，越大越「方」
    var sampleSpacing: CGFloat = 8
    /// 隨機種子；改 seed 等於「重新手繪一次」
    var seed: UInt64 = 42

    func path(in rect: CGRect) -> Path {
        var rng = SeededRNG(seed: seed)
        var path = Path()

        let corners: [CGPoint] = [
            CGPoint(x: rect.minX, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.minY),
            CGPoint(x: rect.maxX, y: rect.maxY),
            CGPoint(x: rect.minX, y: rect.maxY)
        ]

        path.move(to: jitterPoint(corners[0], rng: &rng))
        for i in 0..<4 {
            let from = corners[i]
            let to = corners[(i + 1) % 4]
            jitterLine(from: from, to: to, into: &path, rng: &rng)
        }
        path.closeSubpath()
        return path
    }

    private func jitterLine(from: CGPoint, to: CGPoint, into path: inout Path, rng: inout SeededRNG) {
        let dx = to.x - from.x
        let dy = to.y - from.y
        let length = sqrt(dx * dx + dy * dy)
        guard length > 0 else { return }

        // 邊的法向量（用於垂直抖動）
        let nx = -dy / length
        let ny = dx / length

        let steps = max(2, Int(length / sampleSpacing))
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let px = from.x + dx * t
            let py = from.y + dy * t
            let j = rng.jitter(amplitude: amplitude)
            path.addLine(to: CGPoint(x: px + nx * j, y: py + ny * j))
        }
    }

    private func jitterPoint(_ p: CGPoint, rng: inout SeededRNG) -> CGPoint {
        CGPoint(
            x: p.x + rng.jitter(amplitude: amplitude),
            y: p.y + rng.jitter(amplitude: amplitude)
        )
    }
}

// MARK: - JitterRoundedRectangle

/// 帶手繪抖動的圓角矩形
struct JitterRoundedRectangle: Shape {
    var cornerRadius: CGFloat = 12
    var amplitude: CGFloat = 1.2
    var sampleSpacing: CGFloat = 6
    var seed: UInt64 = 42

    func path(in rect: CGRect) -> Path {
        var rng = SeededRNG(seed: seed)
        var path = Path()

        let r = min(cornerRadius, min(rect.width, rect.height) / 2)
        let inner = rect.insetBy(dx: r, dy: r)

        // 沿周長走訪 8 個段：4 條直邊 + 4 個圓角弧
        let topStart = CGPoint(x: inner.minX, y: rect.minY)
        path.move(to: jittered(topStart, rng: &rng))

        // 1. 上邊
        sampleLine(from: topStart, to: CGPoint(x: inner.maxX, y: rect.minY), into: &path, rng: &rng)
        // 2. 右上角弧
        sampleArc(center: CGPoint(x: inner.maxX, y: inner.minY), radius: r,
                  startAngle: -.pi / 2, endAngle: 0, into: &path, rng: &rng)
        // 3. 右邊
        sampleLine(from: CGPoint(x: rect.maxX, y: inner.minY), to: CGPoint(x: rect.maxX, y: inner.maxY), into: &path, rng: &rng)
        // 4. 右下角弧
        sampleArc(center: CGPoint(x: inner.maxX, y: inner.maxY), radius: r,
                  startAngle: 0, endAngle: .pi / 2, into: &path, rng: &rng)
        // 5. 下邊
        sampleLine(from: CGPoint(x: inner.maxX, y: rect.maxY), to: CGPoint(x: inner.minX, y: rect.maxY), into: &path, rng: &rng)
        // 6. 左下角弧
        sampleArc(center: CGPoint(x: inner.minX, y: inner.maxY), radius: r,
                  startAngle: .pi / 2, endAngle: .pi, into: &path, rng: &rng)
        // 7. 左邊
        sampleLine(from: CGPoint(x: rect.minX, y: inner.maxY), to: CGPoint(x: rect.minX, y: inner.minY), into: &path, rng: &rng)
        // 8. 左上角弧
        sampleArc(center: CGPoint(x: inner.minX, y: inner.minY), radius: r,
                  startAngle: .pi, endAngle: 3 * .pi / 2, into: &path, rng: &rng)

        path.closeSubpath()
        return path
    }

    private func sampleLine(from: CGPoint, to: CGPoint, into path: inout Path, rng: inout SeededRNG) {
        let dx = to.x - from.x
        let dy = to.y - from.y
        let length = sqrt(dx * dx + dy * dy)
        guard length > 0 else { return }
        let nx = -dy / length
        let ny = dx / length
        let steps = max(2, Int(length / sampleSpacing))
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let px = from.x + dx * t
            let py = from.y + dy * t
            let j = rng.jitter(amplitude: amplitude)
            path.addLine(to: CGPoint(x: px + nx * j, y: py + ny * j))
        }
    }

    private func sampleArc(center: CGPoint, radius: CGFloat,
                           startAngle: CGFloat, endAngle: CGFloat,
                           into path: inout Path, rng: inout SeededRNG) {
        let arcLength = abs(endAngle - startAngle) * radius
        let steps = max(3, Int(arcLength / sampleSpacing))
        for i in 1...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let angle = startAngle + (endAngle - startAngle) * t
            // 弧的法向量即為 (cos, sin) 本身（從圓心向外）
            let r = radius + rng.jitter(amplitude: amplitude)
            let x = center.x + cos(angle) * r
            let y = center.y + sin(angle) * r
            path.addLine(to: CGPoint(x: x, y: y))
        }
    }

    private func jittered(_ p: CGPoint, rng: inout SeededRNG) -> CGPoint {
        CGPoint(
            x: p.x + rng.jitter(amplitude: amplitude),
            y: p.y + rng.jitter(amplitude: amplitude)
        )
    }
}

// MARK: - JitterCircle

/// 帶手繪抖動的圓
struct JitterCircle: Shape {
    var amplitude: CGFloat = 1.2
    /// 沿周長取樣點數；越多越平滑，越少越「方」
    var sampleCount: Int = 48
    var seed: UInt64 = 42

    func path(in rect: CGRect) -> Path {
        var rng = SeededRNG(seed: seed)
        var path = Path()

        let center = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2

        for i in 0..<sampleCount {
            let angle = 2 * .pi * CGFloat(i) / CGFloat(sampleCount)
            let r = radius + rng.jitter(amplitude: amplitude)
            let x = center.x + cos(angle) * r
            let y = center.y + sin(angle) * r
            let p = CGPoint(x: x, y: y)
            if i == 0 {
                path.move(to: p)
            } else {
                path.addLine(to: p)
            }
        }
        path.closeSubpath()
        return path
    }
}

// MARK: - Preview

#if DEBUG
#Preview("JitterShape Gallery") {
    VStack(spacing: 24) {
        JitterRectangle(amplitude: 2, seed: 1)
            .stroke(DSColor.inkDay, lineWidth: 1.5)
            .frame(width: 240, height: 80)

        JitterRoundedRectangle(cornerRadius: 16, amplitude: 1.5, seed: 7)
            .stroke(DSColor.inkDay, lineWidth: 1.5)
            .frame(width: 240, height: 80)

        JitterCircle(amplitude: 1.5, seed: 13)
            .stroke(DSColor.inkDay, lineWidth: 1.5)
            .frame(width: 120, height: 120)

        // 同形狀 3 種 seed → 「手繪 3 次」效果
        HStack(spacing: 16) {
            ForEach(0..<3) { i in
                JitterRoundedRectangle(cornerRadius: 12, amplitude: 1.5, seed: UInt64(i + 100))
                    .stroke(DSColor.inkDay, lineWidth: 1.2)
                    .frame(width: 60, height: 60)
            }
        }
    }
    .padding()
    .background(DSColor.paperDay)
}
#endif
