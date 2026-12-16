# Business Requirements Document (BRD) — `fcm_config`

**Version:** 1.0  
**Date:** 2026-12-16  
**Status:** Draft — Pending Approval

---

## 1. Executive Summary

`fcm_config` is a reusable, production-ready Flutter package designed to standardize and simplify Firebase Cloud Messaging (FCM), push notification lifecycle management, device token synchronization, topic subscriptions, local notification presentation, permission management, and notification-driven navigation across multiple Flutter applications.

Consuming applications frequently reimplement repetitive boilerplate for Firebase initialization, APNs readiness, foreground local notification display, background isolate setup, terminated-state deep linking, topic batch operations, and token redaction. `fcm_config` encapsulates these cross-cutting concerns behind a clean, strongly typed, dependency-injected public API while keeping Firebase credentials, native app identifiers, and backend messaging logic cleanly separated in the consuming application.

---

## 2. Business Objectives

1. **Eliminate Repetitive Boilerplate:** Reduce FCM and local notification integration effort across multiple Flutter applications to a single declarative initialization call and well-typed service interfaces.
2. **Standardize Reliability & Safety:** Guarantee idempotent and concurrency-safe Firebase initialization, duplicate notification prevention, deferred terminated-state navigation, and structured error handling with transient retry support.
3. **Enforce Security by Default:** Prevent credential leakage, redact FCM tokens and sensitive payload fields in logs, treat incoming payloads as untrusted input, validate topic names and navigation routes against allowlists, and clearly separate authorization from topic subscriptions.
4. **Support Multi-Environment Delivery:** Enable seamless configuration across `development`, `staging`, `production`, and custom environments, including optional integration with external flavor configuration packages (such as `flavor_config`).
5. **Maintain Low Coupling & High Testability:** Avoid framework lock-in (navigation, state management, backend HTTP client, persistence) by exposing lightweight interfaces and adapters, enabling 100% deterministic unit testing without live Firebase dependencies.
6. **Ensure Multi-Platform Transparency:** Support Android, iOS, Web, and macOS (where verified by underlying SDKs) with explicit, honest unsupported-platform behavior and a clear compatibility matrix.

---

## 3. Target Stakeholders & Users

| Stakeholder | Role / Needs |
| :--- | :--- |
| **Flutter Application Engineers** | Need a clean, predictable API to integrate push notifications, permissions, tokens, topics, and routing with minimal setup time. |
| **Backend Engineers** | Need reliable device token sync callbacks (login, refresh, logout), structured payload schemas, and optional server-side topic adapters (especially for Web). |
| **Security & Compliance Engineers** | Require strict token/PII redaction in logs, route allowlisting, no embedded service accounts, and documented security boundaries. |
| **QA & Release Engineers** | Need comprehensive automated unit tests, CI/CD checks, reproducible example app workflows, and clear device-testing checklists. |
| **Package Maintainers** | Need clean modular architecture, low dependency overhead, semantic versioning, and automated pub.dev dry-run/publishing workflows. |

---

## 4. Scope

### 4.1 In Scope

- Safe, idempotent, concurrency-protected Firebase initialization (with support for pre-initialized default Firebase apps and failure recovery).
- Strongly typed, extensible configuration (`NotificationConfig`, environment/flavor presets, retry policies, logging, local notification channels).
- FCM device token lifecycle management (`getToken`, `deleteToken`, `onTokenRefresh`, APNs token readiness on Apple platforms, Web VAPID key support, backend sync adapter, login/logout lifecycle hooks).
- Topic management (single and batch subscribe/unsubscribe, validation, custom prefixes, environment-scoped names, retry handling, optional persistence, desired vs. server-confirmed state distinction, optional backend adapter for unsupported client platforms like Web).
- Full push notification lifecycle support: foreground, background (top-level `@pragma('vm:entry-point')` support), and terminated states, with duplicate presentation and duplicate open-event protection.
- Local notification management via `flutter_local_notifications` (multiple Android notification channels, importance/priority, custom icons/sounds/vibration, tap callbacks, cancel by ID / cancel all, configurable foreground presentation).
- Notification permission management across Android 13+, iOS, macOS, and Web (explicit opt-in by default; never auto-request unless configured).
- Strongly typed notification payload models with safe JSON / `RemoteMessage` parsing and malformed payload handling.
- Framework-independent notification navigation interface with route allowlist validation, readiness deferral, and examples for Flutter `Navigator`, `GoRouter`, `AutoRoute`, and `GetX`.
- Structured exceptions, error models, configurable retry policy for transient failures, and redacting logger interface.
- Production-quality Material 3 example application, comprehensive unit test suite, full documentation (`README.md`, `docs/`, `AGENTS.md`, `CONTRIBUTING.md`, `SECURITY.md`, `CHANGELOG.md`), and GitHub Actions CI/CD pipelines.

### 4.2 Out of Scope

- Sending FCM push messages directly from Flutter clients using Firebase Admin SDK or FCM HTTP v1 APIs (must be performed by trusted backend servers).
- Bundling or committing real Firebase project configuration files (`google-services.json`, `GoogleService-Info.plist`, service account keys).
- Dynamically mutating native Android `applicationId` or iOS/macOS `CFBundleIdentifier` at runtime (must be configured in the consuming app's native build flavors).
- Taking hard package dependencies on navigation libraries (`go_router`, `auto_route`, `get`), state management libraries, HTTP clients, or local storage packages (`shared_preferences`, `hive`, etc.).
- Providing a specific backend server implementation (only backend adapter interfaces and documentation/examples are provided).
- Claiming support for Windows or Linux push delivery where `firebase_messaging` does not provide official support.

---

## 5. Business Constraints & Critical Findings

1. **pub.dev Package Name Availability (Critical Finding):**
   - A package named `fcm_config` (latest version `3.6.5`) **already exists on pub.dev** under a different author.
   - **Impact:** Publishing directly to public `pub.dev` under the name `fcm_config` is blocked unless the user owns that pub.dev package or chooses an alternative package name (e.g., `flutter_fcm_config`, `<org>_fcm_config`) or distributes privately (git dependency / private pub server).
   - **Action Required:** User decision needed before Phase 08 / publishing (see `risks_and_assumptions.md`).
2. **SDK Compatibility:**
   - Existing `pubspec.yaml` specifies `sdk: ^3.13.4` and `.dart_tool/package_config.json` indicates Flutter `3.47.5` / Dart `3.13.4`.
   - Core dependencies (`firebase_core`, `firebase_messaging`, `flutter_local_notifications`) must be verified against this toolchain and kept compatible with broad stable Dart/Flutter constraints where practical.
3. **No Real-Device/Live Firebase Verification in Automated CI:**
   - Unit tests must use dependency injection and fake implementations. Real push delivery on physical iOS/Android/macOS/Web devices must be explicitly tracked as manual/environment-dependent integration verification and never fabricated.

---

## 6. Success Criteria

- Consuming apps can initialize and handle foreground, background, and terminated notifications with minimal configuration.
- Zero analyzer warnings/errors, clean `dart format`, passing unit tests with high coverage, and passing `dart pub publish --dry-run` (noting name reservation if unchanged).
- All README and example code snippets compile and match the actual implemented public API.
- Security audit confirms zero hardcoded credentials, automatic token/PII redaction in logs, route allowlisting, and topic validation.
