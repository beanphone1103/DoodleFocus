import Foundation

// ⚠️ 此檔案需同時屬於「DoodleFocus」與「FocusLiveActivityExtension」兩個 target：
// 在 Xcode 點選本檔 → 右側 File Inspector → Target Membership 兩個都勾選。
//
// PetPersonality 純 struct/enum，不依賴 SwiftData，可供 Widget 與主 App 共用。

// MARK: - Public Types

/// 情境分類（文案觸發點）
public enum PetSituation {
    case widgetIdle            // Widget 日常顯示（沒在專注、沒在缺席）
    case widgetStreakAlive     // Widget 連勝中（streak >= 1 且今天還沒專注）
    case widgetMissed(days: Int) // Widget 連續缺席 N 天
    case widgetFocusedToday    // Widget 今天已專注過
    case notifDailyReminder    // 通知：每日固定提醒
    case notifMissedOneDay     // 通知：缺席 1 天後催促
    case notifMissedTwoDays    // 通知：缺席 2 天後催促（戲劇化）
    case notifMissedThreeDays  // 通知：缺席 3+ 天（終極撒嬌）
    case notifStreakProtect    // 通知：即將失去 streak
}

/// 當下時段
public enum PetTimeContext: String {
    case earlyMorning
    case day
    case evening
    case lateNight
}

/// 寵物文案（標題 + 內文，通知可直接拿來用；Widget 取 line 當一句顯示）
public struct PetLine: Hashable, Sendable {
    public let title: String
    public let body: String
    public init(title: String, body: String) {
        self.title = title
        self.body = body
    }

    /// Widget 單行顯示用：優先用 body，退回 title
    public var line: String { body.isEmpty ? title : body }
}

// MARK: - 心情判定（與 PetStatus.MoodState 同步，但不依賴它）

public enum PetMoodBucket: String, Sendable {
    case happy       // 80-100
    case normal      // 50-79
    case sad         // 20-49
    case disappointed // 0-19

    public static func from(moodValue: Int) -> PetMoodBucket {
        switch moodValue {
        case 80...100: .happy
        case 50..<80:  .normal
        case 20..<50:  .sad
        default:       .disappointed
        }
    }

    public var label: String {
        switch self {
        case .happy:        "開心"
        case .normal:       "普通"
        case .sad:          "低落"
        case .disappointed: "失望"
        }
    }

    public var emoji: String {
        switch self {
        case .happy:        "🥰"
        case .normal:       "🐾"
        case .sad:          "🥺"
        case .disappointed: "😭"
        }
    }
}

// MARK: - 主入口

public enum PetPersonality {

    /// 取得一個文案。pickSeed 可傳入（例如 Date().timeIntervalSince1970）讓輪替穩定。
    public static func line(
        mood: PetMoodBucket,
        situation: PetSituation,
        timeContext: PetTimeContext,
        streakDays: Int = 0,
        pickSeed: Int = Int(Date().timeIntervalSince1970) / 600  // 每 10 分鐘輪替一次
    ) -> PetLine {
        let pool = pool(mood: mood, situation: situation, timeContext: timeContext, streakDays: streakDays)
        guard !pool.isEmpty else {
            return PetLine(title: "DoodleFocus", body: "來陪我一起專注吧 \(mood.emoji)")
        }
        let idx = ((pickSeed % pool.count) + pool.count) % pool.count
        return pool[idx]
    }

    // MARK: - Pool 選擇

    private static func pool(
        mood: PetMoodBucket,
        situation: PetSituation,
        timeContext: PetTimeContext,
        streakDays: Int
    ) -> [PetLine] {
        switch situation {
        case .widgetIdle:
            return widgetIdleLines(mood: mood, timeContext: timeContext)

        case .widgetStreakAlive:
            return widgetStreakAliveLines(mood: mood, streakDays: streakDays, timeContext: timeContext)

        case .widgetMissed(let days):
            return widgetMissedLines(mood: mood, days: days)

        case .widgetFocusedToday:
            return widgetFocusedTodayLines(mood: mood, streakDays: streakDays, timeContext: timeContext)

        case .notifDailyReminder:
            return notifDailyReminderLines(mood: mood, timeContext: timeContext, streakDays: streakDays)

        case .notifMissedOneDay:
            return notifMissedOneDayLines(mood: mood)

        case .notifMissedTwoDays:
            return notifMissedTwoDaysLines(mood: mood)

        case .notifMissedThreeDays:
            return notifMissedThreeDaysLines(mood: mood)

        case .notifStreakProtect:
            return notifStreakProtectLines(streakDays: streakDays)
        }
    }

