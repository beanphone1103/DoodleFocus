# DoodleFocus App Completeness Review

Last updated: 2026-06-01

## Overall Score

Current estimate: 89 / 100

DoodleFocus is now close to App Store release quality. The core app loop, visual identity, data model, StoreKit foundation, release-surface tests, main screen, shop, pet profile, sprite QA, hatch-pet bear animation, home notebook task drawer, and real focus-session statistics are strong. The remaining gap to 90+ is mostly final release confidence: real-device verification, App Store URL publishing, screenshot readiness, manual accessibility, and subscription/live-activity edge cases.

## Score Breakdown

| Area | Score | Notes |
|---|---:|---|
| Core focus/task loop | 9.2 / 10 | Timer, task binding, subtasks, tags, rewards, crash-safe pending reward, background restoration, and focus session logs are implemented. |
| Pet and collection loop | 9.0 / 10 | Pet profile, naming, equipment, owned accessories, coins, moods, and hatch-pet bear atlas animation are stronger. |
| Visual/UI quality | 9.0 / 10 | Home now uses a room-like pet scene, book-icon task entry, deep-yellow ruled notebook drawer, and larger bottom stats. Remaining work is screenshots and manual layout checks on device sizes. |
| Sprite asset quality | 9.2 / 10 | 176 R5 animation frames are guarded by tests for existence, size, transparency, position stability, and color consistency. |
| StoreKit/IAP readiness | 8.0 / 10 | Premium, restore, and subscription management exist. Remaining risk: sandbox purchase QA, pending/Ask-to-Buy messaging, final App Store Connect product wording. |
| Data migration/stability | 8.9 / 10 | Versioned SwiftData schema, lightweight V1->V1.1 migration, focus session log model, persistent fixture, and legacy fixture tests exist. Remaining risk: TestFlight upgrade on a real device. |
| Accessibility | 7.8 / 10 | Automated labels/identifiers and Reduce Motion support are improved. Remaining risk: manual VoiceOver order, Dynamic Type overlap, and color contrast pass. |
| App Store compliance | 8.2 / 10 | Metadata, privacy, support drafts, privacy manifest, restore, manage subscription, and review notes are prepared. Remaining blocker: published URLs and final screenshots. |
| Device/runtime QA | 6.8 / 10 | Simulator build/tests pass, but real-device Live Activity, long timer, notification, purchase, and low-power behavior are not yet verified. |
| Code organization | 8.6 / 10 | Source tree is now organized by App, DesignSystem, Features, Models, Services, Shared. Git still shows moves as delete/new until staged. |

## What Is Already Strong

- App icon, launch screen, iOS 17 target, background modes cleanup, ODR off, privacy manifest, StoreKit config, Premium paywall, restore purchases, and manage subscription are in place.
- SwiftData uses `DoodleFocusSchemaV1_1` and `DoodleFocusMigrationPlan`; `FocusSessionLog` powers real today/seven-day statistics.
- UI tests cover main release flows, including focus entry, task drawer behavior, shop category switching, Premium/restore paths, and pet naming/equipment flows.
- `SpriteAssetTests` now lock sprite frame existence, 400x400 canvas size, transparent corners, positional stability, and color material consistency.
- Generic iOS build succeeds with `CODE_SIGNING_ALLOWED=NO`.
- Focused `SpriteAssetTests` passed on iOS 26.5 iPhone 17 simulator.

## Main Reasons It Is Not Yet 90+

1. Real-device QA is still deferred.
   Live Activity, Dynamic Island, local notifications, long background timers, low power mode, and StoreKit sandbox behavior need physical-device confirmation.

2. App Store submission assets are drafts, not published.
   Privacy Policy URL and Support URL still need to be hosted, screenshots need to be prepared, and final App Store Connect metadata must match actual Premium benefits.

3. Accessibility needs a manual pass.
   Automated checks are useful, but VoiceOver reading order, Dynamic Type at accessibility sizes, and contrast need human inspection.

4. XCTest simulator execution remains flaky in this environment.
   Build and build-for-testing succeed, but focused XCTest execution can hang without output. A clean simulator/device test pass is still needed before release confidence reaches 90+.

5. The working tree is organized but not yet staged as moves.
   This is not an app bug, but it makes review/commit risk higher until `git add -A` or equivalent staging confirms the intended rename/move set.

