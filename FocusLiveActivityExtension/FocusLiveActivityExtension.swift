//
//  FocusLiveActivityExtension.swift
//  FocusLiveActivityExtension
//
//  主畫面 Widget：以夥伴情緒、連勝天數與撒嬌文案為視覺主軸（Duolingo 風格）
//

import WidgetKit
import SwiftUI

// MARK: - Timeline Entry

struct FocusWidgetEntry: TimelineEntry {
    let date: Date
    let snapshot: WidgetSnapshot
}

// MARK: - Provider

struct FocusWidgetProvider: TimelineProvider {

    func placeholder(in context: Context) -> FocusWidgetEntry {
        FocusWidgetEntry(date: Date(), snapshot: .placeholder)
    }

    func getSnapshot(in context: Context, completion: @escaping (FocusWidgetEntry) -> Void) {
        let snapshot = WidgetDataStore.load() ?? .placeholder
        completion(FocusWidgetEntry(date: Date(), snapshot: snapshot))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<FocusWidgetEntry>) -> Void) {
        let snapshot = WidgetDataStore.load() ?? .placeholder
        let entry = FocusWidgetEntry(date: Date(), snapshot: snapshot)

        // 主 App 會在 SwiftData 改變時主動 reloadAllTimelines；
        // 此處再排程 30 分鐘後重抓做為兜底（情境語句會隨時段更新）。
        let nextReload = Date().addingTimeInterval(30 * 60)
        completion(Timeline(entries: [entry], policy: .after(nextReload)))
    }
}

// MARK: - Widget

struct FocusLiveActivityExtension: Widget {
    let kind: String = "FocusLiveActivityExtension"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: FocusWidgetProvider()) { entry in
            if #available(iOS 17.0, *) {
                FocusWidgetView(entry: entry)
                    .containerBackground(
                        WidgetColor.softBackground(entry.snapshot.pet.moodValue),
                        for: .widget
                    )
            } else {
                FocusWidgetView(entry: entry)
                    .padding()
                    .background()
            }
        }
        .configurationDisplayName("DoodleFocus 夥伴")
        .description("顯示夥伴心情、連勝天數與待辦。")
        .supportedFamilies([.systemSmall, .systemMedium])
    }
}

// MARK: - Root View Switcher

private struct FocusWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: FocusWidgetEntry

    var body: some View {
        switch family {
        case .systemMedium:
            MediumLayoutView(snapshot: entry.snapshot)
        default:
            SmallLayoutView(snapshot: entry.snapshot)
        }
    }
}

// MARK: - Small Layout（寵物主視覺）

private struct SmallLayoutView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 10) {
                PetAvatarBadge(pet: snapshot.pet, size: 44)
                Spacer(minLength: 0)
                StreakBadge(streakDays: snapshot.pet.streakDays, compact: true)
            }

            Text(petSpeakLine(snapshot.pet))
                .font(.caption.bold())
                .lineLimit(3)
                .minimumScaleFactor(0.8)
                .foregroundStyle(.primary)

            Spacer(minLength: 0)

            // 一小行 subtitle：狀態標籤
            Text(statusSubtitle(snapshot.pet))
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
    }
}

// MARK: - Medium Layout（寵物 + 下一個待辦 + 進度）

private struct MediumLayoutView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // 左側：寵物 + 撒嬌 + streak
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    PetAvatarBadge(pet: snapshot.pet, size: 48)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(snapshot.pet.moodLabel)
                            .font(.subheadline.bold())
                            .foregroundStyle(WidgetColor.mood(snapshot.pet.moodValue))
                        StreakBadge(streakDays: snapshot.pet.streakDays, compact: false)
                    }
                }

                Text(petSpeakLine(snapshot.pet))
                    .font(.caption.bold())
                    .lineLimit(3)
                    .minimumScaleFactor(0.85)
                    .foregroundStyle(.primary)

                MoodMeter(value: snapshot.pet.moodValue)

                Spacer(minLength: 0)
            }
            .frame(width: 130, alignment: .leading)

            Divider()

            // 右側：下一個待辦清單
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("待辦")
                        .font(.caption2.bold())
                        .foregroundStyle(.secondary)
                    Spacer()
                    if snapshot.pet.hasFocusedToday {
                        Label("今日已專注", systemImage: "checkmark.seal.fill")
                            .font(.caption2)
                            .labelStyle(.titleAndIcon)
                            .foregroundStyle(.green)
                    }
                }

                if snapshot.todos.isEmpty {
                    EmptyStateView(compact: false)
                    Spacer(minLength: 0)
                } else {
                    let visible = snapshot.todos.prefix(3)
                    ForEach(Array(visible)) { todo in
                        TodoRowView(todo: todo, compact: false)
                    }
                    if snapshot.todos.count > visible.count {
                        Text("+ \(snapshot.todos.count - visible.count) 個待辦")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}

// MARK: - Pieces

private struct PetAvatarBadge: View {
    let pet: WidgetPetSnapshot
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .fill(WidgetColor.mood(pet.moodValue).opacity(0.25))
            Image(systemName: pet.systemImageName)
                .font(.system(size: size * 0.55, weight: .semibold))
                .foregroundStyle(WidgetColor.mood(pet.moodValue))
        }
        .frame(width: size, height: size)
    }
}

