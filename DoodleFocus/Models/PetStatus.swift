import Foundation
import SwiftData

// MARK: - SwiftData Schema 變更紀錄
//
// 本 @Model 至今為止都走 SwiftData 的「自動輕量遷移」（lightweight migration）路線，
// 也就是只要新欄位都有預設值、沒有變更既有欄位的型別或刪除欄位，SwiftData 就能直接對應舊資料。
//
// 變更歷程：
//   v1（初版）： mood, exp, coins, lastFocusDate
//   v1.1：    + ownedItemIDs: [String] = []
//   v1.2：    + streakDays: Int = 0, lastStreakDate: Date? = nil
//   v1.3（Stage 6-Pre）: + ownedPetIDs: [String] = [], activePetID: String? = nil
//
// 出貨前測試提醒：
//   1. 在 TestFlight 前，必須在一台保有 v1.2 以前資料的裝置上直接升級安裝一次，
//      確認 mood / exp / coins / streak 等欄位完整保留，且 ownedPetIDs 為空陣列（會由 PetService.ensureStarterPet 補上初始寵物）。
//   2. 若未來需要變更既有欄位型別（例如把 mood 從 Int 改成 Double）或刪除欄位，
//      自動輕量遷移將不再適用，需要改用 VersionedSchema + MigrationPlan 做 custom migration，
//      並把舊版本的 PetStatus 結構保留在 schema enum 內。
//   3. 若擔心出貨風險，可以現在就導入 VersionedSchema：把現在的 PetStatus 命名為 PetStatusSchemaV1.PetStatus，
//      未來任何變更都通過明確版號管理，比依賴自動遷移更安全。

@Model
final class PetStatus {

    var mood: Int = 80              // 0~100，預設 80
    var coins: Int = 0              // 金幣：專注每分鐘 +2，任務完成 +15
    var lastFocusDate: Date = Date()
    var ownedItemIDs: [String] = []    // 已購裝飾品（帽飾/配件/食物/裝飾）ID 清單
    var ownedPetIDs: [String] = []     // 已擁有的夥伴 ID 清單（與裝飾品分開以提升型別清晰度）
    var activePetID: String? = nil     // 目前使用中的夥伴 ID；nil 表示尚未選擇（PetService 啟動時會補上初始夥伴）
    var customName: String = ""        // 使用者替目前夥伴取的暱稱；空字串時顯示 catalog 名稱
    /// R3 / Q3：目前裝備中的飾品 ID 清單（全寵物共用，單一陣列）
    var equippedItemIDs: [String] = []
    var totalFocusMinutes: Int = 0     // 累積專注分鐘數，用於寵物頁等級與累積專注資訊

    // MARK: - Streak (連勝專注天數)

    /// 目前連續專注天數（至少完成一次 focus session）
    var streakDays: Int = 0
    /// 上一次「完成專注」被記入 streak 的日期（日粒度）
    var lastStreakDate: Date? = nil

    // MARK: - 待辦完成每日上限（原子帳本）

    /// 當日帳本日期 key（yyyy-M-d）；與金幣同一 model，確保發獎與記帳同一次 save 提交。
    var taskRewardDayKey: String = ""
    /// 當日已透過「待辦完成」發出的金幣累計。
    var taskRewardCoinsToday: Int = 0

    // MARK: - 專注補發冪等

    /// 最近一次已兌換的專注補發 token。與發獎同一次 save 提交，確保 exactly-once。
    var lastRedeemedRewardID: String = ""

    init() {}

    // MARK: - Mood State

    enum MoodState {
        case happy, normal, sad, disappointed

        var description: String {
            switch self {
            case .happy:        "開心"
            case .normal:       "普通"
            case .sad:          "低落"
            case .disappointed: "失望"
            }
        }

        var workingAnimationName: String {
            switch self {
            case .happy:        "working_happy"
            case .normal:       "working_normal"
            case .sad:          "working_tired"
            case .disappointed: "working_tired"
            }
        }

        var systemImage: String {
            switch self {
            case .happy:        "face.smiling"
            case .normal:       "face.smiling.inverse"
            case .sad:          "cloud.drizzle"
            case .disappointed: "cloud.heavyrain"
            }
        }

        var workingLabel: String {
            switch self {
            case .happy:        "正在努力挖礦 ⛏️"
            case .normal:       "正在認真閱讀 📖"
            case .sad:          "拖著腳步工作... 😔"
            case .disappointed: "有點提不起勁... 💤"
            }
        }
    }

    var moodState: MoodState {
        switch mood {
        case 80...100: .happy
        case 50..<80:  .normal
        case 20..<50:  .sad
        default:       .disappointed
        }
    }

    // MARK: - 時段情境（寵物會對不同時間有不同回饋）

    enum TimeContext {
        case earlyMorning   // 5-8 點：神清氣爽
        case day            // 8-18 點：正常
        case evening        // 18-22 點：充實
        case lateNight      // 22-次日 5 點：擔心你熬夜
    }

