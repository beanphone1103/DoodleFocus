# DoodleFocus 開發進度紀錄

---

## 2026-04-23 — Stage 5：連勝系統 + 個性文案 + 本地通知 + Widget 大改版 ✅

### 完成事項

- **PetStatus.swift** — 連勝追蹤機制
  - 新增 `streakDays` / `lastStreakDate` 欄位
  - `registerFocusDay()` 冪等計算（同日重複呼叫安全）
  - `hasFocusedToday()` / `daysSinceLastFocus()` 查詢
  - `TimeContext` 時段判定（早晨 / 下午 / 晚上 / 深夜）
  - `applyIdleDecay`：當日 8h+ 漸衰 + 跨日 1/2/3+ 天階梯懲罰，下限從 20 降到 5；缺席 2 天以上 streak 自動歸零

- **PetPersonality.swift（新檔）** — 撒嬌文案庫
  - 純 struct/enum，主 App 與 Widget 共用
  - 以「心情 × 情境 × 時段」索引
  - 情境涵蓋 Widget 四態（日常、連勝維持、缺席、已專注）
  - 通知四態（每日、缺席 D+1/2/3+、streak 保護）

- **NotificationService.swift（新檔）** — 本地通知排程
  - 每日 10:00 / 19:00 兩則重複提醒
  - 缺席 D+1 / D+2 / D+3 三則一次性催促
  - streak≥2 且當日未專注時，21:00 streak 保護通知
  - 支援使用者自訂 `reminderHours`

- **WidgetSharedData.swift** — WidgetPetSnapshot 擴充
  - 新增 `streakDays` / `daysSinceLastFocus` / `hasFocusedToday` / `timeContext` / `petLineTitle` / `petLineBody`
  - 手寫 Decoder 向下相容舊版 snapshot

- **WidgetSnapshotService.swift** — 打包 snapshot 時依情境呼叫 `PetPersonality.line(...)` 產生撒嬌文案

- **FocusLiveActivityExtension.swift** — Widget 大改版
  - Small：寵物 avatar + 🔥 streak 徽章 + 撒嬌文案
  - Medium：左半（寵物 + streak + 文案 + mood meter）/ 右半（待辦清單 + 今日已專注標記）
  - 背景依心情染色
  - 修正 `StreakBadge` compile error（三元運算子 + `.bold()` 類型推論失敗，改用 computed property `baseFont: Font`）

- **DoodleFocusApp.swift** — 通知整合
  - 首次啟動請求通知權限並排程
  - 完成專注後 `clearMissedAndStreakGuard()` 再重排
  - 回前景時重新排程，反映背景跨日的 streak/缺席變化

### 接下來要做

1. **【P0】git push** — 今日所有變更已待提交
2. **【P0】Xcode 四步手動設定**（尚未完成）
   - `WidgetSharedData.swift` + `FocusLiveActivityAttributes.swift` → 勾選 Widget Extension Target
   - 兩個 Target → App Groups → `group.name.ben.DoodleFocus`
   - Widget Extension Deployment Target → iOS 16.2+
3. **【P1】編譯驗證** — 確認 0 error / 0 warning
4. **【P1】實機測試** — 動態島 + Widget Preview + 通知觸發驗證
5. **【P2】TransactionRecord 防閃退模式** — 計時器閃退保障點數結算
6. **【P2】基礎商店 UI** — ShopCatalog + coins 消費邏輯
7. **【P3】StoreKit / IAP 框架**
8. **【P3】Rive 動畫整合**
9. **【P4】App Store 素材 + TestFlight 上架**

---

## 2026-04-15 — Stage 1 ✅

### 完成事項
- Xcode 26 專案建立（Bundle ID: name.ben.DoodleFocus）
- SwiftData ModelContainer 手動建立架構確認
- 基礎資料模型定義

---

## 2026-04-15 17:00 — Stage 2 ✅

### 完成事項
- 全部 Stage 2 Swift 檔案建立並複製至 Xcode 專案
- **TaskListView.swift**：@Query + CRUD + 滑動完成
- **FocusTimerView.swift**：圓環進度條、暫停/繼續/停止
- **DailyMissionView.swift**：每日任務列表 + isClaimed 排序
- **ContentView.swift**：TabView 四頁籤（待辦/專注/每日/夥伴）
- **DoodleFocusApp.swift**：ModelContainer 手動建立，@State 服務，BGTask 在 init() 註冊
- **Info.plist**：BGTaskSchedulerPermittedIdentifiers + UIBackgroundModes
- Build 錯誤全數修復：
  - `import UIKit` 加入 FocusTimerService
  - Bool 不符合 Comparable → 改 sort by title + in-memory 排序
  - ObservableObject → @Observable 遷移（Xcode 26 / Swift 6）
  - @StateObject → @State，.environmentObject → .environment
  - @EnvironmentObject → @Environment(T.self)
  - nonisolated deinit 問題 → 移除 deinit
  - .green / .accentColor 型別推導 → 加 Color. 前綴
  - DurationPickerSheet type-check timeout → 抽出 @ViewBuilder durationRow

