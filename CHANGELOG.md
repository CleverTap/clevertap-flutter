## CHANGE LOG

### Version 5.0.0 *(11 December 2026)*
-------------------------------------------
**What's new**

* **[Android Platform]**
  * Supports [CleverTap Android SDK v9.0.1](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-901-december-11-2026), which includes all the changes of [v9.0.0](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-900-december-3-2026).
  * If your app uses Push Templates, Geofence or Huawei Push, update them together with the core SDK: Push Templates 2.8.0, Geofence 1.5.0 and Huawei Push 1.6.0. See the [Android SDK 9.0.0 upgrade guide](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/UPGRADING_TO_9.0.0.md).
  * Adds support for Android 17 (API 37). Your app needs nothing new to use it: `compileSdk` 35+, Android Gradle Plugin 8.1.1+ and `minSdk` 23, the same as before.
  * If your app targets Android 17, it can no longer keep a portrait lock on tablets (600dp and up). Portrait-only In-Apps are not shown in landscape, except header, footer and PIP In-Apps. Select both Portrait and Landscape when you create the campaign.
  * The SDK now also tries to send queued events when the app moves to the background. Offline events stay queued and are sent later.
  * `CleverTapLaunchConfig` now accepts a nullable `config`, because `CleverTapInstanceConfig.createInstance` returns a nullable value in Android SDK 9.0.0. Kotlin apps can pass the result directly. A launch config with a null config is skipped with a warning.

* **[iOS Platform]**
  * Supports [CleverTap iOS SDK v7.9.2](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-792-december-1-2026).
  * Advanced In-App Builder Interstitial (center) In-Apps now draw their overlay edge to edge, behind the status bar and home indicator. Advanced In-App Builder Footer In-Apps now sit flush with the bottom edge of the screen.
  * Adds support for Xcode 27 and iOS 27. Apps built with the iOS 26 SDK or later must adopt the `UIScene` lifecycle, or they fail to launch on iOS 27. The only CleverTap feature affected is deep link attribution through `openURL` swizzling; push handling is unchanged. See [Integrate-iOS](doc/Integrate-iOS.md) and the example app for a reference `SceneDelegate` and scene manifest, and the native [iOS 27 Support doc](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/docs/iOS27Support.md).

**Breaking Changes**
* **[All Platforms]**
  * The minimum Flutter version is now **3.24.0** (Dart 3.5), previously 1.17.0. On Flutter older than 3.35, set `compileSdk` 35+, Gradle 8.0+, Android Gradle Plugin 8.1.1+, Kotlin Gradle plugin 1.8.22+ and `minSdk` 23+ in your app, because Flutter's defaults are lower. On Flutter older than 3.50, set iOS 15.0 as described below.

