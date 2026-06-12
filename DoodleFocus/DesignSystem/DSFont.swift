//
//  DSFont.swift
//  DoodleFocus
//
//  R1 設計系統 — 字型
//
//  視覺 DNA：手寫感 + 鉛筆素描風
//  策略：
//  - 主字（標題 / 寵物名 / 數字）：手寫字（Klee One / Caveat / Patrick Hand 等）
//  - 內文（任務名 / 一般文字）：圓體系統字 fallback
//  - 等寬（計時數字）：rounded monospaced digit
//
//  資產採購：手寫字型尚未到位，本檔提供 graceful fallback：
//  若指定字型不存在於 bundle，自動退回 SF Rounded。
//  待 designer 上字型檔後，把 .ttf/.otf 加入 target + Info.plist `UIAppFonts`，
//  此處的 customName 即會生效。
//

import SwiftUI
import UIKit  // UIFont 偵測 family / postscript name

/// 設計系統字型
enum DSFont {

    // MARK: - 預定 custom font 名稱（待 .ttf 檔到位後生效）

    /// 主手寫字（中文偏好 Klee One；英數可用 Caveat / Patrick Hand）
    /// 預期 PostScript name，需與字型檔內定義一致
    static let handwritingPrimaryName = "KleeOne-Regular"
    /// 手寫字粗體（標題 / 強調）
    static let handwritingBoldName = "KleeOne-SemiBold"

    // MARK: - 字型角色（依用途命名，不依大小命名，便於主題替換）

    /// 大標題（Home 寵物名 / 任務區塊標題）
    static func display(_ size: CGFloat = 34) -> Font {
        custom(handwritingBoldName, size: size, fallback: .system(size: size, weight: .bold, design: .rounded))
    }

    /// 標題（卡片標題 / 對話框標題）
    static func title(_ size: CGFloat = 22) -> Font {
        custom(handwritingBoldName, size: size, fallback: .system(size: size, weight: .semibold, design: .rounded))
    }

    /// 內文（任務名 / 一般文字）
    static func body(_ size: CGFloat = 16) -> Font {
        custom(handwritingPrimaryName, size: size, fallback: .system(size: size, weight: .regular, design: .rounded))
    }

    /// 標註（hint / caption / 次要資訊）
    static func caption(_ size: CGFloat = 12) -> Font {
        custom(handwritingPrimaryName, size: size, fallback: .system(size: size, weight: .regular, design: .rounded))
    }

    /// 計時器數字（FocusTimerView 大型倒數）
    /// 不用手寫字型 — 數字需精準等寬與可讀性
    static func timer(_ size: CGFloat = 64) -> Font {
        .system(size: size, weight: .light, design: .rounded).monospacedDigit()
    }

    /// DONE 印章字（單一用途，留個 hook 給未來換印章字型）
    static func stamp(_ size: CGFloat = 28) -> Font {
        .system(size: size, weight: .black, design: .serif)
    }

    // MARK: - 共用 fallback 機制

    /// 嘗試使用 custom 字型；若 bundle 內找不到則退回 fallback。
    ///
    /// SwiftUI 的 `.custom(_:size:)` 在字型不存在時會 silently 回退到系統字，
    /// 但無法控制粗細與設計風格。本 helper 顯式檢查可用性以提供更精確的 fallback。
    private static func custom(_ name: String, size: CGFloat, fallback: Font) -> Font {
        if isFontAvailable(name) {
            return Font.custom(name, size: size)
        }
        return fallback
    }

    /// 檢查字型是否已註冊到 process（讀取 bundle + UIAppFonts 設定）
    private static func isFontAvailable(_ name: String) -> Bool {
        UIFont.familyNames.contains { family in
            UIFont.fontNames(forFamilyName: family).contains(name)
        }
    }
}
