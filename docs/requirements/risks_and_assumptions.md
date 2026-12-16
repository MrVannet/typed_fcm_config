# Risks, Blockers, Technical Decisions & Assumptions — `fcm_config`

**Version:** 1.0  
**Date:** 2026-12-16  
**Status:** Draft — Pending Approval

---

## 1. Blockers & Decisions Requiring Approval

### B-01: `fcm_config` Package Name Already Exists on pub.dev (HIGH)
- **Finding:** Verification on `pub.dev` shows that `fcm_config` (currently at v3.6.5) is already published by another author.
- **Impact:** Running `dart pub publish` to public `pub.dev` with `name: fcm_config` will fail unless the publisher owns that package name. `dart pub publish --dry-run` can still validate package structure/metadata locally.
- **Options:**
  1. Keep `name: fcm_config` (recommended if intended for internal/private/git distribution or if the user owns the name, while documenting the pub.dev collision clearly).
  2. Rename the package to an available pub.dev name (e.g., `flutter_fcm_kit`, `fcm_kit`, `fcm_notifications_config`, or an org-prefixed name) before Phase 03 implementation.
- **Current Assumption:** Keep `name: fcm_config` as explicitly requested in the prompt unless the user approves a rename before implementation.

### B-02: Local Flutter SDK Path vs. Sandbox Environment (MEDIUM)
- **Finding:**
  - `.dart_tool/package_config.json` shows the project was created with Flutter `3.47.5` / Dart `3.13.4` located at `/Users/tt-mobile.01/TT-Deverlopment/flutter`.
  - Default `PATH` in the execution shell points to `/opt/homebrew/Caskroom/flutter/3.32.2/flutter`, and running `flutter` inside the sandbox failed attempting to write `engine.stamp` in the Homebrew Flutter cache.
- **Mitigation:** During implementation & validation phases, invoke `/Users/tt-mobile.01/TT-Deverlopment/flutter/bin/flutter` (and request elevated command execution only when needed for `flutter pub get`, `flutter test`, `flutter analyze`, or `dart pub publish --dry-run`).

### B-03: Git Repository Not Initialized (LOW)
- **Finding:** The workspace directory is not currently a Git repository (no `.git` directory).
- **Impact:** Publishing metadata (`repository`, `issue_tracker`) will use placeholder/configurable URLs until the user specifies the target GitHub repository URL.

---

## 2. Technical Risks & Mitigations

| ID | Risk | Severity | Mitigation |
| :--- | :--- | :---: | :--- |
| **R-01** | **Web client-side topic subscription unsupported by Firebase JS SDK** | High | Detect Web platform explicitly; route topic operations to an optional `TopicBackendAdapter` when configured, or throw `FcmUnsupportedPlatformException` with actionable guidance. |
| **R-02** | **iOS/macOS APNs token race condition (`apns-token-not-set`)** | High | Implement APNs readiness check with configurable polling/retry timeout before calling `getToken()` or `subscribeToTopic()` on Apple platforms; document simulator limitations. |
| **R-03** | **Duplicate foreground notification presentation on iOS/Android** | Medium | Provide explicit foreground presentation controls: on Apple platforms configure `setForegroundNotificationPresentationOptions` consistently with local display strategy; track shown `messageId`s in a bounded deduplication cache. |
| **R-04** | **Duplicate notification-open events (cold start + stream race)** | Medium | Deduplicate notification open events using a bounded set of handled message IDs/signatures across `getInitialMessage`, `onMessageOpenedApp`, and `flutter_local_notifications` launch/tap callbacks. |
| **R-05** | **Untrusted notification payloads leading to open redirects / route injection** | High | Treat all notification payload fields as untrusted; enforce `RouteAllowlist` validation in `NotificationNavigationCoordinator`; reject arbitrary URL schemes or unmatched routes by default. |
| **R-06** | **Sensitive data or FCM token leakage in logs / crash reports** | High | Disable verbose logging by default; automatically redact tokens and configurable sensitive keys in logger and exception `toString()` outputs. |
| **R-07** | **Dependency version conflicts with Flutter 3.47.5 / Dart 3.13.4** | Medium | Resolve exact compatible versions of `firebase_core`, `firebase_messaging`, and `flutter_local_notifications` via `flutter pub get` in Phase 03 and verify against analyzer/tests. |
| **R-08** | **Background isolate crashes from UI/navigation access** | Medium | Keep background handler strictly isolated, provide a safe Firebase init helper for background isolates, and document `@pragma('vm:entry-point')` constraints prominently. |
| **R-09** | **No live Firebase project or physical devices in CI/automated testing** | Medium | Abstract all Firebase and local notification SDK calls behind thin testable interfaces (`FirebaseCoreAdapter`, `FirebaseMessagingAdapter`, `LocalNotificationAdapter`); write exhaustive unit tests using fakes and explicitly document manual device integration test steps. |

