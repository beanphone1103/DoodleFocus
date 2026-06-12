# App Store Metadata Draft

Last updated: 2026-05-22

## App Name

DoodleFocus

## Subtitle

可愛寵物陪你專注完成待辦

## Promotional Text

用柔和手繪寵物、專注計時、每日任務與可收集夥伴，把每一次小小的完成感累積成穩定習慣。

## Description

DoodleFocus 是一款結合專注計時、待辦任務與可愛寵物陪伴的效率 App。

開始一次專注，寵物會跟著你的任務類型進入學習、工作、運動或生活情境。完成專注可以獲得金幣、維持連勝天數，並逐步解鎖新的夥伴與裝飾。當你離開太久，寵物也會用溫和的提醒把你帶回正在做的事。

主要功能：

- 專注計時與任務綁定
- 主任務、子任務與任務標籤
- 手繪水彩風格寵物動畫
- 每日任務、金幣、連勝與收集要素
- 本地通知提醒與 streak 保護
- StoreKit 訂閱架構與還原購買支援

資料以裝置本機為主，不需要建立帳號就能開始使用。

## Keywords

focus,timer,pomodoro,todo,habit,pet,study,productivity,專注,番茄鐘,待辦,習慣,學習,寵物

## Subscription Review Notes

DoodleFocus includes StoreKit 2 subscription support for Premium:

- Monthly: `name.ben.DoodleFocus.premium.monthly`
- Annual: `name.ben.DoodleFocus.premium.annual`
- Restore Purchases is available from the Shop screen navigation bar.
- Restore Purchases is also available inside the Premium paywall.
- Manage Subscriptions is available inside the Premium paywall and opens Apple's subscription management page.
- Purchases are validated through StoreKit 2 verified transactions and current entitlements.
- Premium currently enables streak protection / streak freeze behavior and is the planned entitlement path for Premium-only companions and future advanced companion features.

Final Premium feature wording should match the App Store Connect product configuration before submission.

## Privacy Notes

Draft privacy position:

- No account required.
- Focus sessions, tasks, pet status, coins, streak, and local preferences are stored on device.
- Local notifications are used for focus reminders and streak protection.
- No third-party tracking is implemented in the current app code.
- StoreKit transactions are handled by Apple through StoreKit 2 for subscription purchase and restore.

Privacy Nutrition Labels should be finalized after confirming analytics, crash reporting, server sync, and support tooling choices.

Draft public policy source: `APP_STORE_PRIVACY_POLICY_DRAFT.md`

The app also includes an in-app privacy and support sheet from the Shop screen. Published Support URL and Privacy Policy URL still need to be hosted and entered in App Store Connect before submission.

## Review Notes

Suggested App Review note:

DoodleFocus is a local-first focus timer and task companion. Notification permission is requested only after the user starts a focus session. The app uses local notifications for focus reminders and streak protection. StoreKit 2 subscriptions can be tested with the included product IDs. Restore Purchases is available from the Shop screen and inside the Premium paywall. No account is required for normal use; tasks, focus state, pet status, coins, and streak information are stored locally on device.

The Premium paywall includes a Manage Subscriptions link to Apple's account subscription page. The Shop screen includes an in-app privacy and support sheet for review context.

## Screenshot Checklist

- Home screen with active pet and timer controls.
- Running focus session with working pet animation.
- Task list with tags and subtasks.
- Shop with collectible pets and restore purchases visible.
- Daily mission / streak state.
- Notification permission flow, if needed for review notes.

## URLs To Finalize

- Support URL: publish `APP_STORE_SUPPORT_DRAFT.md` before App Store submission.
- Privacy Policy URL: publish `APP_STORE_PRIVACY_POLICY_DRAFT.md` before App Store submission.
- Marketing URL: optional
