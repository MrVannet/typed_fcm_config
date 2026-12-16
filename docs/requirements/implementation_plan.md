# Implementation Plan — `fcm_config`

**Version:** 1.0  
**Date:** 2026-12-16  
**Status:** Draft — Pending Approval

---

## 1. Planned Package Architecture

```text
fcm_config/
├── .github/
│   ├── workflows/
│   │   ├── ci.yml
│   │   └── publish.yml
│   └── skills/
│       └── fcm-config-development/
│           └── SKILL.md
├── lib/
│   ├── fcm_config.dart                  # Clean public barrel export
│   └── src/
│       ├── config/
│       │   ├── notification_config.dart
│       │   ├── notification_channel_config.dart
│       │   ├── notification_environment.dart
│       │   ├── foreground_presentation_config.dart
│       │   ├── retry_policy.dart
│       │   └── flavor_config_adapter.dart
│       ├── core/
│       │   ├── fcm_config.dart          # Main facade & lifecycle coordinator
│       │   ├── initialization_state.dart
│       │   ├── firebase_initializer.dart
│       │   ├── platform_info.dart
│       │   └── firebase_adapters.dart   # Thin wrappers over firebase_core, firebase_messaging, flutter_local_notifications
│       ├── enums/
│       │   ├── initialization_status.dart
│       │   ├── notification_importance.dart
│       │   ├── notification_permission_status.dart
│       │   ├── notification_priority.dart
│       │   ├── notification_source.dart
│       │   └── log_level.dart
│       ├── exceptions/
│       │   └── fcm_config_exception.dart
│       ├── handlers/
│       │   ├── background_message_handler.dart
│       │   ├── foreground_message_handler.dart
│       │   └── notification_navigation_coordinator.dart
│       ├── interfaces/
│       │   ├── fcm_logger.dart
│       │   ├── notification_navigator.dart
│       │   ├── token_sync_adapter.dart
│       │   ├── topic_backend_adapter.dart
│       │   └── topic_subscription_store.dart
│       ├── models/
│       │   ├── fcm_notification_message.dart
│       │   ├── notification_permission_result.dart
│       │   ├── notification_type.dart
│       │   ├── route_allowlist.dart
│       │   └── topic_models.dart
│       ├── services/
│       │   ├── local_notification_service.dart
│       │   ├── permission_service.dart
│       │   ├── token_service.dart
│       │   └── topic_service.dart
│       └── utils/
│           ├── deduplication_cache.dart
│           ├── default_fcm_logger.dart
│           ├── log_redactor.dart
│           ├── retry_executor.dart
│           └── topic_validator.dart
├── example/
│   ├── pubspec.yaml
│   ├── README.md
│   ├── android/                         # Platform setup templates (no real credentials)
│   ├── ios/
│   ├── web/
│   └── lib/
│       ├── main.dart
│       ├── firebase_options_placeholder.dart
│       ├── config/
│       ├── navigation/
│       └── screens/
├── test/
│   ├── fakes/                           # Shared fake adapters & helpers
│   ├── unit/                            # Comprehensive unit tests
│   └── integration/                     # Integration test specs & device-harness templates
├── docs/
│   ├── requirements/                    # Phase 01 deliverables
│   ├── architecture/                    # Phase 02 deliverables
│   ├── guides/                          # Platform, navigation, flavor, backend guides
│   └── testing/                         # Testing strategy & manual device QA checklist
├── AGENTS.md
├── README.md
├── CHANGELOG.md
├── CONTRIBUTING.md
├── SECURITY.md
├── LICENSE
├── analysis_options.yaml
└── pubspec.yaml
```

---

## 2. Phased Delivery Roadmap

### Phase 01 — Requirement Analysis *(Completed in this milestone)*
- Inspect existing repository and toolchain.
- Create `docs/requirements/brd.md`, `srs.md`, `user_stories.md`, `risks_and_assumptions.md`, and `implementation_plan.md`.
- Present findings (including pub.dev `fcm_config` name collision) and plan for user approval.

### Phase 02 — System Design
- Create `docs/architecture/system_design.md` covering:
  - Module & dependency graph
  - Detailed public API specification
  - Mermaid class & sequence diagrams (initialization, token refresh, topic subscription, foreground/background/terminated delivery, deferred navigation)
  - Verified platform compatibility matrix
  - Error handling & retry state machine
  - Security architecture & threat model
