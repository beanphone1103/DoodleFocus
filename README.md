# DoodleFocus 🐻✏️

用手繪小寵物陪你專注的待辦＋番茄鐘 iOS App。你專注，牠就開心；你太久沒回來，牠會想你。

> SwiftUI 期末專題（彼得潘 iOS App 開發課程）｜Medium 介紹文：（發布後補連結）

## 功能

- **手繪寵物陪伴**：7 種夥伴、4 幀動畫、心情系統，房間光線隨晨昏夜變化，寵物對話由裝置端 AI 即時生成
- **專注計時**：任務綁定、全螢幕沉浸計時、分心 10 秒偵測提醒、背景與閃退皆可恢復
- **待辦任務**：主任務／子任務／標籤三層結構，完成時有手繪便利貼動畫
- **每日任務與獎勵**：金幣、連勝 streak、收集與商店
- **專注洞察**：Swift Charts 統計＋Apple Foundation Models 生成的一句建議
- **Widget / Live Activity**：桌面小工具與專注 Live Activity

## 技術

| 類別 | 使用 |
|---|---|
| UI | SwiftUI（sheet / fullScreenCover、spring 動畫、Canvas、TimelineView） |
| 資料 | SwiftData、@AppStorage |
| AI | Apple Foundation Models（`SystemLanguageModel` + `LanguageModelSession`，iOS 26+，舊系統自動 fallback） |
| 系統整合 | WidgetKit、ActivityKit、BGTaskScheduler、UserNotifications、StoreKit 2 |
| 第三方（SPM） | [swift-markdown-ui](https://github.com/gonzalezreal/swift-markdown-ui) |

## 執行

1. Xcode 16+，開啟 `DoodleFocus.xcodeproj`
2. 選 iPhone 模擬器直接 Run；AI 功能需 iOS 26+ 且裝置支援 Apple Intelligence，否則顯示本地文案
3. 訂閱測試用內附的 `DoodleFocus.storekit` 設定檔

## 隱私

無帳號、無第三方追蹤，所有資料存於裝置本機（見 `PrivacyInfo.xcprivacy`）。
