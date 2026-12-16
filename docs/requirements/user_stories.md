# User Stories & Acceptance Criteria — `fcm_config`

**Version:** 1.0  
**Date:** 2026-12-16  
**Status:** Draft — Pending Approval

---

## Epic 1: Package Setup & Safe Firebase Initialization

### US-01: Initialize FCM Config in a Flutter App
**As a** Flutter application developer,  
**I want to** initialize Firebase and notification services with a single `FCMConfig.instance.initialize(...)` call,  
**So that** I avoid duplicating initialization boilerplate across apps.

**Acceptance Criteria:**
- Calling `initialize()` with valid `FirebaseOptions` and `NotificationConfig` initializes Firebase, sets up local notifications, attaches message listeners, and transitions state to `initialized`.
- If the default Firebase app is already initialized by the host app, `initialize()` reuses it without throwing a duplicate-app error.
- Calling `initialize()` multiple times sequentially returns immediately without re-attaching duplicate listeners.
- Calling `initialize()` concurrently from multiple call sites executes initialization once and resolves all callers with the same outcome.
- If initialization fails (e.g., network/Firebase error), state transitions to `failed` and a subsequent `initialize()` call retries cleanly and succeeds when the error is resolved.
- Invalid configuration (e.g., invalid default topic name or negative retry count) fails fast with a validation error before making SDK calls.

---

## Epic 2: Device Token Lifecycle & Backend Synchronization

### US-02: Retrieve, Refresh, and Synchronize FCM Tokens
**As a** Flutter developer integrating with a custom backend,  
**I want to** retrieve device tokens, listen for refreshes, and plug in a `TokenSyncAdapter`,  
**So that** my backend always has the current device token without hardcoding a backend SDK in the package.

**Acceptance Criteria:**
- `tokens.getToken()` returns the current FCM token (passing `vapidKey` on Web).
- On iOS and macOS, `tokens.getToken()` handles APNs token readiness before fetching the FCM token and surfaces clear errors if APNs is unavailable.
- When `onTokenRefresh` fires, the new token is emitted on `tokens.onTokenRefresh`, synced to the `TokenSyncAdapter`, and triggers desired topic resynchronization if configured.
- Calling `onUserLogin(userId)` syncs the current token with user context; calling `onUserLogout(deleteToken: true)` notifies the backend adapter to detach the token and deletes the local FCM token.
- No log output or exception message contains the unredacted FCM or APNs token.

---

## Epic 3: Topic Management

### US-03: Manage Single and Batch Topic Subscriptions
**As a** Flutter developer,  
**I want to** subscribe/unsubscribe single or multiple topics with environment prefixes, validation, and partial-failure reporting,  
**So that** users receive targeted broadcast notifications safely across dev/staging/prod.

**Acceptance Criteria:**
- Validating a topic name rejects invalid characters or empty strings with `FcmInvalidTopicException`.
- Configured `topicPrefix` and/or environment prefix are applied consistently across subscribe, unsubscribe, and default topics.
- `subscribeAll` and `unsubscribeAll` process all topics and return a `TopicBatchResult` detailing both succeeded and failed topics (with per-topic errors) rather than failing silently or halting mid-batch.
- Locally desired topics are persisted via `TopicSubscriptionStore` (when provided) and clearly distinguished from server-confirmed topics.
- Transient topic failures are retried according to `RetryPolicy`; permanent failures (`FcmInvalidTopicException`, `FcmUnsupportedPlatformException`) are not retried.
- On Web (where native `subscribeToTopic` is unsupported), the package uses `TopicBackendAdapter` if supplied, or throws `FcmUnsupportedPlatformException` if not supplied.

---

## Epic 4: Push Notification Lifecycle & Local Notifications

### US-04: Handle Foreground, Background, and Terminated Push Messages
**As an** app user,  
**I want** notifications to display reliably in foreground, background, and terminated states without duplicates,  
**So that** I never miss important updates or see duplicate alerts.

**Acceptance Criteria:**
- In foreground, incoming FCM messages are parsed into `FcmNotificationMessage`, emitted on `onMessage`, and optionally displayed as local notifications based on configuration.
- Duplicate foreground presentations for the same message ID are prevented.
- Background isolate handler registration supports top-level `@pragma('vm:entry-point')` functions and safely initializes Firebase when needed without accessing UI or navigation.
- Launching from a terminated state via a notification tap captures the initial message, queues it until navigation is marked ready, and delivers it exactly once to `onNotificationOpened` / `NotificationNavigator`.

### US-05: Configure Multiple Android Notification Channels & Local Alerts
**As a** Flutter developer,  
**I want to** define multiple Android notification channels with custom importance, sound, and vibration,  
**So that** different notification categories (e.g., orders, promotions, alerts) behave appropriately.

**Acceptance Criteria:**
- All configured `NotificationChannelConfig` channels are registered on Android during initialization.
- Local notifications use the channel specified by the message payload or fall back to the configured default channel.
- Developers can show local notifications manually, cancel a specific notification by ID, or cancel all notifications.

---

## Epic 5: Permissions

### US-06: Request Notification Permissions Explicitly
**As a** privacy-conscious app developer,  
**I want** notification permissions to be requested only when my app explicitly prompts the user (unless opted in via config),  
**So that** I can present a contextual primer screen and maximize opt-in rates.

**Acceptance Criteria:**
- With default configuration (`requestPermission: false`), `initialize()` does NOT trigger the OS permission dialog.
- `permissions.getStatus()` returns current permission status mapped cleanly to `authorized`, `denied`, `provisional`, `undetermined`, or `unsupported`.
- `permissions.requestPermission()` invokes the appropriate platform permission prompt (Android 13+, iOS, macOS, Web) and returns a strongly typed `NotificationPermissionResult`.

---

## Epic 6: Secure Payload Parsing & Framework-Independent Navigation

### US-07: Navigate Safely from Notification Taps
**As a** security-minded Flutter developer using GoRouter (or Navigator / AutoRoute / GetX),  
**I want** notification taps to validate target routes against an allowlist and wait until my router is ready,  
**So that** untrusted push payloads cannot trigger arbitrary routes or crash during startup.

**Acceptance Criteria:**
- `FcmNotificationMessage.fromRemoteMessage` and `fromJson` parse valid payloads into strongly typed models and safely handle nulls, unknown types, and malformed data.
- Routes not matching the configured `RouteAllowlist` are rejected and logged (as a warning) without invoking navigation.
- Tapping a notification while the app is cold-starting buffers the navigation intent until `navigation.markReady()` is called, then executes once.
- Receiving duplicate tap events for the same `messageId` triggers navigation only once.

---

## Epic 7: Developer Experience, Example App & Quality Assurance

### US-08: Explore & Validate Package Features via Example App & Docs
**As a** developer evaluating or adopting `fcm_config`,  
**I want** a complete Material 3 example app and clear documentation with diagrams and setup guides,  
**So that** I can understand, configure, and troubleshoot notifications on Android, iOS, macOS, and Web quickly.

**Acceptance Criteria:**
- Example app demonstrates initialization, permissions, token retrieval/refresh, single/multi/custom topics, foreground/local notifications, notification history, multiple channels, environment switching, navigation, and error handling without committing real Firebase credentials.
- `README.md` includes Mermaid diagrams (delivery flow, initialization, token refresh, topic subscription), platform setup guides, security guidance, and runnable API examples matching the actual code.
- `dart format`, `flutter analyze`, `flutter test --coverage`, and `dart pub publish --dry-run` pass cleanly.