- Update `analysis_options.yaml` with strict lint rules.

### Phase 03 — Core Implementation
- Configure `pubspec.yaml` with verified stable versions of `firebase_core`, `firebase_messaging`, `flutter_local_notifications`, and `meta`.
- Implement enums, exceptions, models (`FcmNotificationMessage`, `NotificationPermissionResult`, `TopicBatchResult`, `RouteAllowlist`), config classes, validators, redactors, retry executor, and injectable platform/Firebase adapters.
- Implement `FirebaseInitializer`, `TokenService`, `TopicService`, `PermissionService`, and core `FCMConfig` initialization lifecycle (idempotent, concurrent-safe, failure recovery).
- Write unit tests for Phase 03 components and run `flutter analyze` + `flutter test`.

### Phase 04 — Notification Implementation
- Implement `LocalNotificationService` (channels, show, cancel, cancelAll, tap callbacks, platform settings).
- Implement `ForegroundMessageHandler` (with duplicate presentation protection).
- Implement `BackgroundMessageHandler` utilities (`@pragma('vm:entry-point')` support, isolate-safe Firebase init).
- Implement terminated-state handling (`getInitialMessage` + local launch details) and `NotificationNavigationCoordinator` (route extraction, allowlist validation, readiness queue, duplicate open protection).
- Wire full lifecycle into `FCMConfig` facade and write unit tests for all lifecycle paths.

### Phase 05 — Advanced Integration
- Implement `FlavorConfigAdapter` & environment presets (dev/staging/prod/custom).
- Implement `InMemoryTopicSubscriptionStore`, `TopicBackendAdapter` integration for Web/custom servers, and `TokenSyncAdapter` login/logout workflows.
- Implement `DefaultFcmLogger` with automatic token & sensitive field redaction.
- Refine `RetryPolicy` and verify non-retry behavior on permanent errors.
- Expand unit tests to cover all advanced integration scenarios and edge cases.

### Phase 06 — Example Application
- Create a complete Material 3 example application under `example/` demonstrating:
  - Firebase initialization with dev/prod configuration switching (using safe placeholder config, no real credentials)
  - Permission status & explicit request flow
  - FCM token retrieval, copy/display, deletion, and refresh event log
  - Single, batch, default, and custom topic subscriptions with desired vs. confirmed status
  - Foreground & local notifications with multiple channels
  - Background handler setup
  - Notification tap navigation & allowlist demo
  - Notification history & error handling UI
- Add platform configuration templates and setup instructions (`example/README.md`, `docs/guides/`).

### Phase 07 — Quality Assurance
- Achieve comprehensive unit test coverage across all required test categories (config, init, concurrency, recovery, topics, tokens, payloads, permissions, routing, errors, platform compatibility, cleanup, deduplication).
- Document integration/real-device test guide in `docs/testing/`.
- Perform full security review against Section 15 requirements.
- Run validation suite: `flutter pub get`, `dart format --output=none --set-exit-if-changed .`, `flutter analyze`, `flutter test --coverage`, and example app analysis/tests.

### Phase 08 — Documentation & Release Preparation
- Write comprehensive `README.md` (with Mermaid diagrams, platform setup guides, API reference, navigation & flavor examples, backend guide, security, troubleshooting, FAQ).
- Write `AGENTS.md`, `CONTRIBUTING.md`, `SECURITY.md`, `CHANGELOG.md`, `LICENSE` (MIT unless specified otherwise), and `.github/skills/fcm-config-development/SKILL.md`.
- Configure `.github/workflows/ci.yml` and `.github/workflows/publish.yml` (using pub.dev automated publishing / OIDC trusted publishing, no hardcoded tokens).
- Finalize `pubspec.yaml` metadata and run `dart pub publish --dry-run` (without publishing).

---

## 3. Validation Strategy

After each implementation phase and at final sign-off:
```bash
flutter pub get
dart format --output=none --set-exit-if-changed .
flutter analyze
flutter test --coverage
dart pub publish --dry-run
```
*(Executed using the workspace's configured Flutter SDK; any command blocked by environment constraints will be reported transparently.)*
