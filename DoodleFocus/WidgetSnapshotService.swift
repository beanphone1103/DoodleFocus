import Foundation
import SwiftData
import WidgetKit
import os.log

/// 負責把主 App 的 SwiftData 狀態打包為 `WidgetSnapshot`，
/// 寫入 App Group 共用 UserDefaults，並要求 WidgetCenter 重載 timeline。
///
/// 觸發時機：
///   - init 時先 refresh 一次
///   - 任意 ModelContext.didSave 觸發
///   - 外部可呼叫 refresh()（例如 App 回前景時）
@MainActor
@Observable
final class WidgetSnapshotService {

    /// Medium widget 最多顯示 4 個，預留第 5 個以便判斷「還有更多」。
    static let todoFetchLimit = 5

    @ObservationIgnored private let modelContext: ModelContext
    @ObservationIgnored private static let logger = Logger(subsystem: "name.ben.DoodleFocus", category: "WidgetSnapshot")
    @ObservationIgnored private var debounceTask: Task<Void, Never>? = nil

    init(modelContainer: ModelContainer) {
        self.modelContext = ModelContext(modelContainer)
        observeContextChanges()
        refresh()
    }

    // MARK: - Public

    func refresh() {
        let todos = fetchTopTodos()
        let pet = fetchPetSnapshot()
        let snapshot = WidgetSnapshot(pet: pet, todos: todos)
        WidgetDataStore.save(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
        Self.logger.debug("Widget snapshot refreshed (\(todos.count) todos, mood \(pet.moodValue), streak \(pet.streakDays))")
    }

    // MARK: - Observation

    private func observeContextChanges() {
        NotificationCenter.default.addObserver(
            forName: ModelContext.didSave,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.scheduleDebounceRefresh()
            }
        }
    }

    // 0.5 秒 Debounce：合併短時間內的多次 didSave，避免高頻磁碟寫入
    private func scheduleDebounceRefresh() {
        debounceTask?.cancel()
        debounceTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled { refresh() }
        }
    }

    // MARK: - Fetching

    private func fetchTopTodos() -> [WidgetTodoItem] {
        var descriptor = FetchDescriptor<TodoTask>(
            predicate: #Predicate { !$0.isCompleted },
            sortBy: [
                SortDescriptor(\.dueDate, order: .forward),
                SortDescriptor(\.priority, order: .reverse),
                SortDescriptor(\.createdAt, order: .reverse)
            ]
        )
        descriptor.fetchLimit = Self.todoFetchLimit

        do {
            let tasks = try modelContext.fetch(descriptor)
            return tasks.map {
                WidgetTodoItem(
                    id: $0.id,
                    title: $0.title,
                    dueDate: $0.dueDate,
                    priority: $0.priority,
                    isCompleted: $0.isCompleted
                )
            }
        } catch {
            Self.logger.error("Fetch todos failed: \(error.localizedDescription, privacy: .public)")
            return []
        }
    }

    private func fetchPetSnapshot() -> WidgetPetSnapshot {
        let descriptor = FetchDescriptor<PetStatus>()
        let pet = (try? modelContext.fetch(descriptor).first) ?? PetStatus()

        let now = Date()
        let daysMissed = pet.daysSinceLastFocus(now: now)
        let focusedToday = pet.hasFocusedToday(now: now)
        let timeContext = PetTimeContext.now(now)
        let moodBucket = PetMoodBucket.from(moodValue: pet.mood)

        let situation: PetSituation = {
            if daysMissed >= 1 { return .widgetMissed(days: daysMissed) }
            if focusedToday { return .widgetFocusedToday }
            if pet.streakDays >= 1 { return .widgetStreakAlive }
            return .widgetIdle
        }()

        let line = PetPersonality.line(
            mood: moodBucket,
            situation: situation,
            timeContext: timeContext,
            streakDays: pet.streakDays
        )

        return WidgetPetSnapshot(
            moodValue: pet.mood,
            moodLabel: pet.moodState.description,
            systemImageName: pet.moodState.systemImage,
            streakDays: pet.streakDays,
            daysSinceLastFocus: daysMissed,
            hasFocusedToday: focusedToday,
            timeContext: timeContext.rawValue,
            petLineTitle: line.title,
            petLineBody: line.body
        )
    }
}
