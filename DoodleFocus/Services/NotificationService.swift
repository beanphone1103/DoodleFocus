import Foundation
import UserNotifications
import os.log

/// 管理本地推播排程：
///   - 每日提醒（使用者可設定時段，未設定時預設 10:00 + 19:00）
///   - 連續缺席催促（D+1、D+2、D+3 不同語氣與 emoji）
///   - Streak 保護（快掉連勝時當日 21:00）
///
/// 使用 UserDefaults 紀錄使用者設定的提醒時段。
/// 所有排程都使用 UNCalendarNotificationTrigger（離線，不依賴 server push）。
@MainActor
final class NotificationService {

    static let shared = NotificationService()
    private let center = UNUserNotificationCenter.current()
    private static let logger = Logger(subsystem: "name.ben.DoodleFocus", category: "Notification")

    /// 識別字首（方便分類批次移除）
    private enum IDPrefix {
        static let daily        = "doodle.daily."
        static let missed       = "doodle.missed."
        static let streakGuard  = "doodle.streak."
    }

    /// 每日提醒時段的預設（小時）
    static let defaultReminderHours: [Int] = [10, 19]

    /// UserDefaults key：讓使用者之後可自訂提醒時段
    private let kReminderHours = "doodle.notif.reminderHours"
    private let kNotifEnabled  = "doodle.notif.enabled"

    private init() {}

    // MARK: - 權限

