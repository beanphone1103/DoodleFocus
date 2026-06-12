# DoodleFocus × Apple Foundation Models — 需求佐證與 Demo 講法

對應彼得潘 #245 必備功能：**Apple Foundation Models**。

---

## 一、Apple AI 用在哪（兩處，皆為 app 實際內容）

| 功能 | 檔案 | 行為 | Fallback |
|---|---|---|---|
| 寵物主動對話（首頁對話泡泡）| `Services/PetSpeechService.swift` | 依心情／連勝／待辦／是否專注，由**裝置端 Foundation Models** 即時生成寵物說的一句話 | 模型不可用時退回內建語句池 |
| 完成專注的慶祝台詞 | `Services/PetSpeechService.swift`（`celebrate(...)`）| 專注結束時生成貼合此次情境的慶祝/感謝話 | 內建慶祝語句池 |
| 首頁「專注洞察」回饋 | `Services/FocusInsightService.swift` | 依今日/七日專注數據生成一句洞察建議 | 規則式洞察句 |

**關鍵 API（兩個服務都用）**：
- `import FoundationModels`
- `SystemLanguageModel.default` + `model.isAvailable` 檢查
- `LanguageModelSession(instructions:)` → `session.respond(to:options:)`
- `GenerationOptions(temperature:maximumResponseTokens:)`
- 全程 `#if canImport(FoundationModels)` + `guard #available(iOS 26.0, *)` 守護

**UI 佐證**：AI 真正生成時，對話泡泡與專注洞察會顯示 **✨「Apple Intelligence 即時生成」** 標籤（`HomeView.appleAIBadge`）；fallback 時為 ❤️／圖表圖示。老師一眼可辨。

---

## 二、Demo 怎麼觸發 AI（看得到 ✨）

1. **點寵物** → 立即重生一句台詞；模型可用時泡泡出現 ✨ 標籤＝即時生成。
2. **完成一次專注** → 結算後寵物給慶祝台詞、首頁「專注洞察」更新，皆可能標 ✨。

> 講一句：「寵物說的話和專注洞察不是寫死的，是用 **Apple 裝置端 Foundation Models** 即時生成，離線也能跑，且模型不可用時自動退回內建語句，不會開天窗。」

---

## 三、讓 AI 在 demo 真的跑起來（環境檢查清單）

Foundation Models 由系統提供，需同時滿足才會 `isAvailable == true`：

1. **iOS 26 模擬器或真機**（專案 runtime 以 `#available(iOS 26.0, *)` 守護；iOS 25 以下一律 fallback）。
2. **Apple Intelligence 已開啟**：
   - 真機：設定 ▸ Apple Intelligence 與 Siri ▸ 開啟，等模型下載完成。
   - 模擬器：需 Apple Silicon Mac，且 **Mac 本機**「系統設定 ▸ Apple Intelligence 與 Siri」已開啟並下載完成（模擬器借用 Mac 的模型）。
3. **裝置語言／地區**支援 Apple Intelligence。
4. 第一次啟用會背景下載模型，**下載未完成前 `isAvailable` 為 false** → 先 fallback。

**最穩的 demo 路線**：iPhone 15 Pro／16 系列真機、iOS 26、Apple Intelligence 開啟並下載完成、語言設定支援，當場點寵物即可看到 ✨。

---

## 四、萬一 demo 當下 AI 沒跑（備援講法，反而加分）

「這裡有 fallback 設計——當裝置不支援或模型還在下載時，會自動退回內建語句，確保體驗不開天窗。這正是把 Apple Intelligence 當功能、又顧到可用性的做法。」（同時打開 `PetSpeechService.swift` 指出 `SystemLanguageModel` 與 fallback 兩條路徑即可佐證需求。）

---

## 五、一句話對應需求

「**Apple Foundation Models** 在 DoodleFocus 有兩個實際用途：寵物的即時對話與專注洞察回饋，皆為裝置端生成、含 fallback，並在 UI 用 ✨ 標示即時生成。」
