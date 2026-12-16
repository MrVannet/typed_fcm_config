# Software Requirements Specification (SRS) — `fcm_config`

**Version:** 1.0  
**Date:** 2026-12-16  
**Status:** Draft — Pending Approval

---

## 1. Introduction

### 1.1 Purpose
This Software Requirements Specification (SRS) defines the functional requirements, non-functional requirements, platform compatibility behavior, external interfaces, data models, error handling, and security specifications for the `fcm_config` Flutter package.

### 1.2 Current Repository Baseline
Inspection of the repository confirmed a freshly scaffolded Flutter package (`flutter create --template=package fcm_config`):
- `lib/fcm_config.dart`: placeholder `Calculator` class.
- `test/fcm_config_test.dart`: placeholder `Calculator` test.
- `pubspec.yaml`: `name: fcm_config`, `version: 0.0.1`, `sdk: ^3.13.4`, `flutter: ">=1.17.0"`, `flutter_lints: ^6.0.0`.
- `README.md`, `CHANGELOG.md`, `LICENSE`: default Flutter package template placeholders.
- No `AGENTS.md`, `example/`, `docs/`, `.github/`, or `git` repository initialized yet.

---

## 2. Core Dependencies & Platform Support

### 2.1 Core Dependencies
The package will depend only on stable, verified versions of:
- `flutter` (SDK)
- `firebase_core` (latest stable compatible with workspace SDK, e.g., `^5.x` / verified via `flutter pub get`)
- `firebase_messaging` (latest stable compatible with workspace SDK, e.g., `^17.x` / verified via `flutter pub get`)
- `flutter_local_notifications` (latest stable compatible with workspace SDK, e.g., `^23.x` / verified via `flutter pub get`)
- `meta` (for `@immutable`, `@visibleForTesting`, etc., already in Flutter SDK transitive set)

Optional integrations (persistence, flavor config, HTTP token sync, navigation frameworks) MUST be exposed via abstract Dart interfaces without adding hard package dependencies.

### 2.2 Platform Compatibility Matrix (Verified SDK Capabilities)

| Capability | Android | iOS | macOS | Web | Windows / Linux |
| :--- | :---: | :---: | :---: | :---: | :---: |
| `firebase_core` init | Supported | Supported | Supported | Supported | Unsupported by `fcm_config` (no FCM) |
| FCM token retrieval (`getToken`) | Supported | Supported (requires APNs) | Supported (requires APNs) | Supported (requires VAPID key + SW) | Unsupported (`UnsupportedPlatformException`) |
| Token refresh stream | Supported | Supported | Supported | Supported (browser lifecycle dependent) | Unsupported |
| Client-side topic subscribe/unsubscribe | Supported | Supported | Supported | **Not supported natively** (optional backend adapter supported) | Unsupported |
| Foreground FCM reception | Supported | Supported | Supported | Supported | Unsupported |
| Background isolate handler | Supported | Supported | Supported | Service Worker JS (`firebase-messaging-sw.js`) | Unsupported |
| Terminated launch (`getInitialMessage`) | Supported | Supported | Supported | Limited (Service Worker click handling) | Unsupported |
| Local notifications (`flutter_local_notifications`) | Supported (channels) | Supported (`UNUserNotificationCenter`) | Supported (`UNUserNotificationCenter`, 10.14+) | Supported (Browser Notifications API, no scheduling) | Not targeted by `fcm_config` |
| Notification permissions | Android 13+ (`POST_NOTIFICATIONS`) | Apple `UNUserNotificationCenter` | Apple `UNUserNotificationCenter` | Browser Notification API (user-gesture recommended) | Unsupported |

**Unsupported Platform Behavior:**
- On unsupported platforms (Windows, Linux, Fuchsia) or unsupported per-platform operations (e.g., native client-side topic subscription on Web when no backend topic adapter is configured), the package MUST throw a structured `FcmUnsupportedPlatformException` (or handle gracefully via configured policy/fallback when explicitly documented) rather than crashing with uncaught `MissingPluginException` or `UnimplementedError`.

---

## 3. Functional Requirements

