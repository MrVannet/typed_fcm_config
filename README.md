# `typed_fcm_config`

A lightweight, strongly typed, production-ready Flutter package that simplifies **Firebase Cloud Messaging (FCM)**, device token management, topic subscriptions, local notifications, permission handling, and secure notification navigation across multiple Flutter applications.

---

## Features

- **Safe Firebase Initialization**: `FirebaseOptions` support, pre-initialized default app reuse, idempotent repeated calls, concurrency protection, explicit lifecycle states, and failure recovery.
- **FCM Token Lifecycle**: `getToken()`, `deleteToken()`, `onTokenRefresh`, Apple APNs readiness polling, Web VAPID key & custom service worker support, pluggable `TokenSyncAdapter`, and `onUserLogin()` / `onUserLogout()` hooks.
- **Robust Topic Management**: Single & batch subscribe/unsubscribe with per-topic failure reporting (`TopicBatchResult`), FCM regex validation, custom prefixes & environment-scoped topic names, transient retries, optional persistence (`TopicSubscriptionStore`), explicit separation between **desired** and **server-confirmed** topics, and optional `TopicBackendAdapter` for Web.
- **Complete Notification Lifecycle**: Foreground, background (`@pragma('vm:entry-point')` isolate-safe helpers), and terminated (`getInitialMessage` + local launch) handling with duplicate presentation and duplicate open-event protection.
- **Local Notifications**: Multiple Android notification channels, importance/priority, custom icons, sounds, vibration, payload tap callbacks, `cancel(id)`, `cancelAll()`, and Apple foreground presentation controls.
- **Explicit Permission Management**: Opt-in by default (`requestPermission: false`) across Android 13+, iOS, macOS, and Web with strongly typed `NotificationPermissionResult`.
- **Strongly Typed Payload Models**: Immutable `FcmNotificationMessage` with JSON & `RemoteMessage` conversion, safe null/unknown type handling, and malformed payload protection.
- **Framework-Independent Navigation**: Plug into Flutter `Navigator`, `GoRouter`, `AutoRoute`, or `GetX` with zero router dependencies, `RouteAllowlist` enforcement, and cold-start readiness buffering (`markReady()`).
- **Multi-Environment & Flavor Ready**: Built-in `development`, `staging`, `production`, and custom environment profiles with optional `flavor_config` integration.
- **Security & Observability First**: Verbose logging disabled by default, automatic FCM/APNs/PII redaction in logs and exceptions, structured sealed `FcmConfigException` hierarchy, and smart `RetryPolicy` that never retries permanent errors.

---

## Architecture

```mermaid
flowchart TD
    App["Consuming Flutter App"] --> Facade["FCMConfig Facade"]
    Facade --> Init["FirebaseInitializer"]
    Facade --> Tokens["TokenService"]
    Facade --> Topics["TopicService"]
    Facade --> Perms["PermissionService"]
    Facade --> Local["LocalNotificationService"]
    Facade --> Fg["ForegroundMessageHandler"]
    Facade --> Nav["NotificationNavigationCoordinator"]

    Tokens --> TokenSync["TokenSyncAdapter"]
    Topics --> Store["TopicSubscriptionStore"]
    Topics --> TopicBackend["TopicBackendAdapter"]
    Nav --> Allowlist["RouteAllowlist"]
    Nav --> Navigator["NotificationNavigator"]
    Fg --> Local

    Init --> Core["firebase_core"]
    Tokens --> Messaging["firebase_messaging"]
    Topics --> Messaging
    Perms --> Messaging
    Local --> FLN["flutter_local_notifications"]
```

---

## Platform Compatibility

