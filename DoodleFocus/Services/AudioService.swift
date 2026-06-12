//
//  AudioService.swift
//  DoodleFocus
//
//  R1 設計系統 — 聲景服務（Stub）
//
//  視覺/聽覺 DNA：專注模式提供柔和的白噪音陪伴
//
//  R1 階段：
//  - 完成 AVAudioSession 設置（`.playback` + `.mixWithOthers`）
//  - 提供完整 Soundscape API 與狀態追蹤
//  - 實際播放暫時 no-op（未載入音檔），所有 state 切換有效
//
//  R4 階段（資產到位）：
//  - 在 Bundle 加入 rain.m4a / cafe.m4a / forest.m4a
//  - playInternal() 替換為 AVAudioPlayer 實作
//
//  AVAudioSession 策略：
//  - .playback：專注時鎖定螢幕仍持續播放
//  - .mixWithOthers：與使用者自己的音樂並存（不打斷 Apple Music / Spotify）
//  - 進入 focus 才 activate；退出 focus deactivate（節省電量 + 不阻擋其他 app）
//

import AVFoundation
import os

/// 聲景服務（白噪音 / 環境音）
@MainActor
@Observable
final class AudioService {

    /// 預備上線的聲景清單；實際資產 R4 補
    enum Soundscape: String, CaseIterable, Identifiable, Sendable {
        case off       // 關閉（無聲）
        case rain      // 雨聲
        case cafe      // 咖啡店
        case forest    // 森林

        var id: String { rawValue }

        /// 顯示名稱
        var displayName: String {
            switch self {
            case .off:    return "關閉"
            case .rain:   return "雨聲"
            case .cafe:   return "咖啡店"
            case .forest: return "森林"
            }
        }

        /// 對應 SF Symbol（settings 頁圖示用）
        var systemImage: String {
            switch self {
            case .off:    return "speaker.slash"
            case .rain:   return "cloud.rain"
            case .cafe:   return "cup.and.saucer"
            case .forest: return "tree"
            }
        }

        /// 對應 bundle 內音檔名（不含副檔名）；off 為 nil
        /// 實際檔案 R4 加入 target
        var bundleResourceName: String? {
            switch self {
            case .off:    return nil
            case .rain:   return "soundscape_rain"
            case .cafe:   return "soundscape_cafe"
            case .forest: return "soundscape_forest"
            }
        }
    }

    private static let logger = Logger(subsystem: "name.ben.DoodleFocus", category: "Audio")

    // MARK: - 對外狀態

    /// 當前選定的聲景
    private(set) var currentSoundscape: Soundscape = .off

    /// 是否正在播放
    private(set) var isPlaying: Bool = false

    /// 音量（0.0–1.0）
    private(set) var volume: Float = 0.6

    // MARK: - 內部狀態

    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var sessionActivated: Bool = false

    init() {}

    // MARK: - Public API

    /// 切換聲景。若當前 isPlaying，新聲景會立即接續播放（淡入淡出由 caller 處理）。
    func setSoundscape(_ scape: Soundscape) {
        let old = currentSoundscape
        guard scape != old else { return }
        currentSoundscape = scape
        Self.logger.info("Soundscape: \(old.rawValue, privacy: .public) → \(scape.rawValue, privacy: .public)")
        if isPlaying {
            // 重啟播放器 with 新音檔
            stopInternal()
            startInternal()
        }
    }

    /// 設定音量
    func setVolume(_ value: Float) {
        let clamped = min(max(value, 0), 1)
        volume = clamped
        player?.volume = clamped
    }

    /// 開始播放（進入 focus 時呼叫）
    func play() {
        guard !isPlaying else { return }
        guard currentSoundscape != .off else { return }
        activateSessionIfNeeded()
        startInternal()
        isPlaying = true
    }

    /// 暫停（focus pause 時呼叫；保留 audio session）
    func pause() {
        guard isPlaying else { return }
        player?.pause()
        isPlaying = false
        Self.logger.info("Paused")
    }

    /// 完全停止並釋放 audio session（focus 結束時呼叫）
    func stop() {
        stopInternal()
        deactivateSession()
        isPlaying = false
    }

    // MARK: - 私有實作

    private func startInternal() {
        guard let resourceName = currentSoundscape.bundleResourceName else { return }

        // R1：音檔尚未加入 bundle，loadFromBundle 會 nil；保留 state 切換有效
        guard let url = Self.loadFromBundle(resourceName: resourceName) else {
            Self.logger.notice("Audio asset not in bundle yet: \(resourceName, privacy: .public). State updated but no playback.")
            return
        }

        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.numberOfLoops = -1            // 無限循環
            p.volume = volume
            p.prepareToPlay()
            p.play()
            self.player = p
            Self.logger.info("Playing: \(resourceName, privacy: .public)")
        } catch {
            Self.logger.error("AVAudioPlayer init failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func stopInternal() {
        player?.stop()
        player = nil
    }

    /// 啟用 audio session：.playback + .mixWithOthers
    /// .mixWithOthers 確保不打斷使用者的 Apple Music / Spotify
    private func activateSessionIfNeeded() {
        guard !sessionActivated else { return }
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [.mixWithOthers])
            try session.setActive(true, options: [])
            sessionActivated = true
            Self.logger.info("AVAudioSession activated: .playback + .mixWithOthers")
        } catch {
            Self.logger.error("AVAudioSession activation failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    private func deactivateSession() {
        guard sessionActivated else { return }
        do {
            try AVAudioSession.sharedInstance().setActive(false, options: [.notifyOthersOnDeactivation])
            sessionActivated = false
            Self.logger.info("AVAudioSession deactivated")
        } catch {
            // 失敗時保留 sessionActivated = true 等下次重試
            Self.logger.error("AVAudioSession deactivate failed: \(error.localizedDescription, privacy: .public)")
        }
    }

    /// 從 main bundle 載入音檔（嘗試 m4a 優先，後備 mp3 / wav）
    private static func loadFromBundle(resourceName: String) -> URL? {
        let extensions = ["m4a", "mp3", "caf", "wav"]
        for ext in extensions {
            if let url = Bundle.main.url(forResource: resourceName, withExtension: ext) {
                return url
            }
        }
        return nil
    }
}
