# Testing Strategy & Quality Assurance Guide — `fcm_config`

## 1. Automated Unit & Widget Tests

All Firebase and local notification SDK calls are isolated behind injectable adapters (`FirebaseCoreAdapter`, `FirebaseMessagingAdapter`, `LocalNotificationAdapter`, `PlatformInfo`). This allows deterministic unit testing without network calls or real Firebase projects.

### Running Automated Validation Locally

```bash
# 1. Resolve dependencies
flutter pub get

# 2. Verify formatting
dart format --output=none --set-exit-if-changed .

# 3. Run strict static analysis
flutter analyze

# 4. Run unit tests with coverage
flutter test --coverage

# 5. Validate example application
cd example && flutter pub get && flutter analyze && flutter test && cd ..

# 6. Publishing dry run
dart pub publish --dry-run
```

### Automated Unit Test Matrix

| Test Suite | Coverage Areas |
| :--- | :--- |
| `test/unit/initialization_and_config_test.dart` | Config validation, safe initialization, pre-initialized Firebase app reuse, duplicate-app recovery, idempotent repeated init, concurrent init mutex, failed init recovery, explicit permission opt-in, `dispose()` cleanup, flavor initialization, platform compatibility (Android/iOS/macOS/Web/Windows). |
| `test/unit/token_service_test.dart` | Token retrieval, transient retries, unavailable/null token handling, Web VAPID key & custom SW path forwarding, iOS/macOS APNs readiness polling, token refresh stream, `TokenSyncAdapter` sync/refresh/remove, login & logout lifecycle. |
| `test/unit/topic_service_test.dart` | FCM topic regex & length validation, prefix + environment resolution, desired vs. server-confirmed tracking, `TopicSubscriptionStore` restoration, `subscribeAll`/`unsubscribeAll` partial failure reporting, transient retry vs. permanent non-retry, Web `TopicBackendAdapter` vs. `FcmUnsupportedPlatformException`. |
| `test/unit/notifications_permissions_routing_test.dart` | `RemoteMessage` & JSON serialization/deserialization, malformed payload handling, permission mapping (authorized/denied/deniedPermanently/provisional/undetermined), foreground deduplication, Apple duplicate-alert suppression, terminated-state deferred navigation (`markReady`), `RouteAllowlist` enforcement, duplicate open-event suppression, background isolate support, `LogRedactor`, `DefaultFcmLogger`, exception redaction. |
| `test/unit/utilities_and_edge_cases_test.dart` | `DeduplicationCache` FIFO eviction & TTL expiry, `RetryPolicy` exponential backoff & capping, permanent error non-retry, flavor profiles & fallback, `LocalNotificationService` error wrapping, Android 13+ permission reconciliation, custom `routeResolver`, `markNotReady`, navigator error resilience. |
| `example/test/widget_test.dart` | Material 3 example app rendering & demo mode startup verification. |

---

## 2. Real-Device Integration Tests (Manual / Configured Environment)

> **Important:** Automated unit tests use fake adapters and **do not** verify live FCM / APNs / Web Push delivery. Real-device integration tests must be run in an environment with a real Firebase project and physical hardware.

### Prerequisites
- Physical Android device (Android 13+ recommended to test `POST_NOTIFICATIONS`)
- Physical iOS device with paid Apple Developer provisioning profile and APNs `.p8` key uploaded to Firebase Console
- Physical macOS machine (if targeting macOS) with Push Notifications entitlement
- Modern Chromium/Firefox/Safari browser served over HTTPS or `localhost` with `web/firebase-messaging-sw.js` and a valid VAPID key

### Manual Verification Checklist
1. **Cold-start (Terminated) Tap:** Force-close app, send notification with `data.route = "/details/42"`, tap OS banner, verify app launches and navigates once after router readiness.
2. **Background Tap:** Background app, send notification, tap banner, verify `onNotificationOpened` fires once and navigates.
3. **Foreground Delivery:** Keep app open, send notification, verify `onMessage` fires once, local notification appears on Android, and **no duplicate banner** appears on iOS.
4. **Background Isolate Handler:** Send data-only/background message in release mode (`flutter run --release`) and confirm `@pragma('vm:entry-point')` handler executes without crashing.
5. **Android Channels:** Verify custom importance, sound, and vibration channels appear under Android System Settings -> App Notifications.
6. **iOS/macOS APNs Readiness:** Verify `getToken()` succeeds cleanly on physical hardware after permission grant.
7. **Web Push & Topics:** Verify `getToken()` with VAPID key works and topic subscription routes through your `TopicBackendAdapter`.
8. **Logout Hygiene:** Call `onUserLogout(deleteToken: true, clearTopicSubscriptions: true)` and confirm previous-user pushes no longer arrive.