| Capability | Android | iOS | macOS | Web | Windows / Linux |
| :--- | :---: | :---: | :---: | :---: | :---: |
| Firebase Initialization | Supported | Supported | Supported | Supported | Unsupported (`FcmUnsupportedPlatformException`) |
| FCM Token Retrieval & Refresh | Supported | Supported (APNs required) | Supported (APNs required) | Supported (VAPID key + SW required) | Unsupported |
| Client-Side Topic Subscriptions | Supported | Supported | Supported | **Via `TopicBackendAdapter`** (native unsupported) | Unsupported |
| Foreground Messages | Supported | Supported | Supported | Supported | Unsupported |
| Background Handler | Top-level `@pragma('vm:entry-point')` | Top-level `@pragma('vm:entry-point')` | Top-level `@pragma('vm:entry-point')` | `firebase-messaging-sw.js` | Unsupported |
| Terminated Launch Handling | Supported | Supported | Supported | Service Worker click | Unsupported |
| Local Notifications | Full (channels, sound, vibration) | Full (`UNUserNotificationCenter`) | Full (macOS 10.14+) | Browser Notifications API (immediate only) | Unsupported |
| Notification Permissions | Android 13+ (`POST_NOTIFICATIONS`) | Apple permissions + provisional | Apple permissions + provisional | Browser Notification API | Unsupported |

On unsupported platforms (Windows, Linux, Fuchsia) or unsupported operations (such as client-side topic subscription on Web without a `TopicBackendAdapter`), `typed_fcm_config` throws a structured `FcmUnsupportedPlatformException`.

---

## Installation

Add `typed_fcm_config` to your `pubspec.yaml`:

```yaml
dependencies:
  typed_fcm_config: ^0.0.4
```

Or via Git / local path for private consumption:

```yaml
dependencies:
  typed_fcm_config:
    git:
      url: https://github.com/MrVannet/typed_fcm_config.git
      ref: v0.0.4
```

Then run:

```bash
flutter pub get
```

---

## Quick Start

```dart
import 'package:typed_fcm_config/typed_fcm_config.dart';
import 'package:flutter/material.dart';
import 'firebase_options.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  await BackgroundMessageSupport.ensureFirebaseInitializedInBackground(
    options: DefaultFirebaseOptions.currentPlatform,
  );
  final parsed = BackgroundMessageSupport.parseBackgroundMessage(message);
  // Perform background-safe work only (no UI or navigation).
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  await FCMConfig.instance.initialize(
    options: DefaultFirebaseOptions.currentPlatform,
    onBackgroundMessage: firebaseMessagingBackgroundHandler,
    config: const NotificationConfig(
      environment: NotificationEnvironment.production,
      defaultTopics: ['all', 'announcements'],
      enableLogging: false,
      requestPermission: false,
      routeAllowlist: RouteAllowlist(
        exactRoutes: {'/home', '/notifications'},
        allowedPrefixes: ['/orders/'],
      ),
    ),
  );

  // Retrieve device token (after requesting permission at the right UX moment)
  final token = await FCMConfig.instance.tokens.getToken();

  // Manage topics
  await FCMConfig.instance.topics.subscribe('news');
  await FCMConfig.instance.topics.subscribeAll(['promotions', 'announcements']);
  await FCMConfig.instance.topics.unsubscribe('news');

  // Listen for incoming foreground messages
  FCMConfig.instance.onMessage.listen((FcmNotificationMessage message) {
    // Handle incoming foreground notification.
  });

  // Listen for notification taps (terminated, background, and local)
  FCMConfig.instance.onNotificationOpened.listen((FcmNotificationMessage message) {
    // Handle notification navigation or analytics.
  });

  runApp(const MyApp());
}
```

> **Dependency Injection:** Prefer constructor injection? Create an isolated `FCMConfig()` instance and register it in `get_it`, `riverpod`, or `provider` instead of using `FCMConfig.instance`.

---

## Lifecycle & Workflow Diagrams

### Initialization Flow

```mermaid
sequenceDiagram
    participant App
    participant FCMConfig
    participant Firebase as firebase_core
    participant Local as LocalNotificationService
    participant Topics as TopicService

    App->>FCMConfig: initialize(options, config)
    FCMConfig->>FCMConfig: Validate config (fail fast)
    FCMConfig->>Firebase: Reuse existing default app or initializeApp()
    FCMConfig->>Local: Initialize plugin & register Android channels
    FCMConfig->>FCMConfig: Attach onMessage, onMessageOpenedApp, onTokenRefresh
    opt requestPermission == true
        FCMConfig->>FCMConfig: permissions.requestPermission()
    end
    FCMConfig->>Topics: Restore persisted desired topics & subscribe defaultTopics
    FCMConfig->>FCMConfig: Inspect getInitialMessage() & local launch details
    FCMConfig-->>App: Ready (InitializationStatus.initialized)
```