---

## 3. Technical Decisions

1. **Both Singleton & Injectable Instance Support:**
   - Expose `FCMConfig.instance` for ergonomic quick-start usage (matching Section 16 of the spec) **and** allow constructing `FCMConfig(...)` with custom injected adapters for DI containers (`get_it`, `riverpod`) and clean unit testing.
2. **Facade + Modular Service Decomposition:**
   - `FCMConfig` acts as a lightweight facade exposing focused sub-services:
     - `FCMConfig.instance.tokens` (`TokenService`)
     - `FCMConfig.instance.topics` (`TopicService`)
     - `FCMConfig.instance.permissions` (`PermissionService`)
     - `FCMConfig.instance.localNotifications` (`LocalNotificationService`)
     - `FCMConfig.instance.navigation` (`NotificationNavigationCoordinator`)
3. **Zero Unnecessary Runtime Dependencies:**
   - Keep `dependencies` strictly to `flutter`, `firebase_core`, `firebase_messaging`, `flutter_local_notifications`, and `meta`.
   - Persistence (`TopicSubscriptionStore`), backend token sync (`TokenSyncAdapter`), Web topic sync (`TopicBackendAdapter`), logging (`FcmLogger`), and navigation (`NotificationNavigator`) are pure Dart interfaces.
4. **Environment Configuration Design:**
   - Provide `NotificationEnvironment` as an extensible value object with built-in constants (`development`, `staging`, `production`) plus `NotificationEnvironment.custom(String name)` (and convenience constructor support so both typed constants and string names are clean to use).
5. **Desired vs. Confirmed Topic State:**
   - Persist and expose `desiredTopics` independently of `confirmedTopics` so offline/failed subscriptions can be accurately inspected and reconciled via `syncDesiredTopics()` without falsely claiming server confirmation.
6. **Existing Template Cleanup:**
   - The existing `Calculator` class in `lib/fcm_config.dart` and `test/fcm_config_test.dart` is default Flutter scaffold boilerplate with no real functionality; it will be replaced during Phase 03 upon approval.

---

## 4. Assumptions

1. Consuming applications supply their own Firebase project configuration (`firebase_options.dart`, `google-services.json`, `GoogleService-Info.plist`, Web `firebase-messaging-sw.js`) and native build flavors.
2. Consuming applications run a trusted backend service for sending FCM messages via the Firebase Admin SDK / HTTP v1 API.
3. The package targets Flutter SDK `>=3.24.0` or the minimum required by resolved `firebase_core` / `firebase_messaging` / `flutter_local_notifications` versions, verified against the local Flutter `3.47.5` / Dart `3.13.4` SDK.
4. License will be **MIT** unless the user specifies another license (current `LICENSE` is a `TODO` placeholder).
5. Real-device push delivery tests cannot be executed from this sandboxed environment and will be documented as manual/device integration tests rather than claimed as automated test passes.
