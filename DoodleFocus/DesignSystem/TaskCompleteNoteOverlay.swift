//
//  TaskCompleteNoteOverlay.swift
//  DoodleFocus
//
//  R? — 完成任務時的「便利貼」慶祝 overlay（取代舊的 DONE! 印章）
//
//  觸發點：
//    1. TaskDrawerView checkbox tap（無計時：只顯示打勾 + 獎勵）
//    2. FocusTimerView 結算 confirm（有計時：額外顯示花費時間）
//
//  視覺：畫面中央彈出一張黃色便利貼（頂部紙膠帶），
//        綠色圈圈內的勾勾以描邊動畫畫出，
//        下方顯示任務名、（可選）花費時間，底部分隔線後顯示獲得獎勵。
//
//  動畫：背景淡入 → 便利貼 spring 彈入（帶輕微旋轉）→ 勾勾描出 → 內容淡入。
//        約 2.4 秒後自動淡出；輕觸可提前關閉。尊重 reduceMotion。
//

import SwiftUI

// MARK: - Payload

/// 便利貼要顯示的完成資訊。由完成路徑組好後傳入 overlay。
struct TaskCompletionNote: Identifiable, Equatable {
    let id = UUID()
    /// 完成的任務 / 子任務名稱
    let title: String
    /// 花費時間（分鐘）；nil = 沒有計時（直接勾選完成）
    let durationMinutes: Int?
    /// 本次完成獲得的總金幣（= 專注金幣 + 完成任務金幣）
    let coins: Int
    /// 專注金幣明細；nil = 非透過專注完成（直接勾選）
    let focusCoins: Int?
    /// 完成任務金幣明細；nil = 本次未實際完成綁定任務（例如任務已提前勾完成）
    let taskBonusCoins: Int?
    /// 可選警告（例如任務儲存失敗）；非 nil 時在底部以警示色顯示一行
    let warning: String?

    init(
        title: String,
        durationMinutes: Int?,
        coins: Int,
        focusCoins: Int? = nil,
        taskBonusCoins: Int? = nil,
        warning: String? = nil
    ) {
        self.title = title
        self.durationMinutes = durationMinutes
        self.coins = coins
        self.focusCoins = focusCoins
        self.taskBonusCoins = taskBonusCoins
        self.warning = warning
    }

    /// 是否需要把獎勵拆成「專注 + 完成任務」兩筆顯示
    var showsBreakdown: Bool {
        guard let f = focusCoins, let t = taskBonusCoins else { return false }
        return f > 0 && t > 0
    }
}

// MARK: - Overlay

struct TaskCompleteNoteOverlay: View {

    let note: TaskCompletionNote
    /// 便利貼消失後的回調（供外層清除 state）
    let onDismiss: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOverEnabled

    @State private var backdropOpacity: Double = 0.0
    @State private var noteScale: CGFloat = 0.55
    @State private var noteRotation: Double = -10.0
    @State private var noteOpacity: Double = 0.0
    @State private var checkScale: CGFloat = 0.2
    @State private var checkTrim: CGFloat = 0.0
    @State private var contentOpacity: Double = 0.0
    @State private var dismissed = false

    // 便利貼黃（經典 sticky note）
    private let stickyPaper = Color(red: 1.0, green: 0.91, blue: 0.46)
    private let stickyPaperEdge = Color(red: 0.98, green: 0.84, blue: 0.32)
    private let checkGreen = Color(red: 0.34, green: 0.71, blue: 0.44)

