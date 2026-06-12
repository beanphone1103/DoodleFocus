import Foundation

#if canImport(FoundationModels)
import FoundationModels
#endif

@MainActor
@Observable
final class PetSpeechService {
    private(set) var line: String = "我在這裡陪你慢慢開始。"
    private(set) var isGenerating: Bool = false
    private(set) var isUsingAppleAI: Bool = false

    /// 除錯用：記錄 Foundation Models 最近一次的可用性判定結果（DEBUG 畫面顯示）。
    private(set) var availabilityReason: String = "尚未檢查"

    /// 專注完成高光時刻的台詞（與日常 idle `line` 分離，避免互相覆蓋）。
    private(set) var celebrationLine: String = ""
    /// 慶祝台詞是否來自 Apple Intelligence（供 UI 標示「✨ 即時生成」用）。
    private(set) var celebrationIsUsingAppleAI: Bool = false

    @ObservationIgnored
    private var refreshTask: Task<Void, Never>?
    @ObservationIgnored
    private var fallbackCounter: Int = 0
    @ObservationIgnored
    private var celebrationTask: Task<Void, Never>?
    @ObservationIgnored
    private var celebrationCounter: Int = 0

    func refresh(
        petName: String,
        moodValue: Int,
        streakDays: Int,
        openTaskCount: Int,
        todayFocusMinutes: Int,
        isWorking: Bool
    ) {
        refreshTask?.cancel()
        fallbackCounter += 1

        let fallback = fallbackLine(
            moodValue: moodValue,
            streakDays: streakDays,
            openTaskCount: openTaskCount,
            todayFocusMinutes: todayFocusMinutes,
            isWorking: isWorking
        )
        line = fallback
        isUsingAppleAI = false

        refreshTask = Task { [weak self] in
            guard let self else { return }
            await self.generateAppleAILineIfAvailable(
                petName: petName,
                moodValue: moodValue,
                streakDays: streakDays,
                openTaskCount: openTaskCount,
                todayFocusMinutes: todayFocusMinutes,
                isWorking: isWorking,
                fallback: fallback
            )
        }
    }

    private func fallbackLine(
        moodValue: Int,
        streakDays: Int,
        openTaskCount: Int,
        todayFocusMinutes: Int,
        isWorking: Bool
    ) -> String {
        if isWorking {
            let pool = [
                "我會安靜陪你，把這一段完成。",
                "先不用想太多，只看眼前這一小段。",
                "呼吸一下，我們把時間守好。",
                "這段專注已經開始了，先不要急著切走。",
                "把注意力放回來，我陪你守住這幾分鐘。"
            ]
            return pool[fallbackCounter % pool.count]
        }

        if todayFocusMinutes == 0 {
            let pool = openTaskCount > 0 ? [
                "今天先挑一件待辦，專注一下下就好。",
                "要不要從最小的一件事開始？",
                "今天還沒開始，我陪你開第一段。",
                "點一個待辦，設定時間後就能開始。",
                "先用五分鐘處理一件小事吧。"
            ] : [
                "今天先來一段短短的專注吧。",
                "要不要先用 25 分鐘暖身？",
                "先開始一下下，今天就會動起來。",
                "沒有待辦也沒關係，先專注一小段。",
                "今天的第一段，可以從五分鐘開始。"
            ]
            return pool[fallbackCounter % pool.count]
        }

        if openTaskCount > 0 {
            let pool = [
                "今天已經有進度了，再挑一件就好。",
                "待辦還在排隊，我們慢慢清。",
                "要不要看一下下一件小任務？",
                "點待辦設定時間，就能把它變成專注。",
                "下一件事不用大，能開始就很好。"
            ]
            return pool[fallbackCounter % pool.count]
        }

        let mood = PetMoodBucket.from(moodValue: moodValue)
        let line = PetPersonality.line(
            mood: mood,
            situation: .widgetIdle,
            timeContext: currentPetTimeContext(),
            streakDays: streakDays,
            // 用 fallbackCounter 當輪替種子：每次 refresh（含點擊寵物）都換下一句，
            // 不再被預設的「每 10 分鐘」時間種子卡住。
            pickSeed: fallbackCounter
        )
        return line.line
    }