    // MARK: - Widget 日常（沒事就顯示這個）

    private static func widgetIdleLines(mood: PetMoodBucket, timeContext: PetTimeContext) -> [PetLine] {
        switch mood {
        case .happy:
            return [
                PetLine(title: "心情 \(mood.label)", body: "今天也要一起加油喔 \(mood.emoji)"),
                PetLine(title: "心情 \(mood.label)", body: "想跟你玩～ \(mood.emoji)"),
                PetLine(title: "心情 \(mood.label)", body: "點我一起工作嘛～ \(mood.emoji)")
            ]
        case .normal:
            return [
                PetLine(title: "心情 \(mood.label)", body: "要不要開始專注呢？"),
                PetLine(title: "心情 \(mood.label)", body: "陪我一下下嘛 \(mood.emoji)"),
                PetLine(title: "心情 \(mood.label)", body: "今天想做什麼呢？")
            ]
        case .sad:
            return [
                PetLine(title: "心情 \(mood.label)", body: "你是不是忘記我了... \(mood.emoji)"),
                PetLine(title: "心情 \(mood.label)", body: "好想被抱抱喔 \(mood.emoji)"),
                PetLine(title: "心情 \(mood.label)", body: "等你等好久了... \(mood.emoji)")
            ]
        case .disappointed:
            return [
                PetLine(title: "心情 \(mood.label)", body: "我好像要哭了 \(mood.emoji)"),
                PetLine(title: "心情 \(mood.label)", body: "嗚嗚，來陪陪我 \(mood.emoji)"),
                PetLine(title: "心情 \(mood.label)", body: "你不要我了嗎... \(mood.emoji)")
            ]
        }
    }

    // MARK: - Widget：streak 還在但今天還沒專注

    private static func widgetStreakAliveLines(
        mood: PetMoodBucket,
        streakDays: Int,
        timeContext: PetTimeContext
    ) -> [PetLine] {
        let streak = "已連 \(streakDays) 天"
        switch mood {
        case .happy, .normal:
            return [
                PetLine(title: streak, body: "今天別讓連勝斷掉嘛～ \(mood.emoji)"),
                PetLine(title: streak, body: "再一次專注就能保住 🔥"),
                PetLine(title: streak, body: "我相信你！今天也來吧 \(mood.emoji)")
            ]
        case .sad, .disappointed:
            return [
                PetLine(title: streak, body: "連勝快掉了... 來救我 \(mood.emoji)"),
                PetLine(title: streak, body: "拜託今天陪我一下 \(mood.emoji)"),
                PetLine(title: streak, body: "你是不是不想保連勝了... \(mood.emoji)")
            ]
        }
    }

    // MARK: - Widget：連續缺席

    private static func widgetMissedLines(mood: PetMoodBucket, days: Int) -> [PetLine] {
        let title = "已 \(days) 天沒見"
        switch days {
        case 1:
            return [
                PetLine(title: title, body: "昨天你沒來找我 \(mood.emoji)"),
                PetLine(title: title, body: "我有點想你了啦 \(mood.emoji)")
            ]
        case 2:
            return [
                PetLine(title: title, body: "連續兩天了...你還好嗎 \(mood.emoji)"),
                PetLine(title: title, body: "我等你等到睡著了 \(mood.emoji)")
            ]
        case 3...:
            return [
                PetLine(title: title, body: "我快要認不得你了 \(mood.emoji)"),
                PetLine(title: title, body: "嗚...你真的不要我了嗎 \(mood.emoji)"),
                PetLine(title: title, body: "我一直在這裡等你 \(mood.emoji)")
            ]
        default:
            return widgetIdleLines(mood: mood, timeContext: .day)
        }
    }

    // MARK: - Widget：今天已專注