    static func currentTimeContext(_ now: Date = Date()) -> TimeContext {
        let hour = Calendar.current.component(.hour, from: now)
        switch hour {
        case 5..<8:   return .earlyMorning
        case 8..<18:  return .day
        case 18..<22: return .evening
        default:      return .lateNight  // 22:00-4:59
        }
    }

    // MARK: - 觸發事件

    func finishWork(durationMinutes: Int) {
        coins += durationMinutes * 2
        totalFocusMinutes += max(0, durationMinutes)
        addMood(+10)
        lastFocusDate = Date()
        registerFocusDay()
    }

    func interruptWork() {
        addMood(-15)
    }

    /// 專注中切換至其他 App 超過緩衝時間 → 輕度懲罰（-5），不等同完全中斷
    func distractedByApp() {
        addMood(-5)
    }

    /// 日期 key（日粒度），供每日上限帳本比對。
    static func dayKey(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return "\(c.year ?? 0)-\(c.month ?? 0)-\(c.day ?? 0)"
    }

    /// 在每日上限內發放「待辦完成」獎勵，並原子地更新當日帳本（跨日自動歸零）。
    /// - 金幣與帳本都改在本 model 上，呼叫端只需一次 `save()` 即同時提交，無 SwiftData/UserDefaults 非原子窗口。
    /// - 僅在實際發出金幣（grant > 0）時加心情，避免達上限後仍能靠重複完成刷心情。
    /// - Returns: 實際發出的金幣（0 = 已達當日上限）。
    func grantTaskRewardWithinDailyCap(cap: Int, perTask: Int, now: Date = Date()) -> Int {
        let key = Self.dayKey(now)
        if taskRewardDayKey != key {
            taskRewardDayKey = key
            taskRewardCoinsToday = 0
        }
        let remaining = max(0, cap - taskRewardCoinsToday)
        let grant = min(perTask, remaining)
        guard grant > 0 else { return 0 }
        coins += grant
        taskRewardCoinsToday += grant
        addMood(+10)
        return grant
    }

    // MARK: - Streak 計算

    /// 每完成一次專注後呼叫。處理連勝日數：
    /// - 同一天重複完成：不增加
    /// - 昨天的 streak 延續到今天：+1
    /// - 中斷後重啟：重設為 1
    func registerFocusDay(now: Date = Date()) {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)

        guard let last = lastStreakDate else {
            streakDays = 1
            lastStreakDate = today
            return
        }

        let lastDay = cal.startOfDay(for: last)
        let dayDiff = cal.dateComponents([.day], from: lastDay, to: today).day ?? 0
        switch dayDiff {
        case 0:
            return                              // 今天已計入
        case 1:
            streakDays += 1                     // 連續
        default:
            streakDays = 1                      // 中斷重新開始
        }
        lastStreakDate = today
    }

    /// 外部查詢今天是否已有 streak 紀錄（用於決定撒嬌語氣是否要「想你」）
    func hasFocusedToday(now: Date = Date()) -> Bool {
        guard let last = lastStreakDate else { return false }
        return Calendar.current.isDate(last, inSameDayAs: now)
    }

    /// 已連續缺席的天數（streak 中斷後，距離上一次 focus 的天數）
    func daysSinceLastFocus(now: Date = Date()) -> Int {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        let lastDay = cal.startOfDay(for: lastFocusDate)
        return max(0, cal.dateComponents([.day], from: lastDay, to: today).day ?? 0)
    }

    // MARK: - App 前景衰減（連續缺席加強版）

    /// 原本是「超過 8 小時每小時 -5」；
    /// 新版邏輯：
    ///   - 同日 8 小時以上未專注 → 每小時 -3（上限 -15）
    ///   - 缺席 1 整天：額外 -10
    ///   - 缺席 2 整天：額外 -20
    ///   - 缺席 3 整天以上：額外 -30（下限 5，寵物仍然會等你）
    ///   - 只要缺席 ≥ 2 天，streak 也會在此時歸零（但 streakDays 只有在 registerFocusDay 時才會重算）
    func applyIdleDecay(now: Date = Date()) {
        let hoursSinceLastFocus = now.timeIntervalSince(lastFocusDate) / 3600
        let daysMissed = daysSinceLastFocus(now: now)

        var delta = 0

        // 當日閒置衰減
        if hoursSinceLastFocus > 8 {
            let hourPenalty = min(15, Int(hoursSinceLastFocus - 8) * 3)
            delta -= hourPenalty
        }

        // 跨日缺席額外懲罰
        switch daysMissed {
        case 0:      break
        case 1:      delta -= 10
        case 2:      delta -= 20
        default:     delta -= 30
        }

        guard delta < 0 else { return }
        let newMood = max(5, mood + delta)  // 下限 5 – 仍保留「還有一絲希望」
        mood = newMood

        // 一旦超過 1 天沒專注，streak 視為中斷
        if daysMissed >= 2 {
            streakDays = 0
        }
    }

    // MARK: - Private

    private func addMood(_ delta: Int) {
        mood = min(100, max(0, mood + delta))
    }
}