    var body: some View {
        ZStack {
            // 半透明背景（輕觸提前關閉）
            Color.black.opacity(backdropOpacity)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { dismiss() }

            stickyNote
                .scaleEffect(noteScale)
                .rotationEffect(.degrees(noteRotation))
                .opacity(noteOpacity)
                .onTapGesture { dismiss() }
        }
        .onAppear { animateIn() }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilitySummary)
    }

    // MARK: - Sticky Note Visual

    private var stickyNote: some View {
        VStack(spacing: 14) {
            checkBadge
                .padding(.top, 30)

            Text("完成！")
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundStyle(DSColor.inkDay)
                .opacity(contentOpacity)

            Text(note.title)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(DSColor.inkDay.opacity(0.82))
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .padding(.horizontal, 24)
                .opacity(contentOpacity)

            if let minutes = note.durationMinutes {
                infoRow(
                    icon: "timer",
                    tint: DSColor.ribbonBlue,
                    text: "花費 \(formattedDuration(minutes))"
                )
                .opacity(contentOpacity)
            }

            // 底部獎勵區
            if note.coins > 0 {
                dashedDivider
                    .padding(.horizontal, 26)
                    .padding(.top, 2)

                rewardSection
                    .opacity(contentOpacity)
            }

            // 可選警告（例如任務儲存失敗）
            if let warning = note.warning {
                warningRow(warning)
                    .opacity(contentOpacity)
            }
        }
        .padding(.bottom, 26)
        .frame(width: 248)
        .background(stickyNoteBackground)
        .overlay(alignment: .top) { washiTape }
    }

    private var stickyNoteBackground: some View {
        ZStack {
            // 主紙面（右下角微微捲起的暗邊製造立體感）
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [stickyPaper, stickyPaperEdge],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(Color.black.opacity(0.06), lineWidth: 1)
        }
        .shadow(color: Color.black.opacity(0.22), radius: 16, x: 0, y: 10)
    }

    // 頂部紙膠帶
    private var washiTape: some View {
        Rectangle()
            .fill(Color.white.opacity(0.55))
            .frame(width: 86, height: 22)
            .overlay(
                Rectangle().strokeBorder(Color.white.opacity(0.35), lineWidth: 1)
            )
            .rotationEffect(.degrees(-3))
            .offset(y: -10)
            .shadow(color: Color.black.opacity(0.10), radius: 2, y: 1)
    }

    // MARK: - Check Badge（綠圈 + 描邊勾勾）

    private var checkBadge: some View {
        ZStack {
            Circle()
                .fill(checkGreen.opacity(0.16))
                .frame(width: 72, height: 72)
            Circle()
                .strokeBorder(checkGreen, lineWidth: 3)
                .frame(width: 72, height: 72)

            CheckmarkShape()
                .trim(from: 0, to: checkTrim)
                .stroke(checkGreen, style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
                .frame(width: 38, height: 28)
        }
        .scaleEffect(checkScale)
    }

    // MARK: - Reward Section

    @ViewBuilder
    private var rewardSection: some View {
        if note.showsBreakdown, let focus = note.focusCoins, let bonus = note.taskBonusCoins {
            VStack(spacing: 6) {
                coinLine(label: "專注金幣", amount: focus, emphasized: false)
                coinLine(label: "完成任務", amount: bonus, emphasized: false)
                coinLine(label: "共獲得", amount: note.coins, emphasized: true)
                    .padding(.top, 2)
            }
            .padding(.horizontal, 30)
        } else {
            HStack(spacing: 7) {
                Image(systemName: "dollarsign.circle.fill")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(DSColor.premiumGold)
                Text("獲得 +\(note.coins) 金幣")
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundStyle(DSColor.inkDay)
            }
        }
    }

    private func coinLine(label: String, amount: Int, emphasized: Bool) -> some View {
        HStack(spacing: 6) {
            Text(label)
                .font(.system(size: emphasized ? 14 : 12,
                               weight: emphasized ? .bold : .medium,
                               design: .rounded))
                .foregroundStyle(DSColor.inkDay.opacity(emphasized ? 0.9 : 0.6))
            Spacer(minLength: 8)
            Image(systemName: "dollarsign.circle.fill")
                .font(.system(size: emphasized ? 16 : 13, weight: .bold))
                .foregroundStyle(DSColor.premiumGold)
            Text("+\(amount)")
                .font(.system(size: emphasized ? 16 : 13,
                               weight: .bold,
                               design: .rounded))
                .foregroundStyle(DSColor.inkDay.opacity(emphasized ? 1.0 : 0.78))
        }
    }

    // MARK: - Small pieces

    private func warningRow(_ text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 12, weight: .semibold))
            Text(text)
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .multilineTextAlignment(.center)
        }
        .foregroundStyle(DSColor.warningOrange)
        .padding(.horizontal, 20)
    }

    private func infoRow(icon: String, tint: Color, text: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(tint)
            Text(text)
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(DSColor.inkDay.opacity(0.78))
        }
    }

    private var dashedDivider: some View {
        Line()
            .stroke(DSColor.inkDay.opacity(0.22), style: StrokeStyle(lineWidth: 1, dash: [4, 4]))
            .frame(height: 1)
    }

    // MARK: - Animation

    private func animateIn() {
        if reduceMotion {
            // 降低動態：僅淡入，無旋轉/描邊逐段
            withAnimation(.easeOut(duration: 0.25)) {
                backdropOpacity = 0.18
                noteScale = 1.0
                noteRotation = -3.0
                noteOpacity = 1.0
                checkScale = 1.0
                checkTrim = 1.0
                contentOpacity = 1.0
            }
        } else {
            withAnimation(.easeOut(duration: 0.25)) {
                backdropOpacity = 0.18
            }
            withAnimation(.spring(response: 0.42, dampingFraction: 0.62)) {
                noteScale = 1.0
                noteRotation = -3.0
                noteOpacity = 1.0
            }
            // 勾圈彈出
            withAnimation(.spring(response: 0.4, dampingFraction: 0.55).delay(0.18)) {
                checkScale = 1.0
            }
            // 勾勾描出
            withAnimation(.easeInOut(duration: 0.32).delay(0.30)) {
                checkTrim = 1.0
            }
            // 文字/獎勵淡入
            withAnimation(.easeOut(duration: 0.3).delay(0.42)) {
                contentOpacity = 1.0
            }
        }

        // VoiceOver 啟用時不自動消失，交由使用者讀完後手動關閉（輕觸便利貼/背景）。
        guard !voiceOverEnabled else { return }

        // 自動消失（有警告時延長停留，留足閱讀時間）
        let dwell: Double = note.warning == nil ? 2.4 : 4.0
        Task {
            try? await Task.sleep(for: .seconds(dwell), clock: .continuous)
            guard !Task.isCancelled else { return }
            dismiss()
        }
    }

    private func dismiss() {
        guard !dismissed else { return }
        dismissed = true
        withAnimation(.easeIn(duration: 0.22)) {
            noteOpacity = 0.0
            // Reduce Motion：只淡出，不做縮放
            if !reduceMotion { noteScale = 1.08 }
            backdropOpacity = 0.0
        }
        Task {
            try? await Task.sleep(for: .milliseconds(240), clock: .continuous)
            await MainActor.run { onDismiss() }
        }
    }

    // MARK: - Helpers

    private func formattedDuration(_ minutes: Int) -> String {
        if minutes >= 60 {
            let h = minutes / 60
            let m = minutes % 60
            return m == 0 ? "\(h) 小時" : "\(h) 小時 \(m) 分鐘"
        }
        return "\(minutes) 分鐘"
    }

    private var accessibilitySummary: String {
        // 有 warning（例如任務存檔失敗）時不可朗讀「任務完成」；以 title（「專注完成」）為準並讀出警告。
        var parts: [String] = []
        if note.warning == nil {
            parts.append("完成")
        }
        parts.append(note.title)
        if let m = note.durationMinutes { parts.append("花費 \(formattedDuration(m))") }
        if note.coins > 0 { parts.append("獲得 \(note.coins) 金幣") }
        if let w = note.warning { parts.append(w) }
        return parts.joined(separator: "，")
    }
}

// MARK: - Shapes

/// 勾勾路徑（左下短劃 → 右上長劃），供 trim 描邊動畫使用
private struct CheckmarkShape: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY + rect.height * 0.05))
        p.addLine(to: CGPoint(x: rect.minX + rect.width * 0.36, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        return p
    }
}

/// 水平虛線分隔
private struct Line: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.midY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
        return p
    }
}

// MARK: - Preview

#Preview("便利貼 — 有計時") {
    ZStack {
        DSColor.paperDay.ignoresSafeArea()
        TaskCompleteNoteOverlay(
            note: TaskCompletionNote(
                title: "寫完線性代數第三章習題",
                durationMinutes: 75,
                coins: 165,
                focusCoins: 150,
                taskBonusCoins: 15
            )
        ) {}
    }
}

#Preview("便利貼 — 直接勾選") {
    ZStack {
        DSColor.paperDay.ignoresSafeArea()
        TaskCompleteNoteOverlay(
            note: TaskCompletionNote(title: "倒垃圾", durationMinutes: nil, coins: 15)
        ) {}
    }
}
