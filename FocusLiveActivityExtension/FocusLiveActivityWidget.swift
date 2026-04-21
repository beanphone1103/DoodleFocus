import ActivityKit
import WidgetKit
import SwiftUI

// FocusLiveActivityWidget — 由 FocusLiveActivityExtensionBundle 統一管理，不使用 @main

struct FocusLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: FocusActivityAttributes.self) { context in
            // 鎖屏 Banner
            LockScreenLiveActivityView(context: context)
                .activityBackgroundTint(Color.black.opacity(0.75))
        } dynamicIsland: { context in
            DynamicIsland {
                // Expanded（長按展開）
                DynamicIslandExpandedRegion(.leading) {
                    ExpandedLeadingView(state: context.state)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    ExpandedTrailingView(state: context.state)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    ExpandedBottomView(
                        state: context.state,
                        title: context.attributes.sessionTitle
                    )
                }
            } compactLeading: {
                // 方案 B：寵物頭像
                CompactPetAvatarView(moodValue: context.state.moodValue)
            } compactTrailing: {
                // 計時剩餘
                Text(timerText(context.state.timeRemaining))
                    .font(.system(.caption, design: .monospaced).bold())
                    .foregroundStyle(.white)
            } minimal: {
                CompactPetAvatarView(moodValue: context.state.moodValue)
            }
            .keylineTint(moodColor(context.state.moodValue))
        }
    }
}

// MARK: - Compact Pet Avatar（方案 B）

private struct CompactPetAvatarView: View {
    let moodValue: Int

    var body: some View {
        ZStack {
            Circle()
                .fill(moodColor(moodValue).opacity(0.3))
            Image(systemName: "pawprint.fill")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(moodColor(moodValue))
        }
        .frame(width: 24, height: 24)
    }
}

// MARK: - Expanded Views（方案 Y）

private struct ExpandedLeadingView: View {
    let state: FocusActivityAttributes.ContentState

    var body: some View {
        HStack(spacing: 6) {
            ZStack {
                Circle()
                    .fill(moodColor(state.moodValue).opacity(0.25))
                Image(systemName: "pawprint.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(moodColor(state.moodValue))
            }
            .frame(width: 32, height: 32)

            VStack(alignment: .leading, spacing: 2) {
                Text(moodLabel(state.moodValue))
                    .font(.caption2.bold())
                    .foregroundStyle(moodColor(state.moodValue))
                Text("努力中")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.leading, 4)
    }
}

private struct ExpandedTrailingView: View {
    let state: FocusActivityAttributes.ContentState

    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            Text(timerText(state.timeRemaining))
                .font(.system(.title3, design: .monospaced).bold())
                .foregroundStyle(.white)
            Text("剩餘")
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(.trailing, 4)
    }
}

private struct ExpandedBottomView: View {
    let state: FocusActivityAttributes.ContentState
    let title: String

    var body: some View {
        VStack(spacing: 6) {
            // 進度條
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.white.opacity(0.15))
                    Capsule()
                        .fill(moodColor(state.moodValue))
                        .frame(width: geo.size.width * state.progress)
                }
            }
            .frame(height: 4)

            // 預告獎勵（方案 Y 核心）
            HStack(spacing: 12) {
                Label("EXP +\(state.estimatedExpReward)", systemImage: "sparkles")
                    .font(.caption2)
                    .foregroundStyle(.purple)
                Label("金幣 +\(state.estimatedCoinsReward)", systemImage: "dollarsign.circle.fill")
                    .font(.caption2)
                    .foregroundStyle(.yellow)
                Spacer()
                Text(title)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
            }
        }
        .padding(.horizontal, 4)
        .padding(.bottom, 4)
    }
}

// MARK: - Lock Screen Banner

private struct LockScreenLiveActivityView: View {
    let context: ActivityViewContext<FocusActivityAttributes>

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(moodColor(context.state.moodValue).opacity(0.25))
                Image(systemName: "pawprint.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(moodColor(context.state.moodValue))
            }
            .frame(width: 44, height: 44)

            VStack(alignment: .leading, spacing: 4) {
                Text(context.attributes.sessionTitle)
                    .font(.subheadline.bold())
                    .foregroundStyle(.white)
                ProgressView(value: context.state.progress)
                    .tint(moodColor(context.state.moodValue))
            }

            Spacer()

            Text(timerText(context.state.timeRemaining))
                .font(.system(.title2, design: .monospaced).bold())
                .foregroundStyle(.white)
        }
        .padding(16)
    }
}

// MARK: - Helpers

private func timerText(_ seconds: TimeInterval) -> String {
    let s = max(0, Int(seconds))
    return String(format: "%02d:%02d", s / 60, s % 60)
}

private func moodColor(_ moodValue: Int) -> Color {
    switch moodValue {
    case 80...100: return .yellow
    case 50..<80:  return .green
    case 20..<50:  return .blue
    default:       return .gray
    }
}

private func moodLabel(_ moodValue: Int) -> String {
    switch moodValue {
    case 80...100: return "開心"
    case 50..<80:  return "普通"
    case 20..<50:  return "低落"
    default:       return "失望"
    }
}