* **[iOS Platform]**
  * The minimum iOS version is now **iOS 15.0** (previously iOS 9.0 for CocoaPods and iOS 13.0 for Swift Package Manager). Set `platform :ios, '15.0'` in your app's `ios/Podfile`, raise the Runner target's deployment target to 15.0, and force `IPHONEOS_DEPLOYMENT_TARGET` to `15.0` in `post_install` after `flutter_additional_ios_build_settings`, as Xcode 27 refuses to build anything lower. See [Integrate-iOS](doc/Integrate-iOS.md).
  * CleverTap iOS SDK 7.9.2 is not on CocoaPods trunk. It is only in CleverTap's own specs repo. Add both `source` lines to the top of your app's `ios/Podfile`, then run `pod install --repo-update` from the `ios/` directory. Without them, `pod install` fails. See [Integrate-iOS](doc/Integrate-iOS.md#cocoapods-source-required-to-keep-receiving-updates).

    ```ruby
    source 'https://github.com/CleverTap/podspecs.git'
    source 'https://cdn.cocoapods.org/'
    ```

* **[Android Platform]**
  * Kotlin code in your app that calls the CleverTap Android SDK directly may need null-safety fixes. Android SDK 9.0.0 marks values that can be null as `T?`, for example `CleverTapInstanceConfig.createInstance()`, `CleverTapAPI.instanceWithConfig()`, `cleverTapID` and the plugin's `CleverTapLaunchConfig.config`. Java code is not affected. See the [Android SDK 9.0.0 upgrade guide](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/UPGRADING_TO_9.0.0.md).
  * The plugin's Android module now declares `minSdk` 23, the same as the CleverTap Android SDK. If your app uses `tools:overrideLibrary="com.clevertap.android.sdk"` to support an older Android version, also add `com.clevertap.clevertap_plugin` to it.
  * ExoPlayer (`com.google.android.exoplayer2`) is no longer supported. **Add AndroidX Media3 to your app's `android/app/build.gradle` before updating.** Without Media3, video and audio In-Apps are not shown, and App Inbox messages with video or audio are removed from the device. See [Migrating from ExoPlayer to Media3](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/EXAMPLES.md#migrating-from-exoplayer-to-androidx-media3).

**Bug Fixes**
* **[Android Platform]**
  * Fixes client-side In-Apps not being removed when the server sends an empty list.
  * Accounts created with `createInstance` after the app has started now send App Launched and can show In-Apps right away, instead of waiting until the app next comes to the foreground.
  * Fixes a stopped In-App campaign being shown again on a later app start. In-Apps waiting in the SDK's saved queue are now removed when a new session starts: when the app starts, when the user comes back after more than 20 minutes, or when `onUserLogin` switches to a different user. This is the same as the iOS SDK. In-Apps that were waiting when the session ended are no longer shown in the next session.
  * Fixes two SDK instances being created for the same account when it is first used from two threads at the same time, for example from a push receiver and the app.
  * Product Config and Feature Flag calls no longer fail with a `PlatformException` when the account has no controller, for example an analytics-only account. Product Config getters return `null`, `getFeatureFlag` returns the default value you pass, and other calls do nothing.
  * Fixes `eventGetDetail` failing with a `PlatformException` for an event that was never recorded. It now returns an empty map, the same as iOS.
  * Fixes `createNotificationChannelWithGroupIdAndSound` ignoring the `sound`. Android cannot change the sound of a channel that already exists, so to get the sound on devices that already have the channel, use a new channel id.
  * Fixes `getVariables` and the variables callbacks (`onVariablesChanged`, `onValueChanged` and similar) leaving out number variables bigger than 2,147,483,647, for example `5000000000`.
  * The payload of `onKilledStateNotificationClicked` now also includes number values bigger than 2,147,483,647, the same as the foreground push click. For example, it now has `omr_invoke_time_in_millis`.
* **[iOS Platform]**
  * Fixes events recorded after `onUserLogin` being queued again on every call and never sent.
  * Fixes In-App layouts on foldable iPhones to fit the active screen and avoid system UI. HTML In-Apps now resize correctly on rotation and unfolding, with close buttons positioned safely.
  * Fixes a full screen HTML In-App being pushed up under the status bar.
  * Fixes an Advanced In-App Builder Footer showing at a different height on iOS 26 and iOS 27.
  * Fixes App Inbox presentation under the `UIScene` lifecycle. App Inbox now opens on the key window of the foreground scene.

### Version 4.5.0 *(3 December 2026)*
-------------------------------------------
**What's new**

* **[Android and iOS Platform]**
  * Adds multi-instance support: one app can send to several CleverTap accounts at the same time. `CleverTapPlugin` keeps using the default account from `AndroidManifest.xml` / `Info.plist`, exactly as before. Each additional account gets a `CleverTapInstance` handle with the account methods and event handlers (for example `recordEvent`, `onUserLogin`, inbox, variables), and every call and event on a handle belongs to that account only. App-wide methods such as `createNotification`, `registerForPush` and `setDebugLevel` stay on `CleverTapPlugin`. See [Multi-Instance](doc/MultiInstance.md).
  * Adds launch configs, which create additional accounts natively at app start. Use them for any account that sends push notifications, so its push is shown and its tap reaches it even when the app was killed.
  * Custom templates and app functions work on every account. Definitions stay app-wide; each account presents its own.

**API changes**
* **[Android and iOS Platform]**
  * New API: `CleverTapPlugin.createInstance(CleverTapInstanceConfig config)` - Creates an additional account and returns its `CleverTapInstance` handle. Throws a `PlatformException` with code `EINVALID` (a config field is wrong) or `ECREATE` (the SDK could not create the account).
  * New API: `CleverTapPlugin.getInstance(String accountId)` - Returns the handle for an account that already exists (for example a launch-config account).
  * New classes: `CleverTapInstance`, `CleverTapInstanceConfig`, `CleverTapAndroidConfig`, `CleverTapIosConfig`, `CleverTapPushProvider`, and the enums `CleverTapLogLevel` and `CleverTapEncryptionLevel`.
* **[Android Platform]**
  * New API: `CleverTapPlugin.createLaunchInstances(Context, List<CleverTapLaunchConfig>)` and the `CleverTapApplication.launchConfigs()` hook - Create accounts in `Application.onCreate`.
* **[iOS Platform]**
  * New API: `-[CleverTapPlugin applicationDidLaunchWithOptions:launchConfigs:]` with `CleverTapPluginLaunchConfig` - Creates accounts in `didFinishLaunchingWithOptions`.

**Bug Fixes**
* **[Android Platform]**
  * Fixes a possible `NoSuchElementException` crash and lost early events when CleverTap events were sent from several threads.
  * Fixes `setCleverTapPushAmpPayloadReceivedHandler` never being called. Setting it now means your handler draws Push Amplification notifications (for example with `createNotification`); apps that do not set it keep SDK drawing, as before.
  * Fixes `getCleverTapID` sometimes answering twice and leaving a listener behind.
  * Fixes `customTemplateContextToString` always throwing a `PlatformException`.
  * Fixes `syncVariablesinProd`, `registerForPush`, `getInitialUrl` and `registerKilledStateNotificationClickedHandler` never completing their `Future`.
  * Fixes an uncaught `PlatformException` at every launch when `AndroidManifest.xml` has no CleverTap account.
  * Fixes an app crash (`IllegalStateException: Reply already submitted`) on every push rendered with `createNotification` when `AndroidManifest.xml` has no CleverTap account, and when the payload passed to `createNotification` is not valid JSON.
  * `processPushNotification` now works when `AndroidManifest.xml` has no CleverTap account. Before, it returned an error and the push was not processed.
* **[iOS Platform]**
  * Fixes `setCleverTapProfileSyncHandler` never being called.
  * Fixes `setCleverTapInAppNotificationShowHandler` never being called.
  * Fixes `fetchInApps`, `fetchInboxWithCallback`, `fetchVariables` and `getPushNotificationPermissionStatus` never completing when `Info.plist` has no CleverTap account. They now fail with a `PlatformException`, as on Android.
  * Fixes app functions calling the custom template handler instead of `setCleverTapCustomFunctionPresentHandler`. If your app handled app functions inside its template handler, move that code to the function handler.
  * Fixes `initializeInbox`, `showInbox`, `dismissInbox`, `suspendInAppNotifications`, `resumeInAppNotifications`, `promptPushPrimer`, `promptForPushNotification`, `syncVariables`, `syncVariablesinProd` and `clearInAppResources` never completing their `Future`.
  * `enablePersonalization` and `disablePersonalization` now take effect immediately, as on Android. Before, they applied at the next app launch.
* **[Android and iOS Platform]**
  * Fixes variables callbacks running too often: each `onVariablesChanged` (and the other variables callbacks) now runs once per change, as in the native SDKs. Before, with two callbacks each one ran twice, a `onOneTimeVariablesChanged` callback could run again, and `onValueChanged('a')` also ran for other variables.
  * Fixes `getInboxMessageForId` and `getDisplayUnitForId` with an unknown ID: both now return an empty map. Before, Android never answered (inbox) or threw (display unit), and iOS threw a `TypeError`.
  * Fixes variables callbacks never being called in an app that registers them (for example `CleverTapPlugin.onVariablesChanged`) without ever creating a `CleverTapPlugin()` object.

### Version 4.4.0 *(19 November 2026)*
-------------------------------------------
**What's new**

* **[Android Platform]**
  * Supports [CleverTap Android SDK v8.6.0](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-860-november-10-2026).
  * Hardens Send Test previews (In-App, App Inbox, Display Unit): a preview is shown only when the preview push actually reached the SDK. If your app renders push notifications itself, keep calling `pushNotificationViewedEvent(extras)` after showing the notification.
  * Improves handling of a very large In-App queue: the SDK now drops a queue that is too large to save or read instead of crashing with an `OutOfMemoryError`.

**Bug Fixes**
* **[Android Platform]**
  * Fixes a `TransactionTooLargeException` crash when a full-screen custom HTML In-App with a very large payload is shown.
  * Re-shows a full-screen In-App after the app is killed and reopened, if its time to live has not passed, without counting a second `Notification Viewed`.
  * Fixes an app start crash (`NoSuchMethodException: androidx.work.impl.WorkDatabase_Impl.<init>`) in minified release builds made with AGP 9.
  * Fixes SSL pinning (`CLEVERTAP_SSL_PINNING`) silently falling back to normal HTTPS. If you use pinning with a custom proxy or handshake domain, make sure its certificate chains to an Amazon Trust Services root, or SDK requests will fail. If pinning cannot be set up on a device, the SDK logs an error and uses normal HTTPS.
  * Adds compatibility with WorkManager 2.9.1 through 2.10.2.

### Version 4.3.0 *(23 October 2026)*
-------------------------------------------
**What's new**

* **[Android Platform]**
  * Supports [CleverTap Android SDK v8.5.0](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-850-october-15-2026).
  * Adds Native Display frequency caps. Call `pushDisplayUnitViewedEvent` once per real impression, as it now counts toward the caps.
  * Adds per-element view attribution for Native Display units.
  * The App-Launch In-App can now wait up to 3 seconds for personalized (recommendations) content before it is shown.
  * Supports [Live Updates](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTLIVEUPDATES.md) - a single ongoing notification that is refreshed in place over the course of a campaign. These arrive as standard push notifications and are rendered by the native SDK, so there is no Flutter API to call. Setup and any custom rendering are done on the Android side of your app.

* **[iOS Platform]**
  * Supports [CleverTap iOS SDK v7.9.0](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-790-october-15-2026).
  * Adds Native Display frequency caps. Call `pushDisplayUnitViewedEvent` once per real impression, as it now counts toward the caps.
  * Adds per-element view attribution for Native Display units.
  * Adds support for In-App campaigns personalized with recommendations, so only one In-App is shown on app launch. Native Display units from a recommendations response are now merged by unit ID instead of replacing the existing set.

* **[Web Platform]**
  * Supports [CleverTap Web SDK v3.1.0](https://github.com/CleverTap/clevertap-web-sdk/releases/tag/v3.1.0)

**API changes**
* **[Android and iOS Platform]**
  * New API: `pushDisplayUnitElementViewedEvent(unitId, additionalProperties)` - Records a view of a single element or slide of a Native Display unit.
  * New API: `fetchNativeDisplayMeta()` - Requests fresh Native Display frequency-cap rules mid-session.

**Bug Fixes**
* **[iOS Platform]**
  * Fixes In-App campaigns triggered by custom events not matching device and app properties.
  * Fixes discarded event names being stored and re-sent to the server on every request.
  * Fixes stored Client-Side and Server-Side In-Apps being cleared when the delivery mode was missing.
  * Fixes event name and property validation warnings being replayed on later calls.
* **[Android Platform]**
  * Fixes App-Launch In-Apps personalized with recommendations sometimes showing twice, and Native Display units being lost after a recommendations fetch.
  * Fixes App Inbox video not playing when switching to a tab that contains a video message.
  * Fixes "N times in D days/weeks" In-App and Native Display caps resetting a day (or week) late.


### Version 4.2.0 *(2 September 2026)*
-------------------------------------------
**What's new**

* **[Android Platform]**
  * Supports [CleverTap Android SDK v8.4.1](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-841-august-7-2026).
  * Custom-HTML header and footer in-apps now render when the host Activity is not a `FragmentActivity`. Opt in by adding the `CLEVERTAP_INAPP_FRAGMENTLESS_BANNERS` flag to your app's `AndroidManifest.xml`; default off, so existing integrations are unaffected.
  * Improves accessibility across in-app notifications and App Inbox with dynamic text scaling, screen-reader announcements and content descriptions, a larger 48dp dismiss-button tap area, and corrected carousel TalkBack navigation.

* **[iOS Platform]**
  * Adds Swift Package Manager (SPM) support alongside the existing CocoaPods integration - consumers can pick either package manager based on their project setup. Raises the minimum iOS deployment target to 13.0; projects below this are auto-promoted by Flutter's SPM tooling with a build log notice. See [Integrate-iOS-SPM.md](https://github.com/CleverTap/clevertap-flutter/blob/master/doc/Integrate-iOS-SPM.md) for setup and migration guidance.
  * Adds `UIScene` lifecycle support via a new `sceneWillConnectWithOptions:` method on `CleverTapPlugin`. Apps that use a `SceneDelegate` should call it from `scene(_:willConnectTo:options:)` so `getInitialUrl()` returns the deep link on a cold launch; apps that do not use the `UIScene` lifecycle need no changes.
  * Supports [CleverTap iOS SDK v7.8.1](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-781-august-7-2026).
  * Improves accessibility across in-app notifications and App Inbox with VoiceOver labels, a larger dismiss-button tap area, and better handling of image content descriptions.

* **[Android and iOS Platform]**
  * Adds Spin-the-Wheel and Scratch Card gamified templates to Advanced InApp Builder in-app notifications — campaign-driven, no app-side wiring needed.
  * Adds per-element click attribution to the in-app `Notification Clicked` event across all in-app templates, plus configurable dismiss gestures (swipe-to-dismiss, and tap-outside on iOS) that are also tracked as `Notification Clicked` events.

**API changes**
* **[Android and iOS Platform]**
  * New API: `dismissPipInApp()` - Dismisses the currently visible Picture-in-Picture (PIP) in-app notification. A no-op when no PIP in-app is visible, and other in-app types are never affected. Dismissing frees the in-app display slot, so pair it with `suspendInAppNotifications()` and `resumeInAppNotifications()` to keep a screen free of all in-apps.

**Bug Fixes**
* **[Android Platform]**
  * Fixes a critical issue where App Inbox messages were never saved on the device on Android 6.0 through Android 10 (API 23 – 29), leaving the inbox permanently empty. Affects every app using App Inbox on `v4.0.0` and `v4.1.0`; messages reappear automatically on the next inbox fetch after updating, with no code change required.
  * Fixes an `AbstractMethodError` crash when a Picture-in-Picture in-app notification played a video on Android 6.0 (API 23). Only affects apps whose `minSdkVersion` is below 24; the fix also covers in-app and App Inbox video playback.

* **[iOS Platform]**
  * Fixes `getAppLaunchNotification()` not being implemented on iOS, which caused a `PlatformException` (`MissingPluginException`) when called.
  * Fixes an issue where in-apps that were missed while the app was in the background were not shown when the app returned to the foreground.
  * Fixes an issue where the `Notification Clicked` event did not include deeplink properties for custom-HTML in-apps.
  * Fixes an issue where Advanced InApp Builder full-screen cover in-apps did not respect the device safe area.
  * Fixes an issue where client-side in-apps were not persisted when an empty campaign list was received.
  * Fixes a potential crash while saving variable diffs, and a potential crash when `syncVariables()` and concurrent variable updates ran at the same time.

* **[Android and iOS Platform]**
  * Fixes an issue where the built-in App Inbox did not repaint the message list after a pull-to-refresh — newly fetched messages only appeared after closing and reopening the inbox.

### Version 4.1.0 *(9 June 2026)*
-------------------------------------------
**What's new**

* **[Android Platform]**
  * Supports [CleverTap Android SDK v8.3.0](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-830-june-2026).

* **[iOS Platform]**
  * Supports [CleverTap iOS SDK v7.7.1](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-771-june-4-2026).
  * Silent-in-foreground push notifications via the `wzrk_sif:true` payload key — server-controlled, no app-side wiring needed when using `autoIntegrate`.

* **[Android and iOS Platform]**
  * App Inbox Cross-Device Sync — inbox state (read, deleted) syncs across a user's devices automatically. Includes a pull-to-refresh gesture in the built-in `showInbox()` view, throttled to once every 5 minutes.

* **[Web Platform]**
  * Supports [CleverTap Web SDK v2.7.2](https://github.com/CleverTap/clevertap-web-sdk/releases/tag/v2.7.2)
  * New API: `getVariants()` - Returns variants for the current user for A/B testing.


**API changes**
* **[Android and iOS Platform]**
  * New API: `fetchInbox()` - Triggers an on-demand App Inbox refresh (fire-and-forget), throttled to once every 5 minutes..
  * New API: `fetchInboxWithCallback()` - Triggers an on-demand App Inbox refresh and returns a `Future<bool?>` indicating success or failure, throttled to once every 5 minutes..
  * New API: `pushDisplayUnitElementClickedEvent(unitId, additionalProperties)` - Records a `Notification Clicked` event for a specific element within a Display Unit, enriched with caller-supplied `additionalProperties`.

**Bug Fixes**
* **[iOS Platform]**
  * Fixes a bug where server-side InApps evaluation IDs were being duplicated in UserDefaults.
  * Fixes a bug where apps were freezing when InApps were being shown in low network conditions.

### Version 4.0.1 *(26 May 2026)*
-------------------------------------------
**What's new**
* **[Web Platform]**
  * Supports [CleverTap Web SDK v2.7.1](https://github.com/CleverTap/clevertap-web-sdk/releases/tag/v2.7.1)
  * Adds null check for setLibrary function

### Version 4.0.0 *(23 April 2026)*
-------------------------------------------
**What's new**

* **[Android Platform]**
  * Supports [CleverTap Android SDK v8.1.0](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-810-april-17-2026).
  * Deprecates ExoPlayer integration. Migration to Media3 is required before Android SDK v9.0.0.
  * Upgrades `compileSDKVersion` to 36

* **[iOS Platform]**
  * Supports [CleverTap iOS SDK v7.6.0](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-760-april-17-2026).

* **[Android and iOS Platform]**
  * Adds support for Picture-in-Picture (PiP) in-app notifications.
  * Adds support for GIF and video media in in-app notifications.
  * Adds support for App Inbox default media view.
  * Adds support for server-controlled mute durations via backend header.

**API changes**
* **[Android and iOS Platform]**
  * New API: `unmute()` - Resumes event tracking, overriding any active mute period.

**Breaking Changes**
* **[Android Platform]**
  * Raises `minSdkVersion` from 21 to 23. Devices running Android 5.x (API levels 21–22) are no longer supported.
 
**Bug Fixes**
* **[iOS Platform]**
  * Fixes a bug where `onUserLogin` was creating additional guids only for encryption level high.

### Version 3.8.1 *(9 March 2026)*
-------------------------------------------
**What's new**
* **[Web Platform]**
  * Supports [CleverTap Web SDK v2.5.5](https://github.com/CleverTap/clevertap-web-sdk/releases/tag/v2.5.5)
  * Adds support for nested objects ingestion in event and profile properties

### Version 3.8.0 *(2 March 2026)*
-------------------------------------------
**What's new**
* **[Android Platform]**
  * Supports [CleverTap Android SDK v7.8.0](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-780-january-22-2026).

* **[iOS Platform]**
  * Supports [CleverTap iOS SDK v7.5.0](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-750-february-9-2026).

* **[Android and iOS Platform]**
  * Adds support for inaction in-app notifications. This server-side feature allows triggering in-app notifications when users do not perform specific actions within a defined timeframe.
  * Adds support for nested objects ingestion in event and profile properties, enabling more complex data structures for richer user profiling and event tracking.

### Version 3.7.0 *(6 February 2026)*
-------------------------------------------
**What's new**
* **[Android Platform]**
  * Supports [CleverTap Android SDK v7.7.1](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-771-december-2-2025).

* **[iOS Platform]**
  * Supports [CleverTap iOS SDK v7.4.2](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-742-january-14-2026).

**API changes**
* **[Android and iOS Platform]**
  * New API: `getVariants()` - Returns experiment variant information for the current user for A/B testing.
  * Updates `discardInAppNotifications({bool? dismissInAppIfVisible})` - Adds optional parameter to dismiss any currently visible In-App notification in addition to discarding queued notifications.

### Version 3.6.0 *(3 November 2025)*
-------------------------------------------
**What's new**
* **[Android Platform]**
  * Supports [CleverTap Android SDK v7.6.0](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-760-october-17-2025).

### Version 3.5.3 *(22 September 2025)*
-------------------------------------------
**What's new**
* **[Web Platform]**
  * Supports [CleverTap Web SDK v2.3.0](https://github.com/CleverTap/clevertap-web-sdk/releases/tag/v2.3.0)
  * Fixed a bug where the method 'addKVDataChangeListener()' was not returning the kv data.

* **[Android Platform]**
  * Supports [CleverTap Android SDK v7.5.2](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-752-september-11-2025).

* **[iOS Platform]**
  * Supports [CleverTap iOS SDK v7.3.3](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-733-september-11-2025).

### Version 3.5.2 *(28 August 2025)*
-------------------------------------------
**What's new**
* **[Android Platform]**
  * Supports [CleverTap Android SDK v7.5.1](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-751-august-28-2025).

### Version 3.5.1 *(22 August 2025)*
-------------------------------------------
**What's new**
* **[Web Platform]**
  * Supports [CleverTap Web SDK v2.1.2](https://github.com/CleverTap/clevertap-web-sdk/releases/tag/v2.1.2)
  
* **[iOS Platform]**
  * Supports [CleverTap iOS SDK v7.3.2](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-732-august-08-2025).

### Version 3.5.0 *(21 July 2025)*
-------------------------------------------
* **[Android Platform]**
  * Supports [CleverTap Android SDK v7.5.0](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-750-july-11-2025).

* **[iOS Platform]**
  * Supports [CleverTap iOS SDK v7.3.1](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-731-july-15-2025).

* **[Web Platform]**
    * Supports [CleverTap Web SDK v1.17.0](https://github.com/CleverTap/clevertap-web-sdk/releases/tag/v1.17.0)
    * Removes the method 'enableWebPushNotifications()' as 'enableWebPush()' method handles custom web push prompt
    * Removed [js package](https://pub.dev/packages/js) dependency as it is discontinued.
    * Supports Web Assembly(WASM) build

**API changes**
* **[Android and iOS Platform]**
  * Updates the `setOptOut(userOptOut)` API. This upgraded API improves GDPR opt-out functionality by allowing you to control whether critical system events (such as app installs, uninstalls, and push notification registration) are still sent to CleverTap, even when a user has opted out of tracking. This helps you respect user privacy choices while still maintaining essential app functionality and compliance with regulations. This is non-breaking change.
    * `setOptOut(userOptOut, allowSystemEvents)`

**Bug Fixes**
* **[iOS Platform]**
  * Fixes a `No new templates are synced` error while syncing new custom templates.
  * Fixes a Local Push Primer crash when asking for push permission using promptForPushPermission.

### Version 3.4.0 *(27 June 2025)*
-------------------------------------------
**What's new**
* **[Android Platform]**
  * Supports [CleverTap Android SDK v7.4.1](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-741-june-27-2025).

* **[iOS Platform]**
  * Supports [CleverTap iOS SDK v7.2.1](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-721-june-27-2025).

### Version 3.3.1 *(18 April 2025)*
-------------------------------------------
**What's new**
* **[iOS Platform]**
  * Supports [CleverTap iOS SDK v7.1.1](https://github.com/CleverTap/clevertap-ios-sdk/releases/tag/7.1.1).
  * Adds `dismissInAppNotification` action to dismiss custom HTML in-Apps

**Bug Fixes**
* **[Android Platform]**
  * Fixes an issue where images failed to render in push templates when using a custom FCM integration.

* **[iOS Platform]**
  * Fixes app freezing issue when using await with `defineVariables()`.
  * Fixes custom in-app device orientation check.

### Version 3.3.0 *(28 March 2025)*
-------------------------------------------
> ⚠️ **NOTE**  
> Please refer to [this guide](https://developer.clevertap.com/docs/clevertap-huawei-push-integration) for changed integration steps for Huawei PushProvider.

**What's new**
* **[Android Platform]**
  * Supports [CleverTap Android SDK v7.3.1](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-731-march-27-2025).
  * Adds new API to register push tokens for providers other than `FCM`
    * `pushRegistrationToken(String value, Map<String, String> pushType)`: Register the token for the specified PushType. Refer [here](doc/Usage.md#registering-fcm-baidu-huawei-token) for example usage.

**Breaking API Changes**
* **[Android Platform]**
  - **Removes:** The legacy token registration APIs have been removed to make push providers injectable. The removed APIs include:
    - `setBaiduPushToken(String value)`
    - `setHuaweiPushToken(String value)`
  

### Version 3.2.0 *(3 March 2025)*
-------------------------------------------
> ⚠️ **NOTE**
After upgrading the SDK to v3.2.0, don't downgrade in subsequent app releases. If you encounter any issues, please contact the CleverTap support team for assistance. 

**What's new**
* **[Android Platform]**
  * Supports [CleverTap Android SDK v7.2.2](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-722-january-21-2025).
  * Adds support for Android 15, making it compliant with Android 15 requirements. Details [here](https://developer.android.com/about/versions/15/summary).
  * Upgrades the algorithm used for encryption of PII data, making it compliant with [OWASP](https://mas.owasp.org/MASTG/0x04g-Testing-Cryptography/). Uses `AndroidKeyStore` for securely backing up encryption key on API levels 23+.
  * Updates `minSdkVersion` to API 21 (Android 5.0).
  * Upgrades `Android Gradle Plugin (A.G.P)` to 8.6.1 as [recommended for Android 15](https://developer.android.com/about/versions/15/setup-sdk#:~:text=Update%20your%20app's%20build%20configuration,-Warning%3A%20If%20your&text=1%20or%20higher%2C%20first%20run,1.)


### Version 3.1.0 *(3 March 2025)*
-------------------------------------------
**What's new**
* **[Android Platform]**
  * Supports [CleverTap Android SDK v7.1.2](https://github.com/CleverTap/clevertap-android-sdk/blob/develop/docs/CTCORECHANGELOG.md#version-712-january-29-2025).
  * Adds support for Flutter 3.29 by removing Embedding v1 support, which was deprecated long ago. If your project still relies on Embedding v1, follow the [migration guide](https://github.com/flutter/flutter/blob/main/docs/platforms/android/Upgrading-pre-1.12-Android-projects.md) to update it. (by [@rwrz](https://github.com/rwrz))
  * Adds support to hide large icon in android notifications by sending `wzrk_hide_large_icon` key in notification payload. 

* **[iOS Platform]**
  * Supports [CleverTap iOS SDK v7.1.0](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-710-january-21-2024).

* **[Android and iOS Platform]**
  - Adds support for triggering InApps based on first-time event filtering in multiple triggers. Now you can create campaign triggers that combine recurring and first-time events. For example: Trigger a campaign when "Charged" occurs (every time) OR "App Launched" occurs (first time only).
  - Adds new user-level event log tracking system to store and manage user event history. New APIs include:
    - `getUserEventLog(<eventName>)`: Get details about a specific event
    - `getUserEventLogCount(<eventName>)`: Get count of times an event occurred
    - `getUserLastVisitTs()`: Get timestamp of user's last app visit
    - `getUserAppLaunchCount()`: Get total number of times user has launched the app
    - `getUserEventLogHistory()`: Get full event history for current user

  - **API Changes**
    - **Deprecates:**  The old event tracking APIs tracked events at the device level rather than the user level, making it difficult to maintain accurate user-specific event histories, especially in multi-user scenarios. The following methods have been deprecated in favor of new user-specific event tracking APIs that provide more accurate, user-level analytics. These deprecated methods will be removed in future versions with prior notice:
      - `eventGetDetail()`: Use `getUserEventLog()` instead for user-specific event details
      - `eventGetOccurrences()`: Use `getUserEventLogCount()` instead for user-specific event counts
      - `eventGetFirstTime()`: Use `getUserEventLog()` instead for user-specific first occurrence timestamp
      - `eventGetLastTime()`: Use `getUserEventLog()` instead for user-specific last occurrence timestamp
      - `sessionGetPreviousVisitTime()`: Use `getUserLastVisitTs()` instead for user-specific last visit timestamp
      - `sessionGetTotalVisits()`: Use `getUserAppLaunchCount()` instead for user-specific app launch count
      - `getEventHistory()`: Use `getUserEventLogHistory()` instead for user-specific event history

### Version 3.0.0 *(19 December 2024)*
-------------------------------------------
**What's new**
* **[Android Platform]**
  * Supports [CleverTap Android SDK v7.0.3](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-703-november-29-2024).
  * Adds support for custom handshake domain configuration in android manifest.
  
* **[iOS Platform]**
  * Supports [CleverTap iOS SDK v7.0.3](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-703-november-29-2024).
  * Adds support for custom handshake domains.
  
* **[Android and iOS Platform]**
  * Adds support for File Type Variables in Remote Config. Please refer to the [Remote Config Variables](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/docs/Variables.md) doc to read more on how to integrate this in your app.
  * Adds support for Custom Code Templates. Please refer to the [CustomCodeTemplates.md](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CustomCodeTemplates.md) doc to read more on how to integrate this in your app.
  * Adds support for custom code in-app templates definitions through a json scheme.

**Bug Fixes**
* **[Android Platform]**
* Fixes [#275](https://github.com/CleverTap/clevertap-flutter/issues/275) - Fixes NPE when casting object to string for PN clicked event.

### Version 2.5.0 *(17th October 2024)*
-------------------------------------------
**What's new**
* **[Android Platform]**
  * Supports [CleverTap Android SDK v7.0.1](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-701-september-2-2024).
  * Adds support for triggering InApps based on user attribute changes.
  * Removes character limit of maximum 3 lines from AppInbox messages.
  * Adds support for `AndroidX Media3` in lieu of the [deprecation](https://developer.android.com/media/media3/exoplayer/migration-guide) of `ExoPlayer`. While Clevertap continues to support `ExoPlayer`, migration is recommended. For migration refer [here](doc/Integrate-Android.md#migrateExoplayer).

* **[iOS Platform]**
  * Supports [CleverTap iOS SDK v7.0.1](https://github.com/CleverTap/clevertap-ios-sdk/releases/tag/7.0.1).
  * Adds support for triggering in-app notifications on User Attribute Change.

* **[Web Platform]**
  *  Adds the method 'enableWebPushNotifications()' to support custom Web Push Prompt
  *  Supports [CleverTap Web SDK v1.11.2](https://github.com/CleverTap/clevertap-web-sdk/releases/tag/v1.11.2) 

**Bug Fixes**
* **[All Platforms]**
  * Fixes [#260](https://github.com/CleverTap/clevertap-flutter/issues/260) - an issue related when running `pub get` from a **Windows Machine**


* **[Android Platform]**
  * Fixes an ANR caused by extremely old InApp campaigns. 
  * Fixes an issue where incorrect callbacks were sent for InApps when the phone was rotated. 
  * Fixes an issue where an InApp was displayed even after all the campaigns were stopped. 
  * Fixes an issue where the InApp image was not shown when the phone was rotated to landscape. 
  * Fixes an issue where certain URLs loaded incorrectly in custom HTML InApp templates.

* **[iOS Platform]**
  * Fix HTML view controller CTInAppHTMLViewController presented before scene became active. Use keyWindow supported orientations for CTInAppDisplayViewController.

### Version 2.4.1 *(2nd September 2024)*
-------------------------------------------
**Bug Fixes**
* **[Web Platform]**
  *  Adds the method 'addKVDataChangeListener()' to get the custom KV Pair data
  *  Supports [CleverTap Web SDK v1.9.1](https://github.com/CleverTap/clevertap-web-sdk/releases/tag/v1.9.1) 

* **[Android Platform]**
  * Fixes a date conversion issue for dates before January 1, 1970.
  * Fixes a `ClassCastException` for `setMinimumFetchIntervalInSeconds` in `ProductConfig`.
  * Fixes the missing support for `profileGetProperty`.

* **[iOS Platform]**
  * Fixes iOS platform channel messages must be sent on the platform thread issue.
  * Fixes the missing support for `profileGetProperty`.
  
### Version 2.4.0 *(10th May 2024)*
-------------------------------------------
**What's new**
* **[Web Platform]**
  * Added the method 'recordChargedEvent' for web

**Bug Fixes**
* **[Web Platform]**
  *  Added [JS package](https://pub.dev/packages/js) dependency to handle latest versions.

* **[Android Platform]**
  * Fixes [#114](https://github.com/CleverTap/clevertap-flutter/issues/114) - an issue related to callbacks from native to dart when a 3rd party plugin like `flutter_workmanager` is used.

### Version 2.3.1 *(19th April 2024)*
-------------------------------------------
**Bug Fixes**
* **[Web Platform]**
  *  Removes [JS package](https://pub.dev/packages/js) dependency

### Version 2.3.0 *(15th April 2024)*
-------------------------------------------
**What's new**
* **[Web Platform]**
  * Supports [CleverTap Web SDK v1.7.3](https://github.com/CleverTap/clevertap-web-sdk/releases/tag/v1.7.3). 
  * Adds support for **Remote Config Variables**. Please refer to the [Remote Config Variables doc](https://github.com/CleverTap/clevertap-flutter/blob/master/doc/Variables.md) to read more on how to integrate this to your app.

* **[Android Platform]**
  * Supports [CleverTap Android SDK v6.2.1](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-621-april-11-2024).

* **[iOS Platform]**
  * Supports [CleverTap iOS SDK v6.2.1](https://github.com/CleverTap/clevertap-ios-sdk/releases/tag/6.2.1).

**Breaking Changes**
* Removes all Xiaomi related public methods as the Xiaomi SDK has been discontinued. Details [here](https://developer.clevertap.com/docs/discontinuation-of-xiaomi-push-service).

**Bug Fixes**
* **[Android Platform]**
  * Extends the push primer callback to notify permission denial when cancel button is clicked on `PromptForSettings` alert dialog.
  * Fixes a crash due to `NullPointerException` related to `deviceInfo.deviceId`.
  * Fixes an ANR related to `isMainProcess` check.
  * Fixes an ANR due to eager initialisation of `CtApi` triggered by DeviceId generation.

* **[iOS Platform]**
  * Fixes a build error related to privacy manifests when statically linking the SDK using Cocoapods.

### Version 2.2.0 *(19 March 2024)*
-------------------------------------------
**What's new**
* **[Android Platform]**
  * Supports [CleverTap Android SDK v6.1.1](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-611-february-27-2024).
  * Supports Android 14, made it compliant with Android 14 requirements. Details [here](https://developer.android.com/about/versions/14/summary)
  * Upgrades AGP to 8.3.0 for building the SDK and adds related consumer proguard rules
  * Deprecates Xiaomi public methods as we are sunsetting SDK. Details [here](https://dev.mi.com/distribute/doc/details?pId=1555).
  * Adds Accessibility ids for UI components of SDK
  * Migrates JobScheduler to WorkManager for Pull Notifications.

* **[iOS Platform]**
  * Supports [CleverTap iOS SDK v6.1.0](https://github.com/CleverTap/clevertap-ios-sdk/releases/tag/6.1.0).
  * Adds privacy manifests.

**Bug Fixes**
* **[Android Platform]**
  * Fixes InApps crash in a rare activity destroyed race condition 
  * Fixes Potential ANR in a race condition of SDK initialisation in multithreaded setup
  * Fixes [#211](https://github.com/CleverTap/clevertap-flutter/issues/211)

* **[iOS Platform]**
  * Fixes crash due to out of bounds in NSLocale implementation.

### Version 2.1.0 *(26 February 2024)*
-------------------------------------------
**What's new**
* **[Android Platform]**
  * Supports [CleverTap Android SDK v6.0.0](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-600-january-15-2024).

* **[iOS Platform]**
  * Supports [CleverTap iOS SDK v6.0.0](https://github.com/CleverTap/clevertap-ios-sdk/releases/tag/6.0.0).
  
* **[Android and iOS Platform]**
  * Adds support for client-side in-apps.
  * Adds new API `clearInAppResources(boolean)` to delete images and gifs which are preloaded for inapps in cs mode
  * Adds new API `fetchInApps()` to explicitly fetch InApps from the server

**Bug Fixes**
* **[Android Platform]**
  * Fixes a bug where JavaScript was not working for custom-html InApp header/footer templates.
  * Fixes an NPE related to AppInbox APIs.
  * Fixes a ClassCastException in defineVariable API of Product Experiences.
  * Fixes a resource name conflict with the firebase library in fcm_fallback_notification_channel_label
  * Fixes a StrictMode Violation spawning from ctVariables.init().
  * Removes use of lossy conversions leading to an issue in PushTemplates.
  * Handles an edge case related to migration of encryption level when local db is out of memory

* **[iOS Platform]**
  * Fixes a bug where some in-apps were not being dismissed.

### Version 2.0.1 *(1st February 2024)*
-------------------------------------------
**What's new**
* **[Web Platform]**
  * Supports [CleverTap Web SDK v1.6.10](https://github.com/CleverTap/clevertap-web-sdk/releases/tag/v1.6.10). 

**Bug Fixes**
* **[Web Platform]**
  *  Fixes [#213](https://github.com/CleverTap/clevertap-flutter/issues/213) - Event structure invalid error. 


### Version 2.0.0 *(15th December 2023)*
-------------------------------------------
**What's new**
* **[iOS Platform]**
  * Supports [CleverTap iOS SDK v5.2.2](https://github.com/CleverTap/clevertap-ios-sdk/releases/tag/5.2.2)

* **[Web Platform]**
  * Supports [CleverTap Web SDK v1.6.9](https://github.com/CleverTap/clevertap-web-sdk/releases/tag/v1.6.9). Please refer to [Usage-Web.md](https://github.com/CleverTap/clevertap-flutter/blob/master/doc/Usage-Web.md) to integrate and use Clevertap Web SDK in flutter.


### Version 1.9.1 *(20th October 2023)*
-------------------------------------------
**What's new**
* **[Android Platform]**
  * Supports [CleverTap Android SDK v5.2.1](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-521-october-12-2023).
  * Adds Custom Proxy Domain functionality for Push Impressions and Events raised from CleverTap Android SDK. Please refer to [Usage.md](doc/Usage.md#integrate-custom-proxy-domain) file to read more on how to configure custom proxy domains in Android.

* **[iOS Platform]**
  * Supports [CleverTap iOS SDK v5.2.1](https://github.com/CleverTap/clevertap-ios-sdk/releases/tag/5.2.1).
  * Adds support to enable `NSFileProtectionComplete` to secure App’s document directory.
  
* **[Android and iOS Platform]**
  * Adds in-built support to send the default locale(i.e.language and country) data to the dashboard and exposed public API `CleverTapPlugin.setLocale(Locale locale)` to set the custom locale, for LP Parity.
  * Adds support for Integration Debugger to view errors and events on the dashboard when the debugLevel is set to 3 using `CleverTapPlugin.setDebugLevel(3)`.

**Changes**
* **[iOS Platform]**
  * Updated logic to retrieve country code using NSLocale above iOS 16 as `CTCarrier` is deprecated above iOS 16 with no replacements, see [Apple Doc](https://developer.apple.com/documentation/coretelephony/ctcarrier).
  * Updated logic to not send carrier name above iOS 16 in CTCarrier field.

**Bug Fixes**
* **[iOS Platform]**
  * Fixes a crash in iOS 17/Xcode 15 related to alert inapps.


### Version 1.9.0 *(29th August 2023)*
-------------------------------------------
**What's new**
* **[Android Platform]**
  * Supports [CleverTap Android SDK v5.2.0](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-520-august-10-2023).

* **[iOS Platform]**
  * Supports [CleverTap iOS SDK v5.2.0](https://github.com/CleverTap/clevertap-ios-sdk/releases/tag/5.2.0).

* **[Android and iOS Platform]**
  * Adds support for encryption of PII data wiz. Email, Identity, Name and Phone. Please refer to [Usage.md](https://github.com/CleverTap/clevertap-flutter/blob/master/doc/Usage.md#encryption-of-pii-data) file to read more on how to enable/disable encryption of PII data.
  * Adds support for custom KV pairs common to all inbox messages in App Inbox.

**Bug Fixes**
* **[Android Platform]**
  * Fixes [#393](https://github.com/CleverTap/clevertap-android-sdk/issues/393) - push permission flow crash when context in CoreMetadata is null.
  * Fixes a bug where addMultiValueForKey and addMultiValuesForKey were overwriting the current values of the user properties instead of appending it.

### Version 1.8.1 *(31st July 2023)*
-------------------------------------------
**What's new**
* Supports [CleverTap iOS SDK v5.1.2](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-512-july-28-2023)

**Bug Fixes**
* **[iOS Platform]**
  * Fixed a bug where the App Inbox would appear empty.

### Version 1.8.0 *(17th July 2023)*
-------------------------------------------
**What's new**
* Supports [CleverTap Android SDK v5.1.0](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-510-june-28-2023)
* Supports [CleverTap iOS SDK v5.1.1](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-511-july-13-2023)
* ***Note: RenderMax Push SDK functionality is now supported directly within the CleverTap Core SDK***. Please remove the integrated *RenderMax SDK* before you upgrade to CleverTap Flutter SDK for this 1.8.0 version.
* Adds support for **notification click handling when the app is terminated or killed**. The CleverTap plugin provides two ways to handle user interactions with notifications, depending on whether the app needs to perform UI or non-UI operations. 
  * Use `CleverTapPlugin.getAppLaunchNotification()` to perform UI impacting operation like redirecting the user to a specific page.
  * Use `CleverTapPlugin.onKilledStateNotificationClicked(_onKilledStateNotificationClickedHandler)` to perform non-UI operation like performing HTTP requests, IO operations with local storage etc.
  Please refer to the [Notification Click Handling](https://github.com/CleverTap/clevertap-flutter/blob/master/doc/Usage.md#handle-notification-click) to learn more about properly handling notification clicks.
* ***[Android Platform]:*** Adds support for developer defined default notification channel. Please refer to the [Usage.md](https://github.com/CleverTap/clevertap-flutter/blob/master/doc/Usage.md#default-notification-channel) file to read more on how to setup default channel in your app.Also please note that this is only supported for clevertap core notifications. Support for push templates will be released soon.

**Changes**
* The `CleverTapPlugin.createNotification(data)` API now supports rendering push template notifications and handling VoIP push for the SignedCall SDK.

**Bug Fixes**
* **[iOS Platform]**
  * Fixed Cocoapods generated duplicate UUIDs warnings.
  * Mitigates potential App Inbox errors.
* **[Android Platform]**
  * Fixes [#428](https://github.com/CleverTap/clevertap-android-sdk/issues/428) - Race-condition when detecting if an in-app message should show.
  * Fixes Push primer alert dialog freeze behavior, which became unresponsive when clicked outside the window.

### Version 1.7.0 *(8th June 2023)*
-------------------------------------------
**What's new**
* Adds support for **Remote Config Variables**. Please refer to the [Remote Config Variables doc](https://github.com/CleverTap/clevertap-flutter/blob/master/doc/Variables.md) to read more on how to integrate this to your app.
* Adds new API `dismissInbox()` to dismiss the App Inbox screen.
* Adds new APIs, `markReadInboxMessagesForIDs(List<String>)` and `deleteInboxMessagesForIDs(List<String>)` to mark read and delete an array of Inbox Messages respectively.
* Supports [CleverTap Android SDK v5.0.0](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-500-may-5-2023)
* Supports [CleverTap iOS SDK v5.0.1](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-501-may-17-2023)

**API Changes**

***Deprecated:*** The following methods and classes related to Product Config and Feature Flags have been marked as deprecated in this release, instead use new Remote Config Variables feature. These methods and classes will be removed in the future versions with prior notice.

* Product config
    * `setDefaultsMap`
    * `fetch`
    * `activate`
    * `fetchAndActivate`
    * `setMinimumFetchIntervalInSeconds`
    * `resetProductConfig`
    * `getProductConfigString`
    * `getProductConfigBoolean`
    * `getNumber`
    * `getLastFetchTimeStampInMillis`

* Feature flags
    * `getFeatureFlag`

**Breaking Change**
* Streamlines the payload for various callbacks across Android and iOS platform. Refer [doc](https://github.com/CleverTap/clevertap-flutter/blob/master/doc/callbackPayloadFormat.md) for detailed changes.
* ***[Android and iOS platforms] Signature change of the `CleverTapInboxNotificationMessageClickedHandler` callback]***:
  It is changed from `CleverTapInboxNotificationMessageClickedHandler(Map<String, dynamic>? data)` to `CleverTapInboxNotificationMessageClickedHandler(Map<String, dynamic>? data, int contentPageIndex, int buttonIndex)`. The `contentPageIndex` corresponds to the page index of the content, which ranges from 0 to the total number of pages for carousel templates. For non-carousel templates, the `contentPageIndex` value is always 0, as they only have one page of content. The `buttonIndex` corresponds to the the App Inbox button clicked (0, 1, or 2). A value of -1 in `buttonIndex` field indicates the entire App Inbox Item is clicked.

**Changes**
- ***[Android Platform] Behavioral change of CleverTap.CleverTapInboxMessageTapped listener:*** Previously, the callback was raised when the App Inbox item is clicked. Now, it is also raised when the App Inbox button is clicked. It matches the behavior in iOS platform.

**Bug Fixes**
* Fixes a bug where App Inbox was not respecting the App Inbox background color when no tabs are provided.
* Fixes the non-EU retry mechanism bug.
* Fixes the data handling exception that is thrown by the `processPushNotification(dynamic data)` API.

### Version 1.6.1 (April 4, 2023)
* Fixed compilation errors in Xcode 14.3+ in iOS.
* Streamlined the argument of `onDisplayUnitsLoaded` callback method in iOS to directly pass display unit array.
* Supports [CleverTap iOS SDK v4.2.2](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-422-april-03-2023)

### Version 1.6.0 (February 14, 2023)
* Adds below new public APIs to support [CleverTap Android SDK v4.7.4](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-474-january-27-2023) and [CleverTap iOS SDK v4.2.0](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-420-december-13-2022)
    - `getPushNotificationPermissionStatus()`, `promptPushPrimer(object)`, `promptForPushNotification(boolean)`
* Adds push permission callback method `setCleverTapPushPermissionResponseReceivedHandler` which returns true/false after user allows/denies the notification permission.
* Adds `setCleverTapInAppNotificationShowHandler` to handle InApp notification shown - Only for Android.
* Streamlined the format of native display payload across Android and iOS.
* Fixes the FCM Plugin's [onBackgroundMessage handler bug](https://github.com/CleverTap/clevertap-flutter/commit/8db6f34eec83e7f14990359f88c65a50e966acb3) which was breaking the CleverTap Plugin's platform channel for sending method calls from Android.

### Version 1.5.6 (April 5, 2023)
#### Added
* Supports [CleverTap Android SDK v4.6.9](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTCORECHANGELOG.md#version-469-march-31-2023)
* Supports [CleverTap iOS SDK v4.2.2](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-422-april-03-2023)
* Adds the new public API `dismissInbox()` to dismiss the App Inbox.
* **Note**: This release is being done for Android 12 targeted users.

#### Changed
* **[Breaking change to the signature of the `CleverTapInboxNotificationMessageClickedHandler` callback]**:
  It is changed from `CleverTapInboxNotificationMessageClickedHandler(Map<String, dynamic>? data)` to `CleverTapInboxNotificationMessageClickedHandler(Map<String, dynamic>? data, int contentPageIndex, int buttonIndex)`. The `contentPageIndex` corresponds to the page index of the content, which ranges from 0 to the total number of pages for carousel templates. For non-carousel templates, the `contentPageIndex` value is always 0, as they only have one page of content. The `buttonIndex` corresponds to the the App Inbox button clicked (0, 1, or 2). A value of -1 in `buttonIndex` field indicates the entire App Inbox Item is clicked.
* **[Behavioral change of the `CleverTapInboxNotificationMessageClickedHandler` callback]**:
  Previously, the callback was raised when the App Inbox Item is clicked. Now, it is also raised when the App Inbox button is clicked besides the item click.
* **[Native Display parity changes]**:
  - Streamlines the format of native display payload across Android and iOS.
  - Streamlines the argument of `onDisplayUnitsLoaded` callback method in iOS to pass the list of displayUnits.

#### Fixed
* Fixes the FCM Plugin's [onBackgroundMessage handler bug](https://github.com/CleverTap/clevertap-flutter/commit/8db6f34eec83e7f14990359f88c65a50e966acb3) which was breaking the CleverTap Plugin's platform channel for sending method calls from Android to Dart platform.
* Fixes the Xcode 14.3+ compilation errors in iOS.

### Version 1.5.5 (January 23, 2023)
* Adds fix for closing App Inbox controller when deeplink is present in iOS.
* Supports [add-to-app](https://docs.flutter.dev/development/add-to-app) feature for Android platform to embed the CleverTap plugin in a flutter module.

### Version 1.5.4 (November 4, 2022)
* Supports [CleverTap iOS SDK v4.1.4](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-414-october-24-2022)

### Version 1.5.3 (October 28, 2022)
* Fixes incorrect API being called in `profileAddMultiValues` in iOS.

### Version 1.5.2 (October 7, 2022)
* Supports [CleverTap Android SDK v4.6.3](https://github.com/CleverTap/clevertap-android-sdk/releases/tag/corev4.6.3)
* [Breaking Change] `setXiaomiPushToken` API has been modified to accept region to comply with new Mi Push Region changes. Refer to [CleverTap Xiaomi Push SDK v1.5.0 Changelog](https://github.com/CleverTap/clevertap-android-sdk/blob/master/docs/CTXIAOMIPUSHCHANGELOG.md)
* Supports [CleverTap iOS SDK v4.1.2](https://github.com/CleverTap/clevertap-ios-sdk/blob/master/CHANGELOG.md#version-412-september-16-2022)

### Version 1.5.1 (April 7, 2022)
* Adds the missing getter methods for Product Config in iOS.

### Version 1.5.0 (March 8, 2022)
* Supports [CleverTap Android SDK v4.4.0](https://github.com/CleverTap/clevertap-android-sdk/releases/tag/core-v4.4.0)
* Supports [CleverTap iOS SDK v4.0.0](https://github.com/CleverTap/clevertap-ios-sdk/releases/tag/4.0.0) 

### Version 1.4.0 (December 1, 2021)
* Adds fix for NPE [#61](https://github.com/CleverTap/clevertap-flutter/issues/61)
* Adds `result.success(null)` for all method calls [#81](https://github.com/CleverTap/clevertap-flutter/issues/81)
* Supports [CleverTap Android SDK v4.3.1](https://github.com/CleverTap/clevertap-android-sdk/releases/tag/core-v4.3.1)

### Version 1.3.0 (September 13, 2021)
* Adds public methods for suspending, discarding & resuming InApp Notifications
* Adds public methods to increment/decrement values set via User properties
* Deprecates `profileGetCleverTapID()` and `profileGetCleverTapAttributionIdentifier()` methods
* Adds a new public method `getCleverTapID()` as an alternative to above deprecated methods
* Supports [CleverTap iOS SDK v3.10.0](https://github.com/CleverTap/clevertap-ios-sdk/releases/tag/3.10.0)

### Version 1.2.3 (July 20, 2021)
* Supports [CleverTap Android SDK v4.2.0](https://github.com/CleverTap/clevertap-android-sdk/releases/tag/core-v4.2.0)
* Adds fix for NPE [#58](https://github.com/CleverTap/clevertap-flutter/issues/58)
* Adds fix for `recordScreen` NPE [#54](https://github.com/CleverTap/clevertap-flutter/issues/54)

### Version 1.2.2 (May 21, 2021)
* Supports [CleverTap Android SDK v4.1.1](https://github.com/CleverTap/clevertap-android-sdk/releases/tag/core-v4.1.1)
* Supports [CleverTap iOS SDK v3.9.4](https://github.com/CleverTap/clevertap-ios-sdk/releases/tag/3.9.4)
* Removes Product A/B Testing (Dynamic Variables) code
* Removes `profileSetGraphUser` method
* Adds `pushNotificationViewedEvent` and `pushNotificationClickedEvent`

### Version 1.2.1 (April 23, 2021)
* Update and Freeze [CleverTap Plugin Podspec](https://github.com/CleverTap/clevertap-flutter/blob/master/ios/clevertap_plugin.podspec) to a specific version of a CleverTap iOS SDK

### Version 1.2.0 (October 13, 2020)
* Supports [CleverTap Android SDK v4.0.0](https://github.com/CleverTap/clevertap-android-sdk/releases/tag/core-v4.0.0)
* Supports [CleverTap iOS SDK v3.9.1](https://github.com/CleverTap/clevertap-ios-sdk/releases/tag/3.9.1)

### Version 1.1.4 (August 4, 2020)
* Supports [CleverTap Android SDK v3.8.2](https://github.com/CleverTap/clevertap-android-sdk/releases/tag/3.8.2)

### Version 1.1.3 (July 17, 2020)
* Use v1.1.4
* Adds a callback to provide Push Notifications custom key-value pairs
* Supports CleverTap [Android](https://github.com/CleverTap/clevertap-android-sdk/releases/tag/3.8.1) and [iOS](https://github.com/CleverTap/clevertap-ios-sdk/releases/tag/3.8.1) SDK v3.8.1
* Sample App Updated

### Version 1.1.2 (May 20, 2020)
* Use v1.1.4
* Adds support for Product Config and Feature Flags
* Adds support for Custom Handling Push Amplification Campaigns
* Supports CleverTap [Android](https://github.com/CleverTap/clevertap-android-sdk/releases/tag/3.8.0) and [iOS](https://github.com/CleverTap/clevertap-ios-sdk/releases/tag/3.8.0) SDK v3.8.0

### Version 1.1.1 (March 30, 2020)
* Use v1.1.4
* Adds support for Custom App Inbox
* Adds support for InApp/Inbox button click listeners
* Adds support for Notification Clicked/Viewed for App Inbox
* Adds support for passing Xiaomi/Baidu tokens.
* Supports [CleverTap Android SDK v3.7.2](https://github.com/CleverTap/clevertap-android-sdk/releases/tag/3.7.2)
* Supports [CleverTap iOS SDK v3.7.3](https://github.com/CleverTap/clevertap-ios-sdk/releases/tag/3.7.3)

### Version 1.1.0 (February 27, 2020)
* Adds support for Dynamic Variables & Native Display
* Adds support for Google Play Install Referrer Library v1.0
* Supports CleverTap Android SDK v3.6.4
* Supports CleverTap iOS SDK v3.7.2

### Version 1.0.0 (January 20, 2020)
* Initial Release.
* Supports CleverTap Android SDK v3.6.1
* Supports CleverTap iOS SDK v3.7.2