## Priority Todo List

### P0 - Needed To Cross 90

- Publish Privacy Policy URL from `APP_STORE_PRIVACY_POLICY_DRAFT.md`.
- Publish Support URL from `APP_STORE_SUPPORT_DRAFT.md`.
- Add final URLs to App Store Connect and verify any in-app support/privacy links.
- Run real-device Live Activity QA:
  - Lock Screen Live Activity appears.
  - Dynamic Island compact/minimal/expanded states render correctly.
  - Ending/completing/interruption closes the activity cleanly.
- Run real-device long timer QA:
  - Lock device during an active session.
  - Background for 10+ minutes.
  - Force quit near completion and confirm pending reward.
  - Cross-midnight behavior.
- Run StoreKit sandbox QA:
  - Subscribe monthly.
  - Subscribe annual.
  - Restore purchase.
  - Expired/cancelled entitlement refresh.
  - Pending/Ask-to-Buy state.
- Manual accessibility pass:
  - VoiceOver order on Home, Focus, Shop, Pet.
  - Dynamic Type accessibility sizes.
  - Reduce Motion behavior.
  - Color contrast for low-saturation hand-drawn text.
- Prepare App Store screenshots for required iPhone sizes.

### P1 - Strong Release Polish

- Add a tiny first-run onboarding or empty-state hint for the pet/focus/reward loop.
- Re-run full `xcodebuild test` after simulator service is stable.
- Stage source tree moves cleanly and review `git diff --stat` before committing.
- Update `RELEASE_HARDENING_QA.md` with the latest sprite stability work and test evidence.

### P2 - Post-Submission Or v1.1

- Add English App Store metadata and screenshots.
- Consider in-app English localization later if targeting non-Chinese markets.
- Add crash reporting only if privacy policy and nutrition labels are updated accordingly.
- Add memory-warning cleanup or LRU behavior to `SpriteImageCache`.
- Decide final iPad strategy: iPhone-only in App Store Connect or true iPad adaptive layout.
- Add Instruments profiling on a lower-end device.

## Latest Verification Evidence

- `xcodebuild build -project DoodleFocus.xcodeproj -scheme DoodleFocus -destination 'generic/platform=iOS' CODE_SIGNING_ALLOWED=NO build`: succeeded.
- `xcodebuild test -project DoodleFocus.xcodeproj -scheme DoodleFocus -destination 'platform=iOS Simulator,OS=26.5,id=7FB5EE9B-3B2B-48C3-9C4E-5B85C9C80E1D' -only-testing:DoodleFocusTests/SpriteAssetTests`: succeeded.
- Sprite stability QA:
  - Position groups over 8px drift: 0.
  - Max position score: 0.5px.
  - Color groups over high-drift threshold: 0.
  - Transparent corner warnings: 0.

## Current Workspace Notes

- The repo currently shows many deletes and new files because source files were reorganized into feature folders. This is expected, but should be staged/reviewed carefully before commit.
- There are multiple simulator device entries on the machine. Prefer explicit UDID when running simulator tests to avoid accidental parallel clone/device confusion.
- Physical device QA remains intentionally deferred until requested.

## Suggested Next Session Prompt

請接續 DoodleFocus 目前 87/100 的 release readiness 進度，目標推到 90+。

目前已完成：主畫面重設計、商店本週新品/今日優惠、寵物頁、資料夾整理、sprite 色差修正、sprite 位置穩定性修正，以及 `SpriteAssetTests` 回歸測試。最近驗證：generic iOS build 成功，`DoodleFocusTests/SpriteAssetTests` 在 iOS 26.5 iPhone 17 simulator 通過。

請先閱讀 `/Users/chenbingfeng/Desktop/DoodleFocus/DoodleFocus/APP_COMPLETENESS_REVIEW.md` 和 `RELEASE_HARDENING_QA.md`，不要覆蓋既有改動。優先處理 P0/P1 中可以在模擬器或程式碼內完成的項目：StoreKit pending/error UI、SKStoreReviewRequest 觸發、手動 QA 文件更新、App Store URL/in-app link 檢查、完整 xcodebuild build/test。先不要做實機 QA，除非我明確要求。
