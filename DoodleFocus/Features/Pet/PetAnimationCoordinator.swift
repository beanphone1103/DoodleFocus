//
//  PetAnimationCoordinator.swift
//  DoodleFocus
//
//  Stage 7 / Commit 7：寵物動畫協調者（生命週期管理）。
//
//  目的：
//    把寵物視覺渲染從 PetView 抽離，集中管理「未來 Rive ViewModel」的建立 / 切換 / 釋放。
//    今天：placeholder 行為——只持有 state，不建立任何引擎。
//    未來：Rive 接上時，bind() 內 construct/swap RiveViewModel，teardown() 內 stop+nil。
//
//  記憶體洩漏防線：
//    Rive 等動畫引擎常依賴 CADisplayLink；若 View dismantle 時未明確 stop，會殘留在 run loop。
//    .onAppear/.onDisappear 對稱呼叫 bind/teardown，是預防此類洩漏的關鍵手段。
//
//  性能（QA 建議採納）：
//    bind() 內比對 currentItem?.id == item?.id；item 沒變時不執行未來會昂貴的 teardown/rebuild。
//    mood / isWorking 變化不走 early return（這兩者要能即時切換 state machine input / 動畫變體）。
//
//  執行緒：
//    @MainActor。SwiftUI View 的所有 lifecycle callback 都在 MainActor，自然滿足。
//

import Foundation

@MainActor
@Observable
final class PetAnimationCoordinator {

    /// 對應當前要顯示的寵物（由 PetService.resolvedActivePet() 取得）。
    private(set) var currentItem: ShopItem?

    /// 目前心情。未來會對應 Rive state machine input；今天只是純記錄。
    private(set) var mood: PetStatus.MoodState = .normal

    /// 是否處於「工作中」。focus session 進行中為 true。
    private(set) var isWorking: Bool = false

    /// 是否已經呼叫過 bind 至少一次。供 view 判斷「初次顯示 vs 後續更新」。
    @ObservationIgnored
    private var hasBound: Bool = false

    init() {}

    /// 由 View 在 .onAppear 與 .onChange 時呼叫。
    ///
    /// **早期返回**：item 未變時不重建動畫引擎（即便 mood / isWorking 變了也只更新欄位）。
    /// 此 pattern 在 placeholder 階段是 noop，但接上 Rive 後會避免不必要的 RiveViewModel rebuild。
    func bind(item: ShopItem?, mood: PetStatus.MoodState, isWorking: Bool) {
        let itemUnchanged = hasBound && (currentItem?.id == item?.id)

        if !itemUnchanged {
            // item 變了（或第一次 bind）：未來這裡 teardown 舊 RiveViewModel + load 新 .riv 檔
            currentItem = item
        }
        self.mood = mood
        self.isWorking = isWorking
        hasBound = true
    }

    /// 由 View 在 .onDisappear 時呼叫；item 變更前的舊值清理也由 bind() 內部負責。
    ///
    /// 接上 Rive 後在此呼叫：
    /// ```
    /// riveViewModel?.stop()
    /// riveViewModel = nil
    /// ```
    /// 今天為 noop。
    func teardown() {
        // Stage 7 placeholder：僅清狀態旗標
        hasBound = false
    }

    deinit {
        // 防守：View 若未正確呼叫 teardown，至少別在 deinit 觸碰 MainActor-isolated 物件。
        // 此處只能依賴 ARC 自動釋放 stored properties，不能 await 任何東西。
    }
}