### Notification Delivery Flow

```mermaid
flowchart LR
    Backend["Trusted Backend (Firebase Admin SDK)"] -->|FCM HTTP v1| FCM["Firebase Cloud Messaging"]
    FCM -->|Foreground| FG["ForegroundMessageHandler"]
    FG -->|Deduplicate| Stream["onMessage Stream"]
    FG -->|If configured| Local["LocalNotificationService.show()"]
    FCM -->|Background| BG["@pragma('vm:entry-point') Isolate Handler"]
    FCM -->|Background/Terminated Tap| Nav["NotificationNavigationCoordinator"]
    Local -->|User Tap| Nav
    Nav -->|Validate RouteAllowlist & Deduplicate| Router["NotificationNavigator (GoRouter / Navigator / AutoRoute / GetX)"]
```

### Token Refresh & Backend Sync Flow

```mermaid
sequenceDiagram
    participant FCM as FirebaseMessaging
    participant Tokens as TokenService
    participant Backend as TokenSyncAdapter
    participant Topics as TopicService

    FCM-->>Tokens: onTokenRefresh(newToken)
    Tokens->>Tokens: Cache token & redact in logs
    Tokens->>Backend: onTokenRefresh(newToken, previousToken, userId)
    opt autoSyncTopicsOnTokenRefresh == true
        Tokens->>Topics: syncDesiredTopics()
    end
```

### Topic Subscription Flow

```mermaid
sequenceDiagram
    participant App
    participant Topics as TopicService
    participant Store as TopicSubscriptionStore
    participant Native as FirebaseMessaging (Android/iOS/macOS)
    participant WebBackend as TopicBackendAdapter (Web)

    App->>Topics: subscribe('news')
    Topics->>Topics: Resolve prefix/env & validate regex
    Topics->>Store: Save desiredTopics
    alt Mobile / macOS
        Topics->>Native: subscribeToTopic(resolved) (with RetryPolicy)
    else Web
        Topics->>WebBackend: subscribe(token, resolved) (with RetryPolicy)
    end
    Topics->>Topics: Mark server-confirmed in confirmedTopics
```

---

## Firebase & Platform Setup

### Firebase Setup
1. Create separate Firebase projects for `development`, `staging`, and `production`.
2. Run `flutterfire configure` in your consuming application to generate `firebase_options.dart`.
3. Never commit service account JSON files or Firebase Admin SDK private keys to your repository.

### Android Setup
- Place `google-services.json` in `android/app/` (or per flavor directory).
- Enable Java 8+ core library desugaring in `android/app/build.gradle.kts` (required by `flutter_local_notifications`).
- Add `<uses-permission android:name="android.permission.POST_NOTIFICATIONS" />` and default channel/icon `<meta-data>` to `AndroidManifest.xml` (see [example/android/AndroidManifest.sample.xml](example/android/AndroidManifest.sample.xml)).

### iOS & macOS Setup
- Add `GoogleService-Info.plist` to Xcode.
- Enable **Push Notifications** and **Background Modes → Remote notifications** in Signing & Capabilities.
- Upload your Apple APNs Authentication Key (`.p8`) to Firebase Console → Cloud Messaging.
- Configure `UNUserNotificationCenter.current().delegate = self` in `AppDelegate.swift` (see [example/ios/AppDelegate.sample.swift](example/ios/AppDelegate.sample.swift)).
- Note: APNs tokens require a paid Apple Developer account and physical hardware; simulators cannot reliably receive APNs tokens.

