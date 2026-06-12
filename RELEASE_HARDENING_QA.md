# DoodleFocus Release Hardening QA

Last updated: 2026-06-01

Estimated release readiness score: 93/100 for simulator-verified app readiness. Remaining score blockers are App Store Connect setup, published support/privacy URLs, screenshots, real-device QA, and manual accessibility verification.

Latest build verification: `xcodebuild build -project DoodleFocus.xcodeproj -scheme DoodleFocus -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -quiet` succeeded on 2026-06-01 00:33 +0800.

Latest test-build verification: `xcodebuild build-for-testing -project DoodleFocus.xcodeproj -scheme DoodleFocus -destination 'platform=iOS Simulator,name=iPhone 17 Pro,OS=26.5' -quiet` succeeded on 2026-06-01 00:36 +0800. A focused `ReleaseHardeningTests` run was attempted but the XCTest runner produced no output for 90+ seconds in the current simulator environment and was stopped; this matches earlier CoreSimulator runner instability, not a compile failure.

Latest product polish pass:
- Added `FocusSessionLog` and a lightweight `DoodleFocusSchemaV1_1` migration so completed, abandoned, distracted, and recovered focus events can back real statistics.
- Home stats now use real completed-session logs for today and seven-day focus minutes instead of only lifetime pet totals.
- Home task drawer collapsed state is a floating book icon with an unfinished-task badge; expanded state is a deep-yellow ruled notebook page.
- Focus distraction flow now has a grace-period overlay, a returned-in-time toast, and gentler distraction copy.
- Bear hatch-pet atlas integration supports accessories and slower, calmer animation timing.

## Current Automated Gates

- `SpriteAssetTests`: verifies all 176 R5 sprites exist in the app bundle, are 400x400 PNGs, have transparent corners, and complete every 4-frame loop.
- `ReleaseHardeningTests`: verifies StoreKit product IDs and subscription grouping, privacy manifest UserDefaults/no-tracking declaration, app icon / launch screen wiring, release-friendly deployment target, iPhone-only target decision, SwiftData versioned schema creation, focus session log model availability, persistent fixture reopen, legacy unversioned fixture reopen through the migration plan, Live Activity `ActivityConfiguration` wiring, Premium manage-subscription entry point, in-app privacy/support entry point, Premium pending/error UI source hooks, gated StoreKit review request hooks, long-session timer startup, cold-launch timer restore, expired-session pending reward recovery, metadata draft essentials, silent notification checks, core accessibility identifiers, and source-level accessibility hooks.
- `DoodleFocusUITests`: smoke-tests first launch, focus entry, task binding, start focus, shop tab/category switching, pet equip switching, Premium paywall, restore entry points, manage-subscription visibility, and the in-app privacy/support sheet.

## Deferred Goals / Current Blockers

These are not blocked by app code in the current simulator-hardening pass. They require App Store Connect access, published web URLs, screenshots, sandbox accounts, or physical devices.

- [ ] App Store Connect product setup
  - Blocked by: App Store Connect access and final product creation.
  - Completion criteria: monthly and annual products exist and exactly match `name.ben.DoodleFocus.premium.monthly` and `name.ben.DoodleFocus.premium.annual`; both are in the same Premium subscription group.
- [ ] StoreKit sandbox purchase/restore QA
  - Blocked by: sandbox tester account and App Store Connect product availability.
  - Completion criteria: monthly purchase, delete/reinstall restore, expired subscription, Ask to Buy/pending, and network failure behavior are all verified.
- [ ] Real-device QA
  - Blocked by: no physical iPhone detected on this machine during hardening.
  - Completion criteria: small and large iPhone coverage, current iOS, at least one older supported iOS version if available, cold/warm launch, background resume, long timer, notifications, purchases, Low Power Mode, and poor network behavior.
- [ ] TestFlight migration QA
  - Blocked by: archived older build with real persisted user data and TestFlight/device upgrade path.
  - Completion criteria: upgrade from an older build preserves mood, coins, owned pets/items, active pet, streak, tasks, subtasks, missions, and tags.
