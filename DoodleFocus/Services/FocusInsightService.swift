import Foundation

#if canImport(FoundationModels)
import FoundationModels
#endif

struct FocusInsightSummary: Equatable {
    let todayMinutes: Int
    let sevenDayMinutes: Int
    let completedSessions: Int
    let completionRate: Double
    let bestDayLabel: String
    let bestDayMinutes: Int
    let openTaskCount: Int
    let streakDays: Int
}

@MainActor
@Observable
final class FocusInsightService {
    private(set) var insight: String = "完成一小段也算數，先讓今天有一個清楚的開始。"
    private(set) var isGenerating: Bool = false
    private(set) var isUsingAppleAI: Bool = false

    @ObservationIgnored
    private var refreshTask: Task<Void, Never>?

    func refresh(summary: FocusInsightSummary) {
        refreshTask?.cancel()

        let fallback = fallbackInsight(summary: summary)
        insight = fallback
        isUsingAppleAI = false

        refreshTask = Task { [weak self] in
            guard let self else { return }
            await self.generateAppleAIInsightIfAvailable(summary: summary, fallback: fallback)
        }
    }

    private func fallbackInsight(summary: FocusInsightSummary) -> String {
        if summary.sevenDayMinutes == 0 {
            return "這週還在暖身，先完成一段短專注，讓圖表長出第一格。"
        }

        if summary.todayMinutes == 0 {
            return "這週最佳是\(summary.bestDayLabel) \(summary.bestDayMinutes) 分鐘，今天先補上一小段就好。"
        }

        if summary.completionRate >= 0.85 {
            return "完成率很穩，今天已累積 \(summary.todayMinutes) 分鐘，可以收個漂亮尾巴。"
        }

        if summary.openTaskCount > 0 {
            return "今天已有 \(summary.todayMinutes) 分鐘，下一步挑一件小待辦清掉就好。"
        }

        return "這週累積 \(summary.sevenDayMinutes) 分鐘，保持現在的節奏就很漂亮。"
    }

    private func generateAppleAIInsightIfAvailable(summary: FocusInsightSummary, fallback: String) async {
#if canImport(FoundationModels)
        guard #available(iOS 26.0, *) else { return }

        let model = SystemLanguageModel.default
        guard model.isAvailable else { return }

        isGenerating = true
        defer { isGenerating = false }

        do {
            let instructions = """
            你是 DoodleFocus 的專注洞察助手。請用繁體中文產生一句很短、溫柔、具體的專注建議。
            不要像客服，不要說明功能，不要使用 emoji，不要超過 34 個中文字。
            只根據輸入數字回應，避免醫療或心理診斷。
            """
            let prompt = """
            今日專注：\(summary.todayMinutes) 分鐘
            七日專注：\(summary.sevenDayMinutes) 分鐘
            完成 session：\(summary.completedSessions) 次
            完成率：\(Int(summary.completionRate * 100))%
            最佳日：\(summary.bestDayLabel) \(summary.bestDayMinutes) 分鐘
            未完成待辦：\(summary.openTaskCount) 件
            連續專注：\(summary.streakDays) 天
            請產生一句首頁洞察。
            """
            let session = LanguageModelSession(instructions: instructions)
            let response = try await session.respond(
                to: prompt,
                options: GenerationOptions(temperature: 0.55, maximumResponseTokens: 56)
            )
            let cleaned = sanitize(response.content)
            guard !Task.isCancelled, !cleaned.isEmpty else { return }
            insight = cleaned
            isUsingAppleAI = true
        } catch {
            insight = fallback
            isUsingAppleAI = false
        }
#endif
    }

    private func sanitize(_ text: String) -> String {
        let cleaned = text
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\"", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard cleaned.count > 42 else { return cleaned }
        return String(cleaned.prefix(42))
    }
}