    /// 請求通知權限。第一次呼叫會彈系統對話框。
    func requestAuthorizationIfNeeded() async -> Bool {
        do {
            let settings = await center.notificationSettings()
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                UserDefaults.standard.set(true, forKey: kNotifEnabled)
                return true
            case .denied:
                UserDefaults.standard.set(false, forKey: kNotifEnabled)
                return false
            case .notDetermined:
                let granted = try await center.requestAuthorization(options: [.alert, .sound, .badge])
                UserDefaults.standard.set(granted, forKey: kNotifEnabled)
                return granted
            @unknown default:
                return false
            }
        } catch {
            Self.logger.error("Authorization error: \(error.localizedDescription, privacy: .public)")
            return false
        }
    }

    /// 靜默檢查通知權限，不觸發系統對話框。
    /// App 首屏使用這個方法避免一啟動就遮住寵物動畫；真正請求權限放在使用者開始專注時。
    func hasNotificationAuthorization() async -> Bool {
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral:
            UserDefaults.standard.set(true, forKey: kNotifEnabled)
            return true
        case .denied:
            UserDefaults.standard.set(false, forKey: kNotifEnabled)
            return false
        case .notDetermined:
            return false
        @unknown default:
            return false
        }
    }

    // MARK: - 使用者設定：每日提醒時段

    var reminderHours: [Int] {
        get {
            let saved = UserDefaults.standard.array(forKey: kReminderHours) as? [Int]
            return saved ?? Self.defaultReminderHours
        }
        set {
            let cleaned = Array(Set(newValue.filter { (0..<24).contains($0) })).sorted()
            UserDefaults.standard.set(cleaned, forKey: kReminderHours)
        }
    }

    // MARK: - 主要排程入口

    /// 完整重排：清除舊的，按寵物現況排下一批。
    /// 應在：App 啟動、完成一次專注、使用者改變提醒時段時呼叫。
    ///
    /// Swift 6 strict concurrency 注意：原本以 `Task { @MainActor in ... }` 包覆的
    /// 同步入口在編譯器嚴格模式下會誤報 self.center 自 @Sendable closure 取用警告。
    /// 改為 async 函式直接 await，呼叫端用 `Task { await ... }` 包覆即可。
    func rescheduleAll(
        moodValue: Int,
        streakDays: Int,
        daysSinceLastFocus: Int,
        hasFocusedToday: Bool
    ) async {
        guard UserDefaults.standard.bool(forKey: kNotifEnabled) else { return }

        await self.removeAllDoodleNotifications()
        await self.scheduleDailyReminders(moodValue: moodValue, streakDays: streakDays)
        await self.scheduleMissedReminders(moodValue: moodValue)
        await self.scheduleStreakGuardIfNeeded(
            streakDays: streakDays,
            hasFocusedToday: hasFocusedToday
        )
    }

    // MARK: - 每日提醒

    private func scheduleDailyReminders(moodValue: Int, streakDays: Int) async {
        let mood = PetMoodBucket.from(moodValue: moodValue)
        for hour in reminderHours {
            let context = PetTimeContext.fromHour(hour)
            let line = PetPersonality.line(
                mood: mood,
                situation: .notifDailyReminder,
                timeContext: context,
                streakDays: streakDays,
                pickSeed: dayStableSeed(hour: hour)
            )
            let id = "\(IDPrefix.daily)\(hour)"
            await schedule(
                id: id,
                title: line.title,
                body: line.body,
                hour: hour,
                minute: 0,
                repeats: true
            )
        }
    }

    // MARK: - 缺席催促（單次通知，隔日 10:00、再隔日 10:00、再再隔日 20:00）

    private func scheduleMissedReminders(moodValue: Int) async {
        let mood = PetMoodBucket.from(moodValue: moodValue)
        let cal = Calendar.current
        let now = Date()
        let today = cal.startOfDay(for: now)

        let plans: [(id: String, situation: PetSituation, dayOffset: Int, hour: Int)] = [
            ("\(IDPrefix.missed)1", .notifMissedOneDay, 1, 10),
            ("\(IDPrefix.missed)2", .notifMissedTwoDays, 2, 10),
            ("\(IDPrefix.missed)3", .notifMissedThreeDays, 3, 20)
        ]

        for plan in plans {
            guard let fireDate = cal.date(byAdding: .day, value: plan.dayOffset, to: today),
                  let fireAt = cal.date(bySettingHour: plan.hour, minute: 0, second: 0, of: fireDate),
                  fireAt > now
            else { continue }

            let line = PetPersonality.line(
                mood: mood,
                situation: plan.situation,
                timeContext: .fromHour(plan.hour),
                streakDays: 0,
                pickSeed: Int(fireAt.timeIntervalSince1970) / 3600
            )
            await scheduleOnce(
                id: plan.id,
                title: line.title,
                body: line.body,
                fireAt: fireAt
            )
        }
    }

    // MARK: - Streak 保護通知（只有 streak >= 2 且今天還沒專注時才排）

    private func scheduleStreakGuardIfNeeded(streakDays: Int, hasFocusedToday: Bool) async {
        guard streakDays >= 2, !hasFocusedToday else { return }
        let cal = Calendar.current
        guard let fireAt = cal.date(bySettingHour: 21, minute: 0, second: 0, of: Date()),
              fireAt > Date() else { return }

        let line = PetPersonality.line(
            mood: .sad,
            situation: .notifStreakProtect,
            timeContext: .evening,
            streakDays: streakDays
        )
        await scheduleOnce(
            id: "\(IDPrefix.streakGuard)today",
            title: line.title,
            body: line.body,
            fireAt: fireAt
        )
    }

    // MARK: - 單次清理

    /// 完成專注後應呼叫：清掉所有「缺席催促」與「streak 保護」（這些已經不需要發了）
    func clearMissedAndStreakGuard() {
        let ids = (1...3).map { "\(IDPrefix.missed)\($0)" } + ["\(IDPrefix.streakGuard)today"]
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    // MARK: - Helpers

    private func schedule(
        id: String,
        title: String,
        body: String,
        hour: Int,
        minute: Int,
        repeats: Bool
    ) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        var components = DateComponents()
        components.hour = hour
        components.minute = minute
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: repeats)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)

        do {
            try await center.add(request)
            Self.logger.debug("Scheduled \(id, privacy: .public) at \(hour):\(minute, privacy: .public)")
        } catch {
            Self.logger.error("Schedule \(id, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func scheduleOnce(id: String, title: String, body: String, fireAt: Date) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default

        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: fireAt)
        let trigger = UNCalendarNotificationTrigger(dateMatching: comps, repeats: false)
        let request = UNNotificationRequest(identifier: id, content: content, trigger: trigger)

        do {
            try await center.add(request)
            Self.logger.debug("Scheduled once \(id, privacy: .public) at \(fireAt, privacy: .public)")
        } catch {
            Self.logger.error("Schedule once \(id, privacy: .public) failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// 移除所有我們這個 App 排的通知（避免重複）
    ///
    /// Swift 6 strict concurrency 下不再使用 completion-handler 形式：
    /// `getPendingNotificationRequests(completionHandler:)` 的 closure 為 `@Sendable`，
    /// 在其中存取 `self.center`（MainActor 隔離）會觸發
    /// 「Main actor-isolated property 'center' can not be referenced from a Sendable closure」。
    /// 改用 async 變體 `pendingNotificationRequests()` 即可在 MainActor 內全程處理。
    private func removeAllDoodleNotifications() async {
        let requests = await center.pendingNotificationRequests()
        let ids = requests
            .map(\.identifier)
            .filter {
                $0.hasPrefix(IDPrefix.daily) ||
                $0.hasPrefix(IDPrefix.missed) ||
                $0.hasPrefix(IDPrefix.streakGuard)
            }
        center.removePendingNotificationRequests(withIdentifiers: ids)
    }

    /// 同一天內某個 hour 固定的 seed，讓文案輪替穩定
    private func dayStableSeed(hour: Int) -> Int {
        let day = Int(Date().timeIntervalSince1970 / 86400)
        return day * 97 + hour
    }
}