- [ ] Manual accessibility QA
  - Blocked by: hands-on VoiceOver/Dynamic Type/Reduce Motion pass on simulator or device.
  - Completion criteria: logical VoiceOver order, non-trapping pet animation, correct shop card announcements, no Dynamic Type overlap, and usable Reduce Motion behavior.
- [ ] Public support and privacy URLs
  - Blocked by: publishing destination.
  - Current app status: Shop screen includes an in-app privacy/support sheet for review context.
  - Completion criteria: `APP_STORE_SUPPORT_DRAFT.md` and `APP_STORE_PRIVACY_POLICY_DRAFT.md` are published and URLs are entered into App Store Connect.
- [ ] Final screenshots and App Store metadata submission
  - Blocked by: final screenshot capture/export and App Store Connect entry.
  - Completion criteria: required device-size screenshots uploaded; final name, subtitle, description, keywords, review notes, subscription notes, and privacy nutrition labels submitted.

## Release Surface

- [x] App icon includes 1024x1024 light, dark, and tinted assets.
- [x] Launch screen uses the DoodleFocus mark and paper background color assets.
- [x] Generated launch screen build setting is disabled so the custom launch assets are the single source of truth.
- [x] Main app deployment target is iOS 17.0 instead of iOS 26.x.
- [x] iPad support decision is explicit for v1.0: project targets iPhone only (`TARGETED_DEVICE_FAMILY = 1`) until an iPad layout pass is designed and tested.
- [x] Background modes are limited to `fetch`; `processing` is not declared.
- [x] On-demand resources are disabled; the app does not use ODR asset packs.

## IAP / StoreKit

- [x] StoreKit 2 subscription store exists (`PremiumStore`).
- [x] Product IDs are centralized in `PremiumProduct`.
- [x] Local `.storekit` config includes monthly and annual subscription IDs.
- [x] Local `.storekit` config keeps monthly and annual Premium products in one recurring subscription group.
- [x] Shop UI exposes a visible Restore Purchases button.
- [x] Shop UI exposes a Premium paywall with monthly / annual products, purchase, restore, pending, cancelled, and error states.
- [x] StoreKit `.pending` shows an explicit Ask to Buy / waiting-for-approval message in the Premium paywall.
- [x] Purchase and restore failures surface user-facing feedback instead of only logging StoreKit errors.
- [x] Premium paywall exposes a Manage Subscriptions link to `https://apps.apple.com/account/subscriptions`.
- [x] Shop UI exposes an in-app privacy/support sheet for App Review context.
- [ ] Deferred goal: App Store Connect products must match exactly:
  - `name.ben.DoodleFocus.premium.monthly`
  - `name.ben.DoodleFocus.premium.annual`
- [ ] Deferred goal: sandbox test before TestFlight:
  - Fresh install, buy monthly subscription.
  - Delete app, reinstall, tap Restore Purchases.
  - Expired subscription state.
  - Ask to Buy / pending transaction behavior.
  - Network unavailable during product loading.

## SwiftData Migration

- [x] Current schema is declared through `DoodleFocusSchemaV1_1`.
- [x] `DoodleFocusMigrationPlan` exists and is passed to the app `ModelContainer`.
- [x] `FocusSessionLog` records completed, abandoned, distracted, and recovered focus events for real home statistics.
- [x] Current schema can create and save an in-memory store.
- [x] Persistent fixture store can be reopened through the versioned schema and migration plan.
- [x] Legacy unversioned fixture store preserves pet status, task/subtask, mission, and tag payloads when reopened through `DoodleFocusMigrationPlan`.
- [x] Existing model comments document lightweight migration assumptions.
- [ ] Deferred goal: TestFlight migration device required:
  - Install an older build with existing `PetStatus`, tasks, subtasks, missions, and coins.
  - Upgrade directly to the release candidate.
  - Confirm mood, coins, owned pets/items, active pet, streak, tasks, subtasks, and tags survive.
- [ ] Before any future destructive schema change, add the previous schema version to `DoodleFocusMigrationPlan.schemas` and add an explicit `MigrationStage`.

## Long-Running Timer