### FR-01: Firebase & Package Initialization
- **FR-01.1:** Support initializing Firebase using caller-provided `FirebaseOptions` (or default native config files when `options` is omitted on mobile).
- **FR-01.2:** Detect and reuse an already-initialized default Firebase app (`Firebase.apps.isNotEmpty`) without throwing duplicate-app errors.
- **FR-01.3:** Support safe, idempotent repeated `initialize()` calls (return existing state / no-op once initialized unless explicitly disposed/reset).
- **FR-01.4:** Protect against concurrent `initialize()` calls using an in-flight `Future` lock so parallel callers await the same initialization operation.
- **FR-01.5:** Expose explicit initialization lifecycle state (`uninitialized`, `initializing`, `initialized`, `failed`, `disposed`).
- **FR-01.6:** Support recovery after a failed initialization: a failed attempt MUST clear the in-flight lock and transition to `failed` so subsequent `initialize()` calls can retry cleanly.
- **FR-01.7:** Validate `NotificationConfig` before executing side effects (e.g., valid environment name, valid default topic names, valid topic prefix, non-negative retry settings, valid channel IDs).
- **FR-01.8:** Reject operations requiring initialization with `FcmNotInitializedException` when called before initialization completes.
- **FR-01.9:** Support `dispose()` to cancel all internal stream subscriptions and cleanly release resources (and allow re-initialization in tests or app lifecycle resets).

### FR-02: FCM Token Management
- **FR-02.1:** Retrieve current FCM token via `tokens.getToken()` (passing configured Web `vapidKey` automatically on Web).
- **FR-02.2:** Delete current FCM token via `tokens.deleteToken()` and notify configured backend sync adapter if present.
- **FR-02.3:** Subscribe to and expose token refresh events via `tokens.onTokenRefresh` stream.
- **FR-02.4:** On Apple platforms (iOS/macOS), check and optionally wait/retry for APNs token readiness (`getAPNSToken()`) with configurable timeout/backoff before requesting FCM token or subscribing to topics, returning/throwing clear diagnostics if APNs is unavailable (e.g., simulator without APNs).
- **FR-02.5:** Handle `null` / unavailable tokens and token retrieval errors by throwing structured `FcmTokenException` (with transient retry support where applicable).
- **FR-02.6:** Provide a pluggable `TokenSyncAdapter` interface (`syncToken`, `removeToken`, `onTokenRefresh`) without coupling to any backend provider.
- **FR-02.7:** Provide explicit `onUserLogin(userId, {metadata})` and `onUserLogout({deleteToken, clearTopicSubscriptions})` lifecycle methods to coordinate token syncing, optional token rotation/deletion, and topic resynchronization.
- **FR-02.8:** Never emit raw FCM or APNs tokens in logs at any log level; always redact tokens.

### FR-03: Topic Management
- **FR-03.1:** Subscribe to a single topic (`topics.subscribe(topic)`).
- **FR-03.2:** Unsubscribe from a single topic (`topics.unsubscribe(topic)`).
- **FR-03.3:** Subscribe to multiple topics (`topics.subscribeAll(topics)`) and unsubscribe from multiple topics (`topics.unsubscribeAll(topics)`), returning a structured `TopicBatchResult` reporting per-topic successes and individual failures without aborting the entire batch.
- **FR-03.4:** Support `defaultTopics` configured in `NotificationConfig` (automatically subscribed when configured and platform/prerequisites allow).
- **FR-03.5:** Support dynamic topic registration/unregistration at runtime.
- **FR-03.6:** Validate topic names against Firebase FCM topic syntax (`^[a-zA-Z0-9-_.~%]{1,900}$`) after prefix/environment resolution; throw `FcmInvalidTopicException` for invalid names.
- **FR-03.7:** Support optional custom `topicPrefix` and environment-scoped topic naming (e.g., `prod_news` or custom formatter/resolver).
- **FR-03.8:** Support configurable retry handling for transient topic subscription failures.
- **FR-03.9:** Support optional local persistence via a pluggable `TopicSubscriptionStore` interface (with an in-memory default implementation).
- **FR-03.10:** Clearly distinguish locally tracked **desired subscriptions** from **server-confirmed subscriptions** in models and APIs (`TopicSubscriptionState` / `desiredTopics` vs `confirmedTopics`).
- **FR-03.11:** Support restoring desired subscriptions and resynchronizing them after token refresh or user session changes (`topics.syncDesiredTopics()`).
- **FR-03.12:** On platforms without client-side topic support (e.g., Web), delegate to an optional `TopicBackendAdapter` if configured; otherwise throw `FcmUnsupportedPlatformException`.

### FR-04: Push Notification Lifecycle
- **FR-04.1 (Foreground):** Listen to `FirebaseMessaging.onMessage`, parse into `FcmNotificationMessage`, emit on `onMessage` stream, execute custom callbacks, and display a local notification when configured (`foregroundPresentation` / predicate) while preventing duplicate presentation (e.g., disabling redundant Apple OS foreground alert or deduplicating by message ID).
- **FR-04.2 (Background):** Provide a registration helper for top-level `@pragma('vm:entry-point')` background handlers, document isolate constraints clearly, and provide a helper to safely ensure Firebase initialization inside the background isolate without touching UI/navigation APIs.
- **FR-04.3 (Terminated & Background Tap):** Check `getInitialMessage()` and local notification launch details on initialization, listen to `onMessageOpenedApp` and local notification tap responses, emit on `onNotificationOpened`, defer navigation until the app marks navigation ready, and deduplicate by message/notification ID to prevent duplicate open events.

