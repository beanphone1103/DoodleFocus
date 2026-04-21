# DoodleFocus 開發進度紀錄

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