    private func currentPetTimeContext(now: Date = Date()) -> PetTimeContext {
        let hour = Calendar.current.component(.hour, from: now)
        switch hour {
        case 5..<8: return .earlyMorning
        case 8..<18: return .day
        case 18..<22: return .evening
        default: return .lateNight
        }
    }

    private func generateAppleAILineIfAvailable(
        petName: String,
        moodValue: Int,
        streakDays: Int,
        openTaskCount: Int,
        todayFocusMinutes: Int,
        isWorking: Bool,
        fallback: String
    ) async {
#if canImport(FoundationModels)
        guard #available(iOS 26.0, *) else {
            availabilityReason = "iOS < 26（此裝置不支援）"
            return
        }

        let model = SystemLanguageModel.default
        switch model.availability {
        case .available:
            availabilityReason = "available ✅"
        case .unavailable(let reason):
            availabilityReason = "unavailable：\(reason)"
            return
        @unknown default:
            availabilityReason = "unavailable：未知狀態"
            return
        }

        isGenerating = true
        defer { isGenerating = false }

        do {
            let mood = PetMoodBucket.from(moodValue: moodValue).label
            let instructions = """
            你是 DoodleFocus 裡的小熊夥伴。你的任務是用繁體中文對使用者說一句很短、溫柔、可愛但不幼稚的陪伴話。
            語氣像專注 App 的寵物，不要像客服，不要解釋功能，不要使用 emoji，不要超過 28 個中文字。
            如果今日專注是 0 分鐘，請自然提醒今天可以先專注一小段。
            如果有未完成待辦，請自然提醒可以挑一件小任務。
            """
            let prompt = """
            寵物名字：\(petName)
            心情：\(mood)
            今日專注：\(todayFocusMinutes) 分鐘
            未完成待辦：\(openTaskCount) 件
            連續專注：\(streakDays) 天
            是否正在專注：\(isWorking ? "是" : "否")
            請產生一句寵物主動說的話。
            """
            // 失敗自動重試一次：模型剛喚醒（ModelManagerError 1026 等暫時性失敗）時，
            // 隔一小段再試常能成功。仍失敗則靜默退回 fallback。
            var lastError: Error?
            for attempt in 1...2 {
                if Task.isCancelled { return }
                do {
                    let session = LanguageModelSession(instructions: instructions)
                    let response = try await session.respond(
                        to: prompt,
                        options: GenerationOptions(temperature: 0.6, maximumResponseTokens: 80)
                    )
                    let cleaned = sanitize(response.content)
                    guard !Task.isCancelled, !cleaned.isEmpty else {
                        availabilityReason = "available 但回傳空字串"
                        return
                    }
                    line = cleaned
                    isUsingAppleAI = true
                    availabilityReason = "available ✅（已生成）"
                    return
                } catch {
                    lastError = error
                    if attempt == 1 {
                        try? await Task.sleep(for: .seconds(2))
                    }
                }
            }
            throw lastError ?? CancellationError()
        } catch {
            availabilityReason = "respond 失敗：\(error)"
            line = fallback
            isUsingAppleAI = false
        }
#endif
    }

    // MARK: - 完成慶祝台詞（核心迴圈高光時刻）

    /// 專注完成時呼叫：寵物對主人說一句慶祝/感謝的話。
    /// 流程同 idle 台詞——先即時給同步 fallback，再用 Apple Intelligence 生成更貼合、有隨機性的版本。
    /// 寵物正在專注時的 idle `line` 不受影響。
    func celebrate(
        petName: String,
        moodValue: Int,
        streakDays: Int,
        focusedMinutes: Int,
        taskTitle: String?
    ) {
        celebrationTask?.cancel()
        celebrationCounter += 1

        let fallback = celebrationFallbackLine(
            focusedMinutes: focusedMinutes,
            streakDays: streakDays,
            taskTitle: taskTitle
        )
        celebrationLine = fallback
        celebrationIsUsingAppleAI = false

        celebrationTask = Task { [weak self] in
            guard let self else { return }
            await self.generateAppleAICelebrationLine(
                petName: petName,
                moodValue: moodValue,
                streakDays: streakDays,
                focusedMinutes: focusedMinutes,
                taskTitle: taskTitle,
                fallback: fallback
            )
        }
    }

    /// 立即可用的同步慶祝台詞池（依是否有附掛任務 / 連續天數 / 純時長分流）。
    private func celebrationFallbackLine(
        focusedMinutes: Int,
        streakDays: Int,
        taskTitle: String?
    ) -> String {
        if let title = taskTitle, !title.isEmpty {
            let pool = [
                "「\(title)」完成了，我都看在眼裡。",
                "陪你把「\(title)」做完，好有成就感。",
                "這段時間你很專心，「\(title)」搞定了！",
                "「\(title)」收工，剛剛的你很專注。"
            ]
            return pool[celebrationCounter % pool.count]
        }
        if streakDays >= 2 {
            let pool = [
                "連續 \(streakDays) 天了，我們真的有在前進。",
                "又守住一段，連續 \(streakDays) 天，好棒。",
                "謝謝你今天也回來陪我，第 \(streakDays) 天了。"
            ]
            return pool[celebrationCounter % pool.count]
        }
        let pool = [
            "謝謝你陪我專注了 \(focusedMinutes) 分鐘。",
            "這 \(focusedMinutes) 分鐘你很努力，我都感覺到了。",
            "完成了！剛剛那 \(focusedMinutes) 分鐘很踏實。",
            "辛苦了，我們一起把這段時間守好了。"
        ]
        return pool[celebrationCounter % pool.count]
    }

    /// 用 Apple Intelligence 生成「貼合此次專注情境」的慶祝台詞；不可用時靜默保留 fallback。
    private func generateAppleAICelebrationLine(
        petName: String,
        moodValue: Int,
        streakDays: Int,
        focusedMinutes: Int,
        taskTitle: String?,
        fallback: String
    ) async {
#if canImport(FoundationModels)
        guard #available(iOS 26.0, *) else { return }

        let model = SystemLanguageModel.default
        guard model.isAvailable else { return }

        isGenerating = true
        defer { isGenerating = false }

        do {
            let mood = PetMoodBucket.from(moodValue: moodValue).label
            let instructions = """
            你是 DoodleFocus 裡名叫「\(petName)」的專注夥伴寵物。使用者剛完成一段專注，你要用繁體中文對你的主人說一句很短、溫柔、可愛但不幼稚的慶祝或感謝的話。
            語氣像陪伴在身邊的寵物，不要像客服，不要解釋功能，不要使用 emoji，不要超過 26 個中文字。
            重點是讓使用者感覺「被這隻寵物的陪伴所肯定」，每次的措辭都要有一點不一樣。
            """
            var promptLines = [
                "寵物名字：\(petName)",
                "心情：\(mood)",
                "剛完成的專注時間：\(focusedMinutes) 分鐘",
                "連續專注：\(streakDays) 天"
            ]
            if let title = taskTitle, !title.isEmpty {
                promptLines.append("剛完成的任務：\(title)")
            }
            promptLines.append("請產生一句寵物對使用者說的慶祝話。")
            let prompt = promptLines.joined(separator: "\n")

            let session = LanguageModelSession(instructions: instructions)
            let response = try await session.respond(
                to: prompt,
                options: GenerationOptions(temperature: 0.9, maximumResponseTokens: 48)
            )
            let cleaned = sanitize(response.content)
            guard !Task.isCancelled, !cleaned.isEmpty else { return }
            celebrationLine = cleaned
            celebrationIsUsingAppleAI = true
        } catch {
            celebrationLine = fallback
            celebrationIsUsingAppleAI = false
        }
#endif
    }

    private func sanitize(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\"", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
