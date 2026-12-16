# AGENTS.md — Engineering Guide for AI Agents

## Purpose
This repository contains the `typed_fcm_config` Flutter package, designed to provide a lightweight, strongly typed, production-ready abstraction over `firebase_core`, `firebase_messaging`, and `flutter_local_notifications`.

## Architecture Rules
- **Minimal Dependencies**: Runtime `dependencies` MUST remain limited to `flutter`, `firebase_core`, `firebase_messaging`, `flutter_local_notifications`, and `meta`. Do not add navigation, storage, HTTP, or state-management packages to `pubspec.yaml`.
- **Adapter Pattern for Testability**: All calls to Firebase and `flutter_local_notifications` MUST go through `FirebaseCoreAdapter`, `FirebaseMessagingAdapter`, `LocalNotificationAdapter`, and `PlatformInfo` so unit tests stay 100% deterministic.
- **Public API Compatibility**: Keep `lib/typed_fcm_config.dart` as the single barrel export. Keep `FCMConfig.instance` ergonomic while supporting constructor injection (`FCMConfig(...)`) for DI and testing.
- **Security Invariants**:
  - Never commit real Firebase configs (`google-services.json`, `GoogleService-Info.plist`, service accounts).
  - Never add client-side FCM HTTP v1 sending.
  - Keep `enableLogging: false` and `requestPermission: false` as defaults in `NotificationConfig`.
  - Keep `LogRedactor` active in `DefaultFcmLogger` and `FcmConfigException.toString()`.
  - Keep `RouteAllowlist` validation enforced in `NotificationNavigationCoordinator`.
  - Never conflate locally persisted `desiredTopics` with server-`confirmedTopics`.

## Validation Commands
Run before completing any code change:
```bash
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test --coverage
cd example && flutter pub get && flutter analyze && flutter test && cd ..
dart pub publish --dry-run
```

## Honesty & Testing Policy
- Never fabricate test results or claim live Firebase delivery was tested unless physical devices and a configured Firebase project were actually used.
- Keep live device integration tests separated under `test/integration/` and skipped by default.