### FR-05: Local Notification Management
- **FR-05.1:** Initialize `flutter_local_notifications` with platform-specific settings (Android default icon, Apple/Darwin settings, Web settings).
- **FR-05.2:** Support defining multiple `NotificationChannelConfig` entries (ID, name, description, importance, priority, sound, vibration, badge, lights) and creating Android notification channels during initialization.
- **FR-05.3:** Support displaying immediate local notifications programmatically (`localNotifications.show(...)`) and from foreground FCM messages, with custom icon, channel ID, sound, vibration, and serialized payload.
- **FR-05.4:** Support handling notification tap callbacks (both foreground/background taps and app launch from local notification).
- **FR-05.5:** Support `cancel(id)` and `cancelAll()`.
- **FR-05.6:** Support configurable foreground presentation options (Apple `setForegroundNotificationPresentationOptions` and custom foreground display predicate).

### FR-06: Permission Management
- **FR-06.1:** Provide `permissions.requestPermission(...)` and `permissions.getStatus()`.
- **FR-06.2:** Never request permissions automatically during `initialize()` unless `config.requestPermission == true`.
- **FR-06.3:** Map platform permission responses into a strongly typed `NotificationPermissionResult` with `NotificationPermissionStatus` (`authorized`, `denied`, `provisional`, `undetermined`, `unsupported`) and granular platform flags (alert, badge, sound, announcement, criticalAlert).
- **FR-06.4:** Support Android 13+ (`POST_NOTIFICATIONS` via `flutter_local_notifications` / `firebase_messaging`), Apple (iOS/macOS), and Web browser notification permissions.
- **FR-06.5:** Support optional permission change callbacks.

### FR-07: Notification Payload Models
- **FR-07.1:** Provide an immutable, strongly typed `FcmNotificationMessage` model containing:
  - `id` (deterministic or generated notification ID)
  - `messageId` (FCM message ID, nullable)
  - `title` (nullable `String`)
  - `body` (nullable `String`)
  - `imageUrl` (nullable `String`, platform-resolved from Android/Apple/Web/data)
  - `type` (typed enum/value object supporting known & unknown types cleanly)
  - `route` (nullable `String`)
  - `action` (nullable `String`)
  - `channelId` (nullable `String`)
  - `data` (`Map<String, dynamic>`, unmodifiable extensible custom data)
  - `sentTime` (nullable `DateTime`)
  - `source` (enum: `foreground`, `background`, `terminated`, `local`)
- **FR-07.2:** Support `toJson()`, `fromJson()`, and `fromRemoteMessage(RemoteMessage)`.
- **FR-07.3:** Handle null fields, unknown notification types, and malformed payloads safely (graceful fallback or `FcmPayloadException` when strictly parsing invalid JSON).
- **FR-07.4:** Validate/sanitize untrusted payload values before routing or rendering.

### FR-08: Notification Navigation
- **FR-08.1:** Provide a framework-independent `NotificationNavigator` interface and a `NotificationNavigationCoordinator` managing:
  - Route extraction (default from `message.route` / `message.data['route']` or custom `RouteResolver`).
  - Route allowlist validation (exact paths, prefixes, or `RegExp` patterns; block unallowed routes and arbitrary external schemes/commands).
  - Navigation readiness buffering (`markNavigationReady()`, `markNavigationNotReady()`) so terminated-state taps are queued and flushed once the app router is mounted.
  - Duplicate open-event protection (bounded deduplication cache by `messageId` / notification signature).
- **FR-08.2:** Provide documented, runnable integration adapters/examples for Flutter `Navigator`, `GoRouter`, `AutoRoute`, and `GetX` without depending on them in `pubspec.yaml`.

### FR-09: Environment & Flavor Support
- **FR-09.1:** Support `NotificationEnvironment` (`development`, `staging`, `production`, and custom environments).
- **FR-09.2:** Allow environment-specific `FirebaseOptions`, notification channels, topic prefixes/naming, Web VAPID keys, logging levels, and backend sync adapters.
- **FR-09.3:** Provide an optional adapter/factory pattern and documentation for integrating with external `flavor_config` packages.

