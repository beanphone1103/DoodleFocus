# DoodleFocus 期末 Demo 流程與講稿（最終版）

> 對照彼得潘 #245 基礎 SwiftUI 期末 App 要求。建議 5–6 分鐘，可壓到 4 分。

---

## 一、需求對照表（開場可秀，讓老師逐項打勾）

| 老師要求 | DoodleFocus 對應 | Demo 哪一步 |
|---|---|---|
| Multiple pages（sheet / fullScreenCover）| Shop / Home / Pet 三頁＋任務、專注、商店、付費、隱私多個 sheet | Step 2、6 |
| State property | `@State` / `@Binding` / `@AppStorage` / `@Environment` 全面使用 | 全程 |
| Binding 輸入元件 | TextField、Toggle、DatePicker、Picker（新增任務頁）| Step 3 |
| Apple Foundation Models | `PetSpeechService`（寵物對話）、`FocusInsightService`（專注洞察），裝置端生成＋fallback，UI 標 ✨ | Step 4 |
| Alert | 購買確認、刪除確認等 `.alert` | Step 6 |
| Animation | 寵物動畫、完成便利貼、分心 overlay、開箱、台詞淡入淡出 | Step 3、4、6 |
| **SPM 第三方套件** | **MarkdownUI**（隱私／支援頁以 Markdown 渲染）| Step 6 |
| Data persistence | SwiftData（任務／紀錄）＋ UserDefaults / AppStorage | 全程 |
| 課外技術 | StoreKit 2、ActivityKit、WidgetKit、通知、背景任務、Swift Charts、隱私 manifest | Step 6＋口頭 |
| 加分：上架 screenshot | 已用 AI 製作宣傳截圖 | 結尾一句 |

---

## 二、現場流程安排（Run of Show）

| 時間 | 段落 | 畫面 | 必秀重點 |
|---|---|---|---|
| 0:00–0:30 | 開場 | 首頁 | 一句話講清楚 App 解決什麼 |
| 0:30–1:00 | 風格＋多頁 | 三 tab 切換 | 自訂手繪主題、sheet 多頁 |
| 1:00–2:00 | 新增任務 | 任務抽屜 | TextField/Toggle/DatePicker/Picker＋完成便利貼動畫 |
| 2:00–3:00 | 寵物 × Apple AI | 寵物頁 | **點寵物換台詞**，✨ Apple Intelligence 即時生成 |
| 3:00–4:00 | 專注計時 | 計時中 | 動畫切換＋專注洞察 |
| 4:00–5:00 | 商店 | 商店＋隱私頁 | Alert＋StoreKit＋**SPM(MarkdownUI)** |
| 5:00–5:30 | 收尾 | 任一頁 | SwiftData/AppStorage＋課外技術口頭帶 |
| 5:30–6:00 | Q&A 緩衝 | — | 預留追問 |

> 時間被壓縮時保留三段：**新增任務（輸入元件＋動畫）**、**Apple AI**、**商店的 SPM**——最能對應硬性需求。

---

## 三、上台前準備（避免空畫面 / 確保 AI 能秀）

1. App 已啟動、停在**首頁**；先建好 **2–3 筆任務**（一筆設標籤＋截止日，保留一筆未完成現場打勾）。
2. 寵物心情正常、金幣夠買一隻商店寵物。
3. **想秀 ✨ Apple Intelligence 即時生成 → 用真機**（iPhone 15 Pro/16/17、iOS 26、Apple Intelligence 已開啟並下載完成）。真機點寵物會出 ✨。
4. **先錄一段 30–60 秒完整操作影片**放桌面當保險。
5. 模擬器字體放大、Xcode 旁開著（被問程式碼可翻 `ShopView.swift` 的 `Markdown(...)`、`PetSpeechService.swift` 的 `SystemLanguageModel`）。

---

## 四、Demo 逐字稿

### 開場（30 秒）
「我的期末作品是 **DoodleFocus**——用手繪寵物陪你專注的待辦 App。核心想法是把『完成一件事』的成就感，透過寵物的情緒回饋累積成習慣。我邊操作邊對照功能需求示範。」
`操作：停在首頁`

### Step 1 — 風格與多頁（30 秒）
「整個 App 是統一手繪紙感主題，自訂字型、配色、jitter 邊框，連日夜間都有不同色調。底部是手繪三頁 Tab Bar。」
`操作：點三個 tab 切換，展示轉場`

