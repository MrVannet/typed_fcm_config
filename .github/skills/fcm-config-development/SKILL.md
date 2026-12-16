---
name: fcm-config-development
description: Standards and workflows for maintaining, extending, testing, and releasing the fcm_config Flutter package.
---

# `fcm_config` Package Development Skill

Use this skill when modifying, extending, debugging, or preparing releases for the `fcm_config` Flutter package.

## Architecture Invariants

1. **Facade + Domain Services**: Keep `FCMConfig` thin and delegate domain logic to `TokenService`, `TopicService`, `PermissionService`, `LocalNotificationService`, `ForegroundMessageHandler`, and `NotificationNavigationCoordinator`.
2. **Injectable Adapters**: Route every SDK call through `FirebaseCoreAdapter`, `FirebaseMessagingAdapter`, `LocalNotificationAdapter`, and `PlatformInfo`. Never add direct static Firebase calls inside services.
3. **Strict Lints & Null Safety**: Respect `analysis_options.yaml` (`strict-casts`, `strict-inference`, `strict-raw-types`, `public_member_api_docs`).
4. **Security Defaults**:
   - `enableLogging: false` and `requestPermission: false` by default.
   - Redact tokens/PII via `LogRedactor`.
   - Enforce `RouteAllowlist` before calling `NotificationNavigator.navigate`.
   - Validate all topic names via `TopicValidator`.
   - Separate `desiredTopics` from server-`confirmedTopics`.

## Standard Verification Workflow

```bash
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test --coverage
cd example && flutter pub get && flutter analyze && flutter test && cd ..
dart pub publish --dry-run
```
