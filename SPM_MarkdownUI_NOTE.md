# SPM 補強：MarkdownUI（demo 前驗證用）

## 加了什麼
- **套件**：[swift-markdown-ui](https://github.com/gonzalezreal/swift-markdown-ui)（MarkdownUI 2.4.1，`upToNextMajorVersion` from 2.4.1）
- **接入點**：`Features/Shop/ShopView.swift` 的 `PrivacySupportView`
  - 原本用硬寫的 `Text` 區塊 → 改成用 `Markdown(...)` 渲染，並加上對齊手繪紙感的自訂 `MarkdownUI.Theme`（`.doodleFocus`）。
  - 入口：小提籃（Shop）右上角 `info.circle` →「隱私與支援」。
- **改了哪些檔**
  - `DoodleFocus.xcodeproj/project.pbxproj`（加 package reference + product dependency，已用 mod-pbxproj 驗證語法）
  - `DoodleFocus/Features/Shop/ShopView.swift`（`import MarkdownUI` + 重寫 `PrivacySupportView`）

## demo 前請務必做的驗證（需要 Xcode + 網路）
1. 用 Xcode 開 `DoodleFocus.xcodeproj`。
2. 開啟後 Xcode 會**自動解析套件**（File ▸ Packages ▸ Resolve Package Versions 可手動觸發）。
   解析成功後會自動產生 `Package.resolved`，左側 Project navigator 會出現 **Package Dependencies ▸ swift-markdown-ui**。
3. **Clean Build Folder**（⇧⌘K）後 build（⌘B）。預期 0 errors。
4. 跑 Simulator，進 Shop（小提籃）→ 點右上 `info.circle` →「隱私與支援」，確認頁面以 Markdown 樣式渲染（標題、清單、引用框都在）。

## 萬一解析或編譯出問題（demo 安全網）
專案 build 設定本身未動，僅新增依賴。若臨時要還原成加套件前的乾淨狀態：

```bash
cd "DoodleFocus.xcodeproj"
cp project.pbxproj.bak project.pbxproj
```

並把 `Features/Shop/ShopView.swift` 用 git 還原：

```bash
git checkout -- DoodleFocus/Features/Shop/ShopView.swift
```

（`project.pbxproj.bak` 是這次改動前的備份。）

## demo 講稿一句話
「為了符合期末對外部套件的要求，我用 SwiftPM 引入了 MarkdownUI，把『隱私與支援』頁從硬寫文字改成 Markdown 渲染，內容跟 App Store 隱私／支援草稿同源，之後只要維護一份 Markdown。」