### FR-10: Error Handling & Retry Policy
- **FR-10.1:** Provide a structured sealed/base exception hierarchy (`FcmConfigException`) with error codes, message, original `cause`, and `stackTrace`:
  - `FcmInitializationException`
  - `FcmNotInitializedException`
  - `FcmTokenException`
  - `FcmTopicException`
  - `FcmInvalidTopicException`
  - `FcmPermissionException`
  - `FcmLocalNotificationException`
  - `FcmUnsupportedPlatformException`
  - `FcmPayloadException`
  - `FcmNavigationException`
- **FR-10.2:** Implement a configurable `RetryPolicy` (max attempts, initial delay, backoff multiplier, max delay, `shouldRetry` predicate) applied only to transient errors; permanent errors (invalid topic, invalid config, unsupported platform, permission denied, not initialized) MUST NOT be retried.

### FR-11: Logging & Redaction
- **FR-11.1:** Provide `FcmLogger` interface with `debug`, `info`, `warning`, `error` levels and a built-in `DefaultFcmLogger`.
- **FR-11.2:** Disable verbose logging by default (`enableLogging: false`, default min level `warning` or `none`).
- **FR-11.3:** Automatically redact FCM/APNs tokens and configurable sensitive payload keys (e.g., `token`, `authorization`, `password`, `secret`, `email`, `phone`, `ssn`, `otp`) in all log messages and exception string representations.

---

## 4. Non-Functional Requirements

| ID | Category | Requirement |
| :--- | :--- | :--- |
| **NFR-01** | **Sound Null Safety & Typing** | 100% sound null safety; zero `dynamic` leaks in public APIs except extensible JSON `data` maps; strict analysis rules. |
| **NFR-02** | **SOLID & Modularity** | Clear separation of concerns (config, core coordinator, token service, topic service, permission service, local notification service, navigation coordinator, logging, retry). All platform/SDK calls abstracted behind thin injectable adapters for testability. |
| **NFR-03** | **Minimal Dependencies** | Only `flutter`, `firebase_core`, `firebase_messaging`, `flutter_local_notifications`, and `meta` in runtime `dependencies`. Zero bloat. |
| **NFR-04** | **Concurrency & Resource Safety** | Initialization is mutex/Future-guarded; stream controllers and subscriptions are cleanly disposed; bounded memory for deduplication caches (e.g., LRU/FIFO cap). |
| **NFR-05** | **Security** | No service accounts, no HTTP v1 sending, untrusted payload validation, route allowlisting, token & PII redaction, topic validation, documented logout hygiene. |
| **NFR-06** | **Testability & Coverage** | Unit test suite covering all core services, edge cases, concurrency, retries, redaction, and routing via fakes; deterministic and fast (< 10s). |
| **NFR-07** | **Documentation Quality** | Complete `README.md` with Mermaid diagrams, platform setup guides, API docs (`///`) on all public symbols, and runnable example app. |
| **NFR-08** | **CI/CD & Pub Quality** | Clean `dart format`, zero `flutter analyze` issues, passing `flutter test --coverage`, passing example build/analyze, passing `dart pub publish --dry-run`. |

---

## 5. External Interfaces

### 5.1 Recommended Public API Surface
```dart
// Initialization
await FCMConfig.instance.initialize(
  options: DefaultFirebaseOptions.currentPlatform,
  config: const NotificationConfig(
    environment: NotificationEnvironment.production, // or string-backed helper
    defaultTopics: ['all', 'announcements'],
    enableLogging: false,
    requestPermission: false,
  ),
);

// Tokens
final token = await FCMConfig.instance.tokens.getToken();
await FCMConfig.instance.tokens.deleteToken();
FCMConfig.instance.tokens.onTokenRefresh.listen((newToken) {});

// Topics
await FCMConfig.instance.topics.subscribe('news');
final batchResult = await FCMConfig.instance.topics.subscribeAll(['promotions', 'announcements']);
await FCMConfig.instance.topics.unsubscribe('news');

// Permissions
final permission = await FCMConfig.instance.permissions.requestPermission();

// Local notifications
await FCMConfig.instance.localNotifications.show(message);
await FCMConfig.instance.localNotifications.cancel(notificationId);
await FCMConfig.instance.localNotifications.cancelAll();

// Streams
FCMConfig.instance.onMessage.listen((FcmNotificationMessage message) {});
FCMConfig.instance.onNotificationOpened.listen((FcmNotificationMessage message) {});

// Navigation readiness
FCMConfig.instance.navigation.markReady();
```
*(Note: We will also support creating isolated `FCMConfig(...)` instances via constructor injection for apps using `get_it`, `riverpod`, `provider`, or unit testing, alongside the convenient `FCMConfig.instance` singleton.)*