---

## 2026-04-15 — Stage 2.5（子任務系統）✅

### 完成事項
- **SubTask.swift**：@Model，含 @Relationship(inverse:) 指向 TodoTask
- **TodoTask.swift**：加入 `@Relationship(deleteRule: .cascade) var subTasks`、`progress: Double`、`hasSubTasks: Bool`
- **TaskDetailView.swift**：子任務管理頁（新增/刪除/toggle + 進度條 + Alert）
- **TaskListView.swift**：
  - NavigationLink 跳轉 TaskDetailView
  - 有子任務時顯示進度條
  - 完成主任務時呼叫 `petService.taskCompleted()`
  - 加入 `@Environment(PetService.self)`

---

## 2026-04-15 — Stage 3（寵物系統）✅

### 完成事項
- **PetStatus.swift**：
  - `mood: Int`（0~100，預設 80）
  - `points: Int`（每分鐘專注 +5）
  - `MoodState` enum：happy / normal / sad / disappointed
  - 工作文字標籤、系統圖示、Rive 動畫名稱預留
  - `finishWork()` / `interruptWork()` / `onTaskCompleted()` / `applyIdleDecay()`
  - **不儲存 isWorking**（Single Source of Truth 原則）
- **PetService.swift**：@Observable @MainActor，SwiftData 單例存取
- **PetView.swift**：
  - `isWorking` 從 `timerService.isRunning && !timerService.isPaused` 推導
  - 工作中顯示橘色主題 + bounce 動畫
  - 點選寵物 → PetStatusSheet（心情/點數/提升方法）
- **DoodleFocusApp.swift**：
  - callback 模式：`timer.onFocusCompleted` / `onFocusInterrupted`
  - `petService.checkIdleDecay()` 在 scenePhase active 觸發
- **架構審查**（Gemini）：4 組件全數 🟢 穩定，isWorking A+ 評分

### 接下來要做
- **TestFlight**：上傳目前版本進行真實用戶驗證
- **商店系統（大階段）**：ShopCatalog（靜態目錄）+ ShopView + 點數兌換邏輯
- **Rive 動畫**：替換 PetView 中的 SF Symbols（workingAnimationName 已預留）
- **技術債**：TransactionRecord 模式（計時器閃退導致點數未結算，正式營運前補）

---

## 專案架構快照（2026-04-15）

| 檔案 | 層級 | 狀態 |
|------|------|------|
| DoodleFocusApp.swift | App Entry | ✅ |
| ContentView.swift | Root UI | ✅ |
| TodoTask.swift | Model | ✅ |
| SubTask.swift | Model | ✅ |
| DailyMission.swift | Model | ✅ |
| PetStatus.swift | Model | ✅ |
| FocusTimerService.swift | Service | ✅ |
| DailyMissionResetService.swift | Service | ✅ |
| PetService.swift | Service | ✅ |
| TaskListView.swift | UI | ✅ |
| TaskDetailView.swift | UI | ✅ |
| FocusTimerView.swift | UI | ✅ |
| DailyMissionView.swift | UI | ✅ |
| PetView.swift | UI | ✅ |

**下一大階段**：商店系統（ShopCatalog + ShopView + StoreKit 2 IAP）

---

## 2026-04-15 20:54 — Session 結束

**工作目錄**：/Users/chenbingfeng/Desktop/DoodleFocus/DoodleFocus
**Branch**：main
**最近 commit**：7eed454 Initial Commit
**未提交變更**：
```
 M DoodleFocus.xcodeproj/project.pbxproj
 M DoodleFocus/ContentView.swift
 M DoodleFocus/DoodleFocusApp.swift
?? DoodleFocus/DailyMission.swift
?? DoodleFocus/DailyMissionResetService.swift
```

> ⚠️ 本次 session 完成事項請在下次啟動時由 Claude 補充


## 2026-04-21 — P1 深度專注模式實作完成

