# Changelog

All notable changes to `typed_fcm_config` will be documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## 0.0.4

### Added
- **Web WASM Compatibility (`is:wasm-ready`, 160/160 pub.dev score)**:
  - Isolated `flutter_local_notifications` behind conditional imports (`local_notification_adapter_io.dart` vs `local_notification_adapter_web.dart` via `dart:js_interop`) so Web and WASM builds never pull in `dart:io`.
  - Added WASM-safe `LocalNotificationOptions` and `LocalNotificationOptionsBuilder` (supporting `bigText`, `subtitle`, `summaryText`, `tag`, `groupKey`, `threadIdentifier`, `ongoing`, `silent`, `badgeNumber`, Apple presentation flags, and a native `platformDetails` escape hatch for Android/iOS/macOS).
  - Added platform-agnostic `BackgroundLocalNotificationCallback` typedef for background local notification tap handlers.

## 0.0.3

### Changed
- Shortened `pubspec.yaml` package description to meet pub.dev's 60–180 character guideline and declared explicit supported `platforms` (`android`, `ios`, `macos`, `web`).
- Updated GitHub Actions release workflow to use the official `dart-lang/setup-dart` OIDC publishing workflow.

## 0.0.2

### Added
- **Safe Firebase Initialization (`FCMConfig`, `FirebaseInitializer`)**:
  - `FirebaseOptions` support, pre-initialized default app reuse, duplicate-app tolerance, idempotent repeated calls, concurrency-protected in-flight lock, lifecycle state stream, and failure recovery.
- **FCM Token Management (`TokenService`)**:
  - Token retrieval, deletion, refresh stream with retryable backend refresh sync, Apple APNs token readiness polling, Web VAPID key & custom service worker path support, pluggable `TokenSyncAdapter`, and `onUserLogin` / `onUserLogout` lifecycle helpers.
- **Topic Management (`TopicService`)**:
  - Single and batch subscribe/unsubscribe with per-topic failure reporting (`TopicBatchResult`), single APNs readiness wait per batch on Apple platforms, non-blocking default topic subscriptions on init (`awaitDefaultTopicsOnInit: false`), FCM regex validation (`TopicValidator`), custom prefixes and environment-scoped naming, transient retry handling, optional persistence (`TopicSubscriptionStore`), explicit separation between `desiredTopics` and server-`confirmedTopics`, and optional `TopicBackendAdapter` for Web.
- **Push Notification Lifecycle & Local Notifications (`LocalNotificationService`, `ForegroundMessageHandler`, `BackgroundMessageSupport`)**:
  - Foreground, background (`@pragma('vm:entry-point')` isolate-safe helpers), and terminated (`getInitialMessage` + local launch with `onNotificationOpened` cold-start replay and `initialMessage` getter) handling with bounded duplicate presentation and duplicate open-event prevention.
  - Multiple Android notification channels, importance/priority, custom icons, platform-specific sounds (`androidSound` / `appleSound`), vibration, customizable `LocalNotificationDetailsBuilder` escape hatch, payload callbacks, `cancel(id)`, and `cancelAll()`.
- **Permission Management (`PermissionService`)**:
  - Explicit opt-in permission requests (disabled by default during `initialize()`) across Android 13+, iOS, macOS, and Web with strongly typed `NotificationPermissionResult`.
- **Strongly Typed Payload Models (`FcmNotificationMessage`, `NotificationType`)**:
  - JSON and `RemoteMessage` parsing with safe null/unknown/malformed handling.
- **Framework-Independent Navigation (`NotificationNavigationCoordinator`, `NotificationNavigator`, `RouteAllowlist`)**:
  - Route allowlist validation, cold-start readiness buffering (`markReady()`), and integration guides for Flutter `Navigator`, `GoRouter`, `AutoRoute`, and `GetX`.
- **Flavor & Environment Profiles (`FcmEnvironmentProfile`, `FcmFlavorProvider`)**:
  - Built-in development, staging, production, and custom environment support.
- **Security, Logging & Error Handling**:
  - Sealed `FcmConfigException` hierarchy with automatic token redaction, `DefaultFcmLogger` (disabled by default) with `LogRedactor`, and configurable `RetryPolicy` that never retries permanent errors.
- **Example App, Documentation & CI/CD**:
  - Complete Material 3 example app, full documentation with Mermaid diagrams, comprehensive unit test suite, and GitHub Actions CI/CD workflows.