### Step 2 — sheet 多頁（30 秒）
「頁面切換除了 Tab，還有很多 sheet：點任務拉出任務抽屜、點專注進設定，這就是需求的 multiple pages with sheet。」
`操作：拉出任務抽屜`

### Step 3 — Binding 輸入元件＋動畫（60 秒）
「新增任務集中了所有輸入元件：標題 **TextField**、要不要截止日 **Toggle**、日期 **DatePicker**、標籤 **Picker**，全是 `@Binding` 雙向綁定。」
`操作：新增任務，打字→開截止日→選日期→選標籤→儲存`
「完成任務有手做的『完成便利貼』動畫。」
`操作：把任務打勾，展示動畫`

### Step 4 — Apple Foundation Models（重點，60 秒）
「寵物說的話不是寫死的，是用 **Apple 裝置端 Foundation Models** 即時生成——**點一下寵物就換一句**，模型生成時泡泡左上會標 **✨ Apple Intelligence 即時生成**。」
`操作（真機）：點寵物 1–2 下，等 2 秒，出現 ✨ 與新台詞`
「而且有 fallback：模型不可用或還在下載時，自動退回內建語句，不會開天窗。專注結束的『專注洞察』也是同一套 AI。」

> **若在模擬器、沒出 ✨**（裝置端生成在模擬器較不穩）：照唸「這裡有 fallback 設計，模型不可用時用內建語句確保體驗不中斷」，並翻開 `PetSpeechService.swift` 指出 `SystemLanguageModel` 與生成/ fallback 兩條路即可佐證需求。**不要當場 debug。**

### Step 5 — 專注計時＋動畫（60 秒）
「開始專注，寵物依任務類型進入學習／工作／運動情境，動畫會切換；結束後生成專注洞察。中途離開太久會有分心 overlay 溫和把你帶回來。」
`操作：對一個任務開始專注 → 展示寵物工作動畫 →（可）結束看洞察`

### Step 6 — 商店、Alert、StoreKit、SPM（60 秒）
「商店用金幣解鎖寵物，購買有 **Alert** 確認、成功有開箱動畫；付費用 **StoreKit 2**，支援還原購買。」
`操作：商店 → 觸發購買 Alert → 開箱動畫`
「右上『隱私與支援』頁，是我加的 **SPM 第三方套件 MarkdownUI**：內容用 Markdown 撰寫、由套件渲染，跟 App Store 隱私／支援草稿同源。」
`操作：商店右上 info → 開隱私頁，展示 Markdown 排版`

### 收尾（30 秒）
「資料保存用 **SwiftData**＋**AppStorage**；課外技術還有 **Live Activity、Widget、本地通知、背景任務、Swift Charts、隱私 manifest**。也用 AI 做了上架宣傳截圖。以上就是 DoodleFocus，謝謝。」

---

## 五、現場故障備援
- 任何一步卡住 **5 秒內切備援影片**繼續講，不當場 debug。
- **AI 沒出 ✨**：講 fallback 設計＋翻程式碼佐證（見 Step 4 備註）。
- **購買卡住**：口頭講 StoreKit 2，直接跳去秀隱私頁的 MarkdownUI（SPM 一定要秀到）。
- **閃退**：重開 App（停首頁最快）或切影片。

---

## 六、Q&A 預備
- **Apple AI 在哪跑？** 裝置端 on-device，不連網、不上傳，符合 local-first 隱私定位。
- **為什麼選 MarkdownUI？** 說明文字用 Markdown 維護最自然，渲染交給成熟套件，也示範 SPM 整合。
- **資料怎麼存？** 結構化資料（任務/子任務/專注紀錄）走 SwiftData；輕量偏好走 AppStorage。
- **真機測過嗎？**（誠實）模擬器 build/install/launch 0 errors；Apple AI 的 ✨ 即時生成在真機最穩，模擬器對裝置端生成支援較不穩，故備有 fallback。

---

## 七、上台前 30 分鐘檢查清單
1. （想秀 ✨）真機：Apple Intelligence 開啟＋模型下載完成，點寵物確認出 ✨。
2. Xcode 開專案 → 等套件自動解析（出現 Package Dependencies ▸ swift-markdown-ui）→ Clean Build → 跑起來。
3. 建好 1–2 筆任務當素材。
4. 走一遍 Step 1–6，確認動畫、sheet、隱私頁 Markdown 都正常。
5. 備援影片放桌面。
