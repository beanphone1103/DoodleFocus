//
//  HapticService.swift
//  DoodleFocus
//
//  R1 設計系統 — 觸覺回饋服務
//
//  目的：把分散在各 view 的 `UIImpactFeedbackGenerator(...)` 集中收斂，
//  並改用「語意化」API（tap / success / warning / error），未來換實作只動一處。
//
//  設計：
//  - Singleton（無狀態，不需環境注入；call site 簡潔）
//  - 所有 generator 在 init 時呼叫 .prepare() 減少首次觸發延遲
//  - 每次觸發後再 prepare 一次，準備下次（Apple 建議模式）
//  - 提供 isEnabled 開關（未來 settings 頁可關閉）
//  - UserDefaults 持久化開關狀態
//
//  既有呼叫點需要遷移：
//  - ContentView.swift:21  UIImpactFeedbackGenerator(style: .medium).impactOccurred()
//    → HapticService.shared.impact()
//

import UIKit
import os

/// 觸覺回饋集中入口
@MainActor
final class HapticService {

    static let shared = HapticService()

    private static let logger = Logger(subsystem: "name.ben.DoodleFocus", category: "Haptic")
    private static let userDefaultsKey = "HapticService.isEnabled"

    // MARK: - Generators（lazy 重用以降低延遲）

    private let lightImpact = UIImpactFeedbackGenerator(style: .light)
    private let mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private let heavyImpact = UIImpactFeedbackGenerator(style: .heavy)
    private let softImpact = UIImpactFeedbackGenerator(style: .soft)
    private let notification = UINotificationFeedbackGenerator()
    private let selection = UISelectionFeedbackGenerator()

    /// 全域開關（false 時所有方法 no-op）
    private(set) var isEnabled: Bool

    private init() {
        // 預設啟用；使用者可在 settings 頁關閉
        let defaults = UserDefaults.standard
        if defaults.object(forKey: Self.userDefaultsKey) != nil {
            self.isEnabled = defaults.bool(forKey: Self.userDefaultsKey)
        } else {
            self.isEnabled = true
        }
        prepareAll()
    }

    // MARK: - 設定

    func setEnabled(_ enabled: Bool) {
        isEnabled = enabled
        UserDefaults.standard.set(enabled, forKey: Self.userDefaultsKey)
        Self.logger.info("Haptic enabled: \(enabled, privacy: .public)")
    }

    // MARK: - 語意 API（首選）

    /// 輕觸（按鈕點擊）
    func tap() {
        guard isEnabled else { return }
        lightImpact.impactOccurred()
        lightImpact.prepare()
    }

    /// 中等衝擊（鎖定 / 解鎖 / 切換 tab）
    func impact() {
        guard isEnabled else { return }
        mediumImpact.impactOccurred()
        mediumImpact.prepare()
    }

    /// 強衝擊（重要動作確認，例如解鎖寵物 / 完成任務蓋章）
    func deepImpact() {
        guard isEnabled else { return }
        heavyImpact.impactOccurred()
        heavyImpact.prepare()
    }

    /// 柔和觸感（拖曳放下 / 細節變化）
    func soft() {
        guard isEnabled else { return }
        softImpact.impactOccurred()
        softImpact.prepare()
    }

    /// 任務完成 / 專注成功
    func success() {
        guard isEnabled else { return }
        notification.notificationOccurred(.success)
        notification.prepare()
    }

    /// 警告（streak at risk / 即將中斷）
    func warning() {
        guard isEnabled else { return }
        notification.notificationOccurred(.warning)
        notification.prepare()
    }

    /// 錯誤（專注被打斷 / 解鎖條件未達）
    func error() {
        guard isEnabled else { return }
        notification.notificationOccurred(.error)
        notification.prepare()
    }

    /// 選擇變更（picker / segmented control）
    func selectionChanged() {
        guard isEnabled else { return }
        selection.selectionChanged()
        selection.prepare()
    }

    // MARK: - 內部

    private func prepareAll() {
        guard isEnabled else { return }
        lightImpact.prepare()
        mediumImpact.prepare()
        heavyImpact.prepare()
        softImpact.prepare()
        notification.prepare()
        selection.prepare()
    }
}