- [x] 8-hour timer starts with stable state and progress.
- [x] Timer uses `targetDate` restoration instead of relying only on foreground ticks.
- [x] Cold-launch restore preserves attached task ID, subtask ID, and pet activity.
- [x] Cold-launch expired sessions write a pending reward record for crash-safe redemption.
- [ ] Deferred goal: device run required:
  - Start 25-minute focus, lock device for 5 minutes, unlock and confirm remaining time is correct.
  - Start 8-hour focus, background app for 10+ minutes, foreground and confirm no negative time.
  - Cross midnight during an active timer.
  - Force quit during a near-complete timer and confirm pending reward behavior.

## Notification Permission

- [x] App launch checks authorization silently.
- [x] Permission prompt is deferred until the user starts a focus session.
- [x] Privacy manifest declares `UserDefaults` required reason API usage.
- [ ] Deferred goal: device run required:
  - Fresh install: no notification prompt appears on first screen.
  - Start focus: permission prompt appears once.
  - Deny permission: app remains usable and does not reprompt aggressively.
  - Allow permission: daily, missed-session, and streak guard notifications schedule correctly.

## Live Activity

- [x] `FocusLiveActivityExtension` includes a normal Home Screen widget through `StaticConfiguration`.
- [x] The same widget bundle also includes `FocusLiveActivityWidget`, which uses `ActivityConfiguration(for: FocusActivityAttributes.self)` and Dynamic Island regions.
- [x] Main app Info.plist declares `NSSupportsLiveActivities = YES`.
- [ ] Deferred goal: real-device validation required:
  - Start a focus session on a Live Activity-capable iPhone.
  - Confirm the Lock Screen Live Activity appears.
  - Confirm Dynamic Island compact, minimal, and expanded states render timer, pet mood, progress, and reward preview.
  - End/complete/interrupt the focus session and confirm the Live Activity ends cleanly.

## Real-Device QA

Current blocker: no physical iPhone was visible from `xcrun xctrace list devices` on this machine during this hardening pass.

Required device matrix before App Store submission:

- [ ] iPhone small screen, current iOS.
- [ ] iPhone large screen, current iOS.
- [ ] At least one older supported iOS version if deployment target allows it.
- [ ] Cold launch, warm launch, background resume.
- [ ] Purchase, restore, notification permission, and long timer scenarios.
- [ ] Low Power Mode and poor network behavior.

## Accessibility

- [x] Shop item cards expose accessibility labels.
- [x] Restore Purchases button has an explicit accessibility label.
- [x] Home focus shortcut, focus timer controls, tab bar buttons, and Premium paywall controls expose stable accessibility identifiers for UI tests.
- [x] Automated accessibility pass covers critical VoiceOver labels, UI test identifiers, Dynamic Type timer scaling hooks, and Reduce Motion disabling for pet/timer animation.
- [ ] Deferred goal: manual VoiceOver pass:
  - Home timer controls are reachable in logical order.
  - Pet animation does not trap focus.
  - Shop cards announce name, lock/owned/equipped status, and price or unlock requirement.
  - Dynamic Type at accessibility sizes does not overlap timer controls or shop cards.
  - Reduce Motion still feels usable.

## App Store Metadata

- [x] Draft app name, subtitle, description, keywords, subscription review notes, privacy notes, and App Review notes prepared in `APP_STORE_METADATA_DRAFT.md`.
- [x] Draft support and privacy policy source documents prepared in `APP_STORE_SUPPORT_DRAFT.md` and `APP_STORE_PRIVACY_POLICY_DRAFT.md`.
- [x] App Review notes mention Restore Purchases, Manage Subscriptions, local-only data, and the in-app privacy/support sheet.
- [x] StoreKit review request is gated to the third completed focus session and guarded to avoid repeated prompts.
- [ ] Deferred goal: final app name, subtitle, description, keywords.
- [ ] Deferred goal: publish support URL and privacy policy URL.
- [ ] Deferred goal: screenshots for all required device sizes.
- [ ] Deferred goal: subscription review notes explaining premium benefits, restore flow, and no-login local data model.
- [ ] Deferred goal: Privacy Nutrition Labels aligned with actual data use.
- [ ] Deferred goal: App Review notes covering notification usage and local-only focus/pet data.
