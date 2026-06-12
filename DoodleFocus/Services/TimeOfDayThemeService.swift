//
//  TimeOfDayThemeService.swift
//  DoodleFocus
//
//  R1 設計系統 — 時段主題服務
//
//  視覺 DNA：紙張顏色隨時段切換，營造「同一個寵物在不同光線下」的氛圍
//
//  時段邊界（hardcoded，無使用者 override — 依 Q2 決議）：
//    日   : 06:00 – 17:00
//    黃昏 : 17:00 – 19:00
//    夜   : 19:00 – 隔日 06:00
//
//  運作機制：
//  - 每 5 分鐘輪詢系統時間，跨越邊界時切換 phase（觸發 SwiftUI 重繪）
//  - scenePhase 由 .background → .active 時應呼叫 refresh()，
//    處理「使用者放著 app 一晚再打開」的補償
//
//  測試：以 init(now:) 注入虛構時間；phase(for:) 靜態 helper 可獨立 unit test
//

import SwiftUI
import os

/// 時段主題服務
@MainActor
@Observable
final class TimeOfDayThemeService {

    /// 一天內的視覺時段
    enum Phase: String, CaseIterable, Sendable {
        case day
        case sunset
        case night
    }

    private static let logger = Logger(subsystem: "name.ben.DoodleFocus", category: "TimeOfDayTheme")

    /// 當前時段（會觸發 SwiftUI 重繪）
    private(set) var currentPhase: Phase

    /// 當前時段對應色組（會觸發 SwiftUI 重繪）
    private(set) var theme: DSColor.Theme

    @ObservationIgnored private var pollTask: Task<Void, Never>?
    @ObservationIgnored private let calendar: Calendar

    /// - Parameters:
    ///   - now: 用於 unit test 注入時間；正常情況用 Date()
    ///   - calendar: 用於 unit test 切換時區
    init(now: Date = Date(), calendar: Calendar = .current) {
        self.calendar = calendar
        let initialPhase = Self.phase(for: now, calendar: calendar)
        self.currentPhase = initialPhase
        self.theme = Self.themeFor(initialPhase)
        startPolling()
    }

    deinit {
        // Task.cancel 是 thread-safe（Sendable），可在非隔離 deinit 呼叫
        pollTask?.cancel()
    }

    // MARK: - Public API

    /// 強制以「現在」重算一次（從背景回前景時呼叫）
    func refresh() {
        update(now: Date())
    }

    /// 給定 hour（0–23）回傳對應 phase
    static func phase(forHour hour: Int) -> Phase {
        switch hour {
        case 6..<17: return .day
        case 17..<19: return .sunset
        default:      return .night
        }
    }

    /// 給定時間點回傳對應 phase（測試友善）
    static func phase(for date: Date, calendar: Calendar = .current) -> Phase {
        phase(forHour: calendar.component(.hour, from: date))
    }

    /// 給定 phase 回傳對應 DSColor.Theme
    static func themeFor(_ phase: Phase) -> DSColor.Theme {
        switch phase {
        case .day:    return DSColor.themeDay
        case .sunset: return DSColor.themeSunset
        case .night:  return DSColor.themeNight
        }
    }

    // MARK: - Internal

    private func update(now: Date) {
        let newPhase = Self.phase(for: now, calendar: calendar)
        guard newPhase != currentPhase else { return }
        Self.logger.info("Phase change: \(self.currentPhase.rawValue, privacy: .public) → \(newPhase.rawValue, privacy: .public)")
        currentPhase = newPhase
        theme = Self.themeFor(newPhase)
    }

    private func startPolling() {
        // 每 5 分鐘（300 秒）check 一次。
        // 不需更精細：時段邊界跨越的視覺差異容忍幾分鐘的延遲。
        //
        // 採 Task-based 輪詢取代 Timer：Swift 6 strict concurrency 下
        // Timer 的 block 為 @Sendable，與 @MainActor self 捕獲規則衝突。
        // Task 則自然繼承 startPolling() 的 @MainActor 隔離，不需手動 hop。
        pollTask?.cancel()
        pollTask = Task { [weak self] in
            // 此 Task 從 @MainActor 上下文建立，自動繼承 MainActor 隔離
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(300))
                guard let self else { return }
                self.update(now: Date())
            }
        }
    }
}
