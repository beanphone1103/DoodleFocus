//
//  FocusLiveActivityExtension.swift
//  FocusLiveActivityExtension
//
//  主畫面 Widget：顯示夥伴心情 + 待辦清單（小、中尺寸）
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
        // 此處再排程一小時後重抓做為兜底（防止 widget 長期不刷新）。
        let nextReload = Date().addingTimeInterval(60 * 60)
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
                    .containerBackground(.fill.tertiary, for: .widget)
            } else {
                FocusWidgetView(entry: entry)
                    .padding()
                    .background()
            }
        }
        .configurationDisplayName("DoodleFocus 夥伴")
        .description("顯示夥伴心情與最近待辦。")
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

// MARK: - Small Layout

private struct SmallLayoutView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                PetAvatarBadge(pet: snapshot.pet, size: 28)
                VStack(alignment: .leading, spacing: 1) {
                    Text(snapshot.pet.moodLabel)
                        .font(.caption.bold())
                        .foregroundStyle(WidgetColor.mood(snapshot.pet.moodValue))
                    Text("\(snapshot.pet.moodValue) / 100")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
            }

            Divider().opacity(0.4)

            if snapshot.todos.isEmpty {
                EmptyStateView(compact: true)
                Spacer(minLength: 0)
            } else {
                let visible = snapshot.todos.prefix(2)
                ForEach(Array(visible)) { todo in
                    TodoRowView(todo: todo, compact: true)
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

// MARK: - Medium Layout

private struct MediumLayoutView: View {
    let snapshot: WidgetSnapshot

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            // 左側：寵物資訊
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    PetAvatarBadge(pet: snapshot.pet, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(snapshot.pet.moodLabel)
                            .font(.subheadline.bold())
                            .foregroundStyle(WidgetColor.mood(snapshot.pet.moodValue))
                        Text("夥伴心情")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                MoodMeter(value: snapshot.pet.moodValue)

                Text("\(snapshot.pet.moodValue) / 100")
                    .font(.caption2)
                    .foregroundStyle(.secondary)

                Spacer(minLength: 0)
            }
            .frame(width: 120, alignment: .leading)

            Divider()

            // 右側：待辦清單
            VStack(alignment: .leading, spacing: 6) {
                Text("待辦")
                    .font(.caption2.bold())
                    .foregroundStyle(.secondary)

                if snapshot.todos.isEmpty {
                    EmptyStateView(compact: false)
                    Spacer(minLength: 0)
                } else {
                    let visible = snapshot.todos.prefix(4)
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
                .font(.system(size: size * 0.5, weight: .semibold))
                .foregroundStyle(WidgetColor.mood(pet.moodValue))
        }
        .frame(width: size, height: size)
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

// MARK: - 顏色 Helpers

private enum WidgetColor {
    static func mood(_ value: Int) -> Color {
        switch value {
        case 80...100: return .yellow
        case 50..<80:  return .green
        case 20..<50:  return .blue
        default:       return .gray
        }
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
