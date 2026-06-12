//
//  DSColor.swift
//  DoodleFocus
//
//  R1 設計系統 — 色票
//
//  視覺 DNA：鉛筆素描 + 紙張紋理 + 時段連動色
//  本檔只提供 raw 色票常量；時段切換由 TimeOfDayThemeService 在 runtime 選擇。
//
//  命名原則：
//  - 採「色彩語意」（paper / ink / ribbon），不採「色名」（cream / brown）
//  - 三組時段變體採後綴 Day / Sunset / Night
//
//  資產升級路徑：
//  待 designer 鎖定品牌色時，再把 raw RGB 升級為 xcassets ColorSet（支援深色模式）。
//  R1 階段先用 hard-coded RGB 加速開發，避免 Xcode plumbing 阻塞。
//

import SwiftUI

/// 設計系統色票
enum DSColor {

    // MARK: - 紙張底色（背景層）

    /// 日間紙色：米白偏暖（仿牛皮紙）
    static let paperDay = Color(red: 0.97, green: 0.94, blue: 0.86)
    /// 黃昏紙色：暖橘米（夕照打在紙上）
    static let paperSunset = Color(red: 0.96, green: 0.86, blue: 0.74)
    /// 夜間紙色：藍灰墨（檯燈下的紙頁）
    static let paperNight = Color(red: 0.18, green: 0.20, blue: 0.26)

    // MARK: - 墨色（前景文字 / 線條）

    /// 日間主墨：深棕黑（不用純黑，貼近手繪鉛筆）
    static let inkDay = Color(red: 0.22, green: 0.18, blue: 0.16)
    /// 黃昏主墨：深酒紅棕
    static let inkSunset = Color(red: 0.28, green: 0.16, blue: 0.16)
    /// 夜間主墨：柔白（在藍灰紙底上）
    static let inkNight = Color(red: 0.92, green: 0.90, blue: 0.84)

    /// 日間次墨（hint / 標註）
    static let inkSecondaryDay = Color(red: 0.42, green: 0.38, blue: 0.36)
    /// 黃昏次墨
    static let inkSecondarySunset = Color(red: 0.50, green: 0.36, blue: 0.32)
    /// 夜間次墨
    static let inkSecondaryNight = Color(red: 0.72, green: 0.70, blue: 0.66)

    // MARK: - 緞帶 / 強調色（無時段切換，全時段一致）

    /// 緞帶粉紅（活動標籤 accent）
    static let ribbonPink = Color(red: 0.91, green: 0.62, blue: 0.62)
    /// 緞帶薄荷（運動 / 健康）
    static let ribbonMint = Color(red: 0.62, green: 0.84, blue: 0.78)
    /// 緞帶藍（學習 / 工作）
    static let ribbonBlue = Color(red: 0.60, green: 0.74, blue: 0.88)
    /// 緞帶米黃（生活 / 雜事）
    static let ribbonCream = Color(red: 0.94, green: 0.86, blue: 0.66)

    /// TaskTag 預設色池（custom tag 建立時亦可從中挑選）
    static let ribbonPalette: [Color] = [ribbonPink, ribbonMint, ribbonBlue, ribbonCream]

    // MARK: - 二級紙色（任務抽屜 / 筆記本內頁）

    /// 筆記本內頁紙色（比外框牆面更白；任務卡片底色）
    static let notebookPaper = Color(red: 0.99, green: 0.97, blue: 0.92)
    /// 待辦抽屜紙色：更深的暖黃色，讓任務區像獨立筆記本頁面。
    static let notebookTaskPaper = Color(red: 0.93, green: 0.80, blue: 0.47)
    /// 待辦抽屜橫線色：低對比鉛筆線，模仿橫線筆記本。
    static let notebookRuleLine = Color(red: 0.48, green: 0.34, blue: 0.16)

    // MARK: - 心情指示色（PetStatus.MoodState 對應）

    /// 心情 — 開心（暖黃）
    static let moodHappy = Color(red: 0.96, green: 0.80, blue: 0.30)
    /// 心情 — 普通（青草綠）
    static let moodNeutral = Color(red: 0.54, green: 0.78, blue: 0.50)
    /// 心情 — 累（藍灰）
    static let moodTired = Color(red: 0.50, green: 0.58, blue: 0.72)
    /// 心情 — 飢餓（石灰）
    static let moodHungry = Color(red: 0.62, green: 0.62, blue: 0.62)

    // MARK: - 系統狀態色

    /// DONE 印章紅（任務完成蓋章）
    static let stampRed = Color(red: 0.78, green: 0.20, blue: 0.18)
    /// 警告橘（streak at risk / 連續中斷）
    static let warningOrange = Color(red: 0.92, green: 0.56, blue: 0.20)
    /// Premium 金（訂閱徽章）
    static let premiumGold = Color(red: 0.84, green: 0.66, blue: 0.32)

    // MARK: - 時段色組（供 TimeOfDayThemeService 使用）

    /// 一個時段的完整色組
    struct Theme: Equatable, Sendable {
        let paper: Color
        let ink: Color
        let inkSecondary: Color
    }

    static let themeDay = Theme(paper: paperDay, ink: inkDay, inkSecondary: inkSecondaryDay)
    static let themeSunset = Theme(paper: paperSunset, ink: inkSunset, inkSecondary: inkSecondarySunset)
    static let themeNight = Theme(paper: paperNight, ink: inkNight, inkSecondary: inkSecondaryNight)
}