private struct StreakBadge: View {
    let streakDays: Int
    let compact: Bool

    private var baseFont: Font { compact ? .caption2 : .caption }

    var body: some View {
        if streakDays <= 0 {
            // 無連勝時顯示鼓勵
            HStack(spacing: 2) {
                Image(systemName: "sparkles")
                    .font(.caption2)
                Text("今天開始")
                    .font(.caption2.bold())
            }
            .foregroundStyle(.secondary)
        } else {
            HStack(spacing: 2) {
                Text("🔥")
                    .font(baseFont)
                Text("\(streakDays)")
                    .font(baseFont.bold())
                    .foregroundStyle(.orange)
                if !compact {
                    Text("天")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                Capsule()
                    .fill(Color.orange.opacity(0.15))
            )
        }
    }
}

private struct MoodMeter: View {
    let value: Int

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.secondary.opacity(0.2))
                Capsule()
                    .fill(WidgetColor.mood(value))
                    .frame(width: geo.size.width * progress)
            }
        }
        .frame(height: 5)
    }

    private var progress: CGFloat {
        let clamped = max(0, min(100, value))
        return CGFloat(clamped) / 100
    }
}

private struct TodoRowView: View {
    let todo: WidgetTodoItem
    let compact: Bool

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(WidgetColor.priority(todo.priority))
                .frame(width: 6, height: 6)

            Text(todo.title)
                .font(compact ? .caption2 : .caption)
                .lineLimit(1)
                .foregroundStyle(.primary)

            Spacer(minLength: 4)

            if !compact, let due = todo.dueDate {
                Text(due, format: .dateTime.month().day())
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }
}

private struct EmptyStateView: View {
    let compact: Bool

    var body: some View {
        HStack(spacing: 4) {
            Text("🎉")
            Text("今日無待辦")
                .font(compact ? .caption2 : .caption)
                .foregroundStyle(.secondary)
        }
    }
}

// MARK: - 語句 & 顏色 Helpers

/// Widget 顯示撒嬌文案：優先用 snapshot 內已產好的文案，沒有再即時 fallback
private func petSpeakLine(_ pet: WidgetPetSnapshot) -> String {
    if !pet.petLineBody.isEmpty { return pet.petLineBody }
    if !pet.petLineTitle.isEmpty { return pet.petLineTitle }
    let mood = PetMoodBucket.from(moodValue: pet.moodValue)
    let tc = PetTimeContext(rawValue: pet.timeContext) ?? .day
    let line = PetPersonality.line(
        mood: mood,
        situation: .widgetIdle,
        timeContext: tc,
        streakDays: pet.streakDays
    )
    return line.line
}

private func statusSubtitle(_ pet: WidgetPetSnapshot) -> String {
    if pet.hasFocusedToday { return "今天已專注 ✓" }
    if pet.daysSinceLastFocus >= 1 { return "已 \(pet.daysSinceLastFocus) 天沒見你" }
    if pet.streakDays >= 2 { return "連勝 \(pet.streakDays) 天 🔥" }
    return "點我一起專注"
}

private enum WidgetColor {
    static func mood(_ value: Int) -> Color {
        switch value {
        case 80...100: return .yellow
        case 50..<80:  return .green
        case 20..<50:  return .blue
        default:       return .gray
        }
    }

    static func softBackground(_ value: Int) -> Color {
        mood(value).opacity(0.12)
    }

    static func priority(_ priority: Int) -> Color {
        switch priority {
        case 0: return .gray
        case 2: return .red
        default: return .orange
        }
    }
}

// MARK: - Previews

#if DEBUG
@available(iOS 17.0, *)
#Preview("Small", as: .systemSmall) {
    FocusLiveActivityExtension()
} timeline: {
    FocusWidgetEntry(date: .now, snapshot: .placeholder)
}

@available(iOS 17.0, *)
#Preview("Medium", as: .systemMedium) {
    FocusLiveActivityExtension()
} timeline: {
    FocusWidgetEntry(date: .now, snapshot: .placeholder)
}
#endif