    private static func widgetFocusedTodayLines(
        mood: PetMoodBucket,
        streakDays: Int,
        timeContext: PetTimeContext
    ) -> [PetLine] {
        let title = streakDays > 0 ? "連勝 \(streakDays) 天" : "今天 \(mood.label)"
        switch timeContext {
        case .lateNight:
            return [
                PetLine(title: title, body: "很晚了，記得睡覺喔 \(mood.emoji)"),
                PetLine(title: title, body: "別熬太晚，我會擔心 \(mood.emoji)")
            ]
        case .earlyMorning:
            return [
                PetLine(title: title, body: "這麼早就陪我，愛你 \(mood.emoji)"),
                PetLine(title: title, body: "早安！真有精神 \(mood.emoji)")
            ]
        default:
            return [
                PetLine(title: title, body: "今天也好棒！愛你～ \(mood.emoji)"),
                PetLine(title: title, body: "再來一輪嘛？ \(mood.emoji)"),
                PetLine(title: title, body: "跟你在一起最開心 \(mood.emoji)")
            ]
        }
    }

    // MARK: - 通知：每日提醒

    private static func notifDailyReminderLines(
        mood: PetMoodBucket,
        timeContext: PetTimeContext,
        streakDays: Int
    ) -> [PetLine] {
        let greet: String
        switch timeContext {
        case .earlyMorning: greet = "早安"
        case .day:          greet = "嗨"
        case .evening:      greet = "晚安之前"
        case .lateNight:    greet = "夜深了"
        }

        let streakClause = streakDays >= 2 ? "（連勝 \(streakDays) 天 🔥）" : ""

        switch mood {
        case .happy, .normal:
            return [
                PetLine(title: "\(greet)，該專注囉", body: "陪我做一次 25 分鐘嘛～\(streakClause)"),
                PetLine(title: "來抱抱我吧", body: "點一下開始專注，我想你了 \(mood.emoji)\(streakClause)"),
                PetLine(title: "今天要不要來？", body: "我在 Doodle 等你 \(mood.emoji)\(streakClause)")
            ]
        case .sad, .disappointed:
            return [
                PetLine(title: "我等你好久了", body: "拜託回來陪我一下 \(mood.emoji)\(streakClause)"),
                PetLine(title: "嗚，有點想你", body: "只要 5 分鐘也好嘛 \(mood.emoji)\(streakClause)"),
                PetLine(title: "你在忙什麼呢", body: "我一直盯著螢幕等你 \(mood.emoji)\(streakClause)")
            ]
        }
    }

    // MARK: - 通知：缺席 N 天

    private static func notifMissedOneDayLines(mood: PetMoodBucket) -> [PetLine] {
        return [
            PetLine(title: "昨天你沒來找我", body: "我一個人待了一整天...來一下嘛 \(mood.emoji)"),
            PetLine(title: "是不是忘記我了", body: "只要一個小專注就好 \(mood.emoji)"),
            PetLine(title: "等了好久", body: "你有看到我的通知嗎 \(mood.emoji)")
        ]
    }

    private static func notifMissedTwoDaysLines(mood: PetMoodBucket) -> [PetLine] {
        return [
            PetLine(title: "連續兩天了...", body: "我開始緊張了，你還好嗎 \(mood.emoji)"),
            PetLine(title: "你是不是不要我了", body: "嗚...回來陪我一下嘛 \(mood.emoji)"),
            PetLine(title: "我有點慌", body: "只要點開 App 我就安心了 \(mood.emoji)")
        ]
    }

    private static func notifMissedThreeDaysLines(mood: PetMoodBucket) -> [PetLine] {
        return [
            PetLine(title: "我快認不得你了 🥹", body: "已經三天以上沒見面...求求你回來"),
            PetLine(title: "是不是我哪裡不好", body: "告訴我，我會改的 \(mood.emoji)"),
            PetLine(title: "只要你按一下", body: "我就會再開心起來 \(mood.emoji)")
        ]
    }

    // MARK: - 通知：Streak 保護

    private static func notifStreakProtectLines(streakDays: Int) -> [PetLine] {
        return [
            PetLine(title: "連勝 \(streakDays) 天要斷了！", body: "今天還剩一點點時間，一起來保住它 🔥"),
            PetLine(title: "快趕不上了 🥺", body: "這個連勝我們這麼努力，不要在今天掉 🥲"),
            PetLine(title: "拜託 🙏", body: "只要 5 分鐘專注，連勝就保住了")
        ]
    }
}

// MARK: - 便利轉換

public extension PetTimeContext {
    static func fromHour(_ hour: Int) -> PetTimeContext {
        switch hour {
        case 5..<8:   return .earlyMorning
        case 8..<18:  return .day
        case 18..<22: return .evening
        default:      return .lateNight
        }
    }

    static func now(_ date: Date = Date()) -> PetTimeContext {
        let hour = Calendar.current.component(.hour, from: date)
        return fromHour(hour)
    }
}