### Web Setup
- Add `web/firebase-messaging-sw.js` (see [example/web/firebase-messaging-sw.js](example/web/firebase-messaging-sw.js)).
- Pass your Web Push VAPID public key to `NotificationConfig.webVapidKey`.
- Supply a `TopicBackendAdapter` to manage topic subscriptions on Web.

See the [Platform Setup & Backend Guide](https://github.com/MrVannet/typed_fcm_config/blob/main/docs/guides/platform_setup_and_backend.md) for full step-by-step instructions.

---

## FCM Token Management

```dart
// Retrieve current token (handles APNs readiness on Apple & VAPID key on Web)
final token = await FCMConfig.instance.tokens.getToken();

// Listen for token refreshes
FCMConfig.instance.tokens.onTokenRefresh.listen((newToken) {
  // Automatically forwarded to TokenSyncAdapter if configured.
});

// Login & Logout lifecycle integration
await FCMConfig.instance.onUserLogin(
  'user_123',
  metadata: {'platform': FCMConfig.instance.platform.current.name},
);

// On logout, unbind from backend, delete local token, and clear topics
await FCMConfig.instance.onUserLogout(
  deleteToken: true,
  clearTopicSubscriptions: true,
);
```

Provide a `TokenSyncAdapter` (or `CallbackTokenSyncAdapter`) to `initialize()` to integrate with any REST/GraphQL/gRPC backend.

---

## Topic Management

```dart
// Single subscribe / unsubscribe (applies configured topicPrefix & environment)
final resolved = await FCMConfig.instance.topics.subscribe('news');
await FCMConfig.instance.topics.unsubscribe('news');

// Batch operations report individual failures without aborting
final batchResult = await FCMConfig.instance.topics.subscribeAll([
  'all',
  'promotions',
  'announcements',
  'language_en',
]);
for (final failure in batchResult.failures) {
  debugPrint('Failed ${failure.topic}: ${failure.error}');
}

// Inspect desired vs. server-confirmed subscriptions
final state = FCMConfig.instance.topics.state;
print('Desired: ${state.desiredTopics}');
print('Server-confirmed: ${state.confirmedTopics}');
print('Pending reconciliation: ${state.pendingConfirmation}');

// Reconcile desired topics after connectivity/session changes
await FCMConfig.instance.topics.syncDesiredTopics();
```

> **Important:** Locally persisted desired topics (via `TopicSubscriptionStore`) are **never** falsely reported as server-confirmed until FCM or your `TopicBackendAdapter` confirms them. Never use topics as an authorization boundary.

---

## Local Notifications

Define multiple Android notification channels in `NotificationConfig.channels`:

```dart
const config = NotificationConfig(
  defaultAndroidIcon: '@mipmap/ic_launcher',
  defaultChannelId: 'general',
  channels: [
    NotificationChannelConfig(
      id: 'general',
      name: 'General Notifications',
      importance: NotificationImportance.high,
      priority: NotificationPriority.high,
    ),
    NotificationChannelConfig(
      id: 'alerts',
      name: 'Urgent Alerts',
      importance: NotificationImportance.max,
      priority: NotificationPriority.max,
      androidSound: 'urgent_chime',
      appleSound: 'urgent_chime.caf',
      enableLights: true,
    ),
  ],
);

// Customize local notification presentation (WASM-safe across Android/iOS/macOS/Web):
await FCMConfig.instance.initialize(
  options: DefaultFirebaseOptions.currentPlatform,
  config: config,
  localNotificationOptionsBuilder: (message, channel) => LocalNotificationOptions(
    bigText: message.body,
    threadIdentifier: channel.id,
  ),
);

// Trigger or cancel local notifications directly
await FCMConfig.instance.localNotifications.showSimple(
  id: 1001,
  title: 'Maintenance Notice',
  body: 'Scheduled maintenance begins at 02:00 UTC.',
  channelId: 'alerts',
  route: '/announcements',
);

await FCMConfig.instance.localNotifications.cancel(1001);
await FCMConfig.instance.localNotifications.cancelAll();
```

---

## Background Notifications & OS Restrictions

- Background handlers **must** be top-level functions annotated with `@pragma('vm:entry-point')`.
- Call `BackgroundMessageSupport.ensureFirebaseInitializedInBackground()` before using Firebase inside the background isolate.
- **Never** access `BuildContext`, `Navigator`, or UI state from a background isolate.
- **OS Delivery Limitations:**
  - Android Doze mode, OEM battery optimizers, and user force-stop states can delay or drop background notifications.
  - iOS throttles silent (`content-available: 1`) pushes and does not wake force-quit apps for silent data-only pushes.
  - Web requires an active service worker over HTTPS/`localhost`.

---

## Notification Navigation

Register a framework-independent `NotificationNavigator` (or `CallbackNotificationNavigator`), configure a `RouteAllowlist`, and call `markReady()` once your router is mounted:

```dart
await FCMConfig.instance.initialize(
  options: DefaultFirebaseOptions.currentPlatform,
  config: const NotificationConfig(
    routeAllowlist: RouteAllowlist(
      exactRoutes: {'/home', '/notifications'},
      allowedPrefixes: ['/orders/', '/chat/'],
    ),
  ),
  navigator: CallbackNotificationNavigator((route, message) async {
    goRouter.push(route, extra: message);
  }),
);

// Inside your app's first mounted frame after router setup:
await FCMConfig.instance.navigation.markReady();
```

Complete integration examples for **Flutter Navigator**, **GoRouter**, **AutoRoute**, **GetX**, and **authentication-aware navigation** are in the [Navigation & Flavors Guide](https://github.com/MrVannet/typed_fcm_config/blob/main/docs/guides/navigation_and_flavors.md).

---

## Flavor Integration

Use `FcmEnvironmentProfile` and `FcmFlavorProvider` (`MapFcmFlavorProvider` or an adapter around `flavor_config`) to supply environment-specific Firebase options, channels, topic prefixes, VAPID keys, logging levels, and backend endpoints:

```dart
final flavorProvider = MapFcmFlavorProvider(
  activeFlavor: const String.fromEnvironment('FLAVOR', defaultValue: 'production'),
  profiles: {
    'development': FcmEnvironmentProfile.development(
      firebaseOptions: DevFirebaseOptions.currentPlatform,
      topicPrefix: 'myapp',
    ),
    'staging': FcmEnvironmentProfile.staging(
      firebaseOptions: StagingFirebaseOptions.currentPlatform,
      topicPrefix: 'myapp',
    ),
    'production': FcmEnvironmentProfile.production(
      firebaseOptions: ProdFirebaseOptions.currentPlatform,
      topicPrefix: 'myapp',
    ),
  },
);

await FCMConfig.instance.initializeFromFlavor(flavorProvider: flavorProvider);
```

---

## Backend Integration

See the [Platform Setup & Backend Guide](https://github.com/MrVannet/typed_fcm_config/blob/main/docs/guides/platform_setup_and_backend.md) for backend token synchronization, Web topic management via `TopicBackendAdapter`, and Firebase Admin SDK HTTP v1 sending examples.

---

## API Reference

| Symbol | Purpose |
| :--- | :--- |
| `FCMConfig` | Main facade (`FCMConfig.instance` or DI constructor), lifecycle streams (`onMessage`, `onNotificationOpened` with cold-start replay, `onStateChanged`), `initialMessage`, `initialize()`, `initializeFromFlavor()`, `onUserLogin()`, `onUserLogout()`, `dispose()`. |
| `NotificationConfig` | Strongly typed configuration with upfront `validate()`, environment, topics, channels, foreground presentation, retry policy, VAPID key, APNs timeout, and `RouteAllowlist`. |
| `TokenService` | `getToken()`, `getApnsToken()`, `waitForApnsReadiness()`, `deleteToken()`, `syncToken()`, `onTokenRefresh`. |
| `TopicService` | `subscribe()`, `unsubscribe()`, `subscribeAll()`, `unsubscribeAll()`, `syncDesiredTopics()`, `restoreDesiredTopics()`, `clearAllSubscriptions()`, `desiredTopics`, `confirmedTopics`, `state`. |
| `PermissionService` | `getStatus()`, `requestPermission()`, `onStatusChanged`, `addListener()`. |
| `LocalNotificationService` | `show()`, `showSimple()`, `cancel()`, `cancelAll()`, `channels`, `addTapListener()`. |
| `NotificationNavigationCoordinator` | `markReady()`, `markNotReady()`, `setNavigator()`, `setRouteResolver()`, `isRouteAllowed()`. |
| `FcmNotificationMessage` | Immutable typed payload model with `fromRemoteMessage`, `fromJson`, `fromPayloadString`, `toJson`, `toPayloadString`. |
| `FcmConfigException` | Sealed exception hierarchy (`FcmInitializationException`, `FcmNotInitializedException`, `FcmTokenException`, `FcmTopicException`, `FcmInvalidTopicException`, `FcmPermissionException`, `FcmLocalNotificationException`, `FcmUnsupportedPlatformException`, `FcmPayloadException`, `FcmNavigationException`). |
| `FcmLogger` / `DefaultFcmLogger` / `LogRedactor` | Redacting logging subsystem disabled by default. |

---

## Security Considerations

- **Never embed Firebase service accounts** or send privileged FCM HTTP v1 requests from Flutter clients.
- **Treat push payloads as untrusted input**: always configure a strict `RouteAllowlist`.
- **Never send sensitive PII** (passwords, OTPs, health/financial records) in push notifications.
- **Do not use topics for authorization**: topics are broadcast channels, not access control.
- **Log & exception redaction**: verbose logs are off by default; `LogRedactor` redacts tokens and sensitive fields automatically.
- **Logout hygiene**: call `onUserLogout(deleteToken: true, clearTopicSubscriptions: true)` when users sign out.

See [SECURITY.md](SECURITY.md) for the full security policy.

---

## Troubleshooting

- **`apns-token-not-set` on iOS/macOS:** Confirm you are running on a physical device with a paid Apple Developer provisioning profile, Push Notifications capability enabled, and your `.p8` APNs key uploaded to Firebase Console. Increase `NotificationConfig.apnsTokenTimeout` if needed.
- **`FcmUnsupportedPlatformException` on Web topic subscribe:** Firebase Messaging Web SDK does not support client-side topic subscriptions. Provide a `TopicBackendAdapter` connected to your backend Admin SDK endpoint.
- **Duplicate notifications in foreground on iOS:** Keep `ForegroundPresentationConfig(showLocalNotification: true, presentAlertOnApple: false)` or vice versa — `typed_fcm_config` automatically suppresses local display when `presentAlertOnApple: true`.
- **Terminated-state notification tap doesn't navigate:** Ensure `FCMConfig.instance.navigation.markReady()` is called after your router mounts and that the payload's route matches `NotificationConfig.routeAllowlist`.

---

## Frequently Asked Questions

**Why aren't permissions requested automatically during `initialize()`?**  
Prompting immediately at cold start lowers user opt-in rates and violates platform UX best practices. Set `requestPermission: true` only if you intentionally want immediate prompting; otherwise call `FCMConfig.instance.permissions.requestPermission()` after showing an in-app explanation.

**Does `typed_fcm_config` depend on `go_router` or `shared_preferences`?**  
No. Keeping navigation, persistence, and HTTP sync as lightweight Dart interfaces prevents dependency bloat and version conflicts in consuming apps.

**Why are `desiredTopics` and `confirmedTopics` tracked separately?**  
Because local storage only reflects what the app *wants* to subscribe to — not whether FCM confirmed the subscription (e.g., if offline or after a token rotation). Call `syncDesiredTopics()` to reconcile them.

---

## Example Application

See the complete Material 3 example app in [example/](example/README.md). It runs immediately in **Demo Mode** (no credentials required) and includes full templates for connecting a real Firebase project.

---

## Contributing

Contributions are welcome! Please read [CONTRIBUTING.md](CONTRIBUTING.md) and run all formatting, analysis, and test checks before opening a pull request.

---

## License

Released under the [MIT License](LICENSE).