### 完成事項
- **`PetStatus.swift`**：新增 `distractedByApp()` 輕度懲罰（mood -5）
- **`PetService.swift`**：新增 `focusDistracted()` 代理呼叫
- **`FocusLiveActivityAttributes.swift`**：ContentState 加入 `isDistracted: Bool`
- **`FocusLiveActivityManager.swift`**：
  - 新增 `currentIsDistracted` 狀態追蹤
  - 新增 `showDistractedWarning()` / `clearDistracted()`
  - 重構 `update()` → 統一走 `updateState()` private method
- **`FocusTimerService.swift`**：
  - 新增 `isDistracted: Bool`（@Observable 可觀察）
  - 新增 `gracePeriodTask` + `gracePeriodSeconds = 10`
  - 新增 callbacks：`onGracePeriodStart` / `onReturnedInTime` / `onDistracted`
  - `startGracePeriod()` / `cancelGracePeriod(triggerCallback:)` private methods
  - `stop()` 自動清除 grace period + isDistracted
  - background notification → 專注中自動啟動 grace period
  - foreground notification → 取消 grace period + 判斷是否及時返回
- **`DoodleFocusApp.swift`**：串接三個新 callback
- **`FocusTimerView.swift`**：
  - 新增 `distractionWarningBanner` 橙色橫幅
  - 以 `timerService.isDistracted` 控制顯示/隱藏
  - `.animation(.default, value: timerService.isDistracted)` 過渡動畫

### 行為說明
| 情境 | 結果 |
|------|------|
| 專注中切換 App → 10 秒內返回 | 無懲罰，Live Activity 警示清除 |
| 專注中切換 App → 超過 10 秒 | mood -5，Live Activity 顯示分心狀態，返回 App 後橙色橫幅持續顯示 |
| 手動暫停後切換 App | 不觸發 grace period（isPaused = true）|
| 按停止 / 專注完成 | isDistracted 自動清除 |

### 接下來要做
- P2.1 FocusRecord @Model（歷史統計）
- P2.2 Streak 連勝機制
- P2.3 寵物說話泡泡

## 2026-04-21 — 深度專注模式強化完成（移除 Guided Access，改用情感衝擊 Overlay）

### 完成事項

#### 移除 Guided Access（不適合消費者 App）
- `FocusTimerView.swift`：移除 `import UIKit`、`@AppStorage strictModeEnabled`、toolbar 鎖定按鈕、Guided Access alert、strict mode 標籤
- `DoodleFocusApp.swift`：移除 `import UIKit`、`endGuidedAccessIfNeeded()` static helper 及所有呼叫點
- `FocusTimerView.swift`：移除 `startFocus()` 裡的 `UIAccessibility.requestGuidedAccessSession` 呼叫

#### 移除小橫幅，改用全螢幕中斷 Overlay
- `FocusTimerView.swift`：移除 `distractionWarningBanner` computed property 與 body 中的顯示邏輯

#### FocusTimerService 新增狀態追蹤
- `distractionCount: Int`：每次 grace 到期遞增，ContentView 用此觸發 overlay（支援多次分心）
- `lastDistractionSeconds: Int`：記錄實際離開秒數（從 `backgroundDate` 到返回前景）
- `backgroundDate: Date?`：進背景時記錄時間點
- `stop()`：清除 `distractionCount`、`lastDistractionSeconds`、`backgroundDate`
- `cancelGracePeriod()`：用戶晚回來時計算實際離開秒數

#### ContentView 全螢幕中斷 Overlay
- `onChange(of: timerService.distractionCount)` 觸發顯示
- 顯示內容：😰 + 「你剛才離開了 X 秒」+ 「寵物心情 -5」
- 「繼續專注」：關閉 overlay，計時繼續
- 「放棄此次專注」：關閉 overlay 並呼叫 `timerService.stop()`
- 底層半透明遮罩 + `.regularMaterial` 卡片 + 彈性動畫

### 行為說明
| 情境 | 結果 |
|------|------|
| 切 App → 10 秒內返回 | 無懲罰，無 overlay |
| 切 App → 超過 10 秒返回 | 全螢幕 overlay 顯示離開秒數 + mood -5 |
| overlay 顯示時再次發生分心 | overlay 再次顯示（distractionCount 遞增）|
| 計時完成 | overlay 不出現，直接進結算頁 |
| 按「放棄此次專注」 | overlay 關閉 + timer stop + 寵物 mood -15 |

### 接下來要做
- P2.1 FocusRecord @Model（歷史統計，Gemini 已定義規格）
- P2.2 Streak 連勝機制（PetStatus.currentStreak）
- P2.3 寵物說話泡泡（自訂激勵短句）
