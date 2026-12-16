# System Design Document — `fcm_config`

**Version:** 1.0  
**Date:** 2026-12-16  
**Status:** Approved for Implementation

---

## 1. Architectural Overview

`fcm_config` uses a **Layered Facade + Injectable Adapter Architecture** adhering to SOLID principles:

- **Public Facade (`FCMConfig`)**: Exposes a concise, discoverable API (`FCMConfig.instance` singleton plus a DI-friendly `FCMConfig(...)` constructor) coordinating initialization, lifecycle streams, and sub-services.
- **Focused Domain Services**:
  - `TokenService`: Device token retrieval, deletion, refresh streams, Apple APNs readiness, Web VAPID keys, and backend token sync (including login/logout lifecycle).
  - `TopicService`: Single & batch subscribe/unsubscribe, topic validation, prefix/environment scoping, desired vs. confirmed state tracking, optional persistence (`TopicSubscriptionStore`), and Web/custom backend fallback (`TopicBackendAdapter`).
  - `PermissionService`: Explicit notification permission requests and status mapping across Android 13+, iOS, macOS, and Web.
  - `LocalNotificationService`: Initialization of `flutter_local_notifications`, multiple Android notification channels, display/cancel operations, and tap response routing.
- **Lifecycle Handlers & Coordinators**:
  - `ForegroundMessageHandler`: Parses foreground `RemoteMessage`, enforces duplicate presentation prevention, runs custom hooks, and delegates optional local notification presentation.
  - `BackgroundMessageHandler`: Top-level `@pragma('vm:entry-point')` registration and isolate-safe Firebase initialization helpers without touching UI/navigation.
  - `NotificationNavigationCoordinator`: Route extraction, `RouteAllowlist` enforcement, cold-start readiness buffering (`markReady()`), and bounded duplicate-open deduplication.
- **Thin Platform & SDK Adapters**:
  - `FirebaseCoreAdapter`, `FirebaseMessagingAdapter`, `LocalNotificationAdapter`, and `PlatformInfo`.
  - Isolate all third-party plugin static calls so 100% of package business logic can be unit-tested deterministically using fake implementations.
- **Cross-Cutting Utilities**:
  - `FcmLogger` + `DefaultFcmLogger` + `LogRedactor` (token & sensitive field redaction).
  - `RetryPolicy` + `RetryExecutor` (exponential backoff for transient errors only).
  - `DeduplicationCache` (bounded FIFO/set cache preventing memory leaks).
  - `TopicValidator` (FCM topic regex & length validation).

---

## 2. Package Architecture Diagram

```mermaid
flowchart TD
    App["Consuming Flutter App"] --> Facade["FCMConfig (Facade)"]

    Facade --> Init["FirebaseInitializer"]
    Facade --> Tokens["TokenService"]
    Facade --> Topics["TopicService"]
    Facade --> Perms["PermissionService"]
    Facade --> Local["LocalNotificationService"]
    Facade --> Fg["ForegroundMessageHandler"]
    Facade --> Nav["NotificationNavigationCoordinator"]

    Tokens --> Retry["RetryExecutor"]
    Topics --> Retry
    Topics --> Validator["TopicValidator"]
    Topics --> Store["TopicSubscriptionStore (Interface)"]
    Topics --> TopicBackend["TopicBackendAdapter (Interface)"]
    Tokens --> TokenSync["TokenSyncAdapter (Interface)"]
    Nav --> Allowlist["RouteAllowlist"]
    Nav --> Navigator["NotificationNavigator (Interface)"]
    Nav --> Dedup["DeduplicationCache"]
    Fg --> Dedup
    Fg --> Local

    Init --> CoreAdapter["FirebaseCoreAdapter"]
    Tokens --> MsgAdapter["FirebaseMessagingAdapter"]
    Topics --> MsgAdapter
    Perms --> MsgAdapter
    Perms --> LocalAdapter["LocalNotificationAdapter"]
    Local --> LocalAdapter
    Fg --> MsgAdapter

    CoreAdapter --> FirebaseCore["firebase_core"]
    MsgAdapter --> FirebaseMessaging["firebase_messaging"]
    LocalAdapter --> FLN["flutter_local_notifications"]

    Facade --> Logger["FcmLogger / LogRedactor"]
```

---

## 3. Class Diagram

```mermaid
classDiagram
    class FCMConfig {
        +static FCMConfig instance
        +InitializationState state
        +bool isInitialized
        +TokenService tokens
        +TopicService topics
        +PermissionService permissions
        +LocalNotificationService localNotifications
        +NotificationNavigationCoordinator navigation
        +Stream~FcmNotificationMessage~ onMessage
        +Stream~FcmNotificationMessage~ onNotificationOpened
        +Future~void~ initialize(options, config, ...)
        +Future~void~ onUserLogin(userId, metadata)
        +Future~void~ onUserLogout(deleteToken, clearTopicSubscriptions)
        +Future~void~ dispose()
    }

    class NotificationConfig {
        +NotificationEnvironment environment
        +List~String~ defaultTopics
        +String? topicPrefix
        +bool prefixTopicsWithEnvironment
        +bool enableLogging
        +LogLevel minLogLevel
        +bool requestPermission
        +String? webVapidKey
        +String defaultAndroidIcon
        +List~NotificationChannelConfig~ channels
        +ForegroundPresentationConfig foregroundPresentation
        +RetryPolicy retryPolicy
        +Duration apnsTokenTimeout
        +RouteAllowlist? routeAllowlist
        +void validate()
    }

    class FcmNotificationMessage {
        +int id
        +String? messageId
        +String? title
        +String? body
        +String? imageUrl
        +NotificationType type
        +String? route
        +String? action
        +String? channelId
        +Map~String, dynamic~ data
        +DateTime? sentTime
        +NotificationSource source
        +Map~String, dynamic~ toJson()
        +static FcmNotificationMessage fromJson(json)
        +static FcmNotificationMessage fromRemoteMessage(message)
    }

    class TokenService {
        +Stream~String~ onTokenRefresh
        +Future~String~ getToken()
        +Future~String?~ getApnsToken()
        +Future~void~ deleteToken()
        +Future~void~ syncCurrentToken(userId, metadata)
    }

    class TopicService {
        +Set~String~ desiredTopics
        +Set~String~ confirmedTopics
        +Future~String~ subscribe(topic)
        +Future~String~ unsubscribe(topic)
        +Future~TopicBatchResult~ subscribeAll(topics)
        +Future~TopicBatchResult~ unsubscribeAll(topics)
        +Future~TopicBatchResult~ syncDesiredTopics()
        +String resolveTopicName(topic)
    }

    class PermissionService {
        +Future~NotificationPermissionResult~ getStatus()
        +Future~NotificationPermissionResult~ requestPermission(options)
    }

    class LocalNotificationService {
        +Future~void~ initialize(channels)
        +Future~void~ show(message, channelId)
        +Future~void~ cancel(id)
        +Future~void~ cancelAll()
    }

    class NotificationNavigationCoordinator {
        +bool isReady
        +void markReady()
        +void markNotReady()
        +Future~bool~ handleMessage(message)
        +String? resolveRoute(message)
    }

    FCMConfig --> NotificationConfig
    FCMConfig --> TokenService
    FCMConfig --> TopicService
    FCMConfig --> PermissionService
    FCMConfig --> LocalNotificationService
    FCMConfig --> NotificationNavigationCoordinator
    FCMConfig ..> FcmNotificationMessage
```

---

## 4. Core Sequence Diagrams

### 4.1 Safe, Concurrent-Protected Initialization

```mermaid
sequenceDiagram
    participant Caller1 as Caller A
    participant Caller2 as Caller B
    participant Facade as FCMConfig
    participant Init as FirebaseInitializer
    participant Local as LocalNotificationService
    participant Perms as PermissionService
    participant Topics as TopicService

    Caller1->>Facade: initialize(options, config)
    Facade->>Facade: Validate config (fail fast if invalid)
    Facade->>Facade: Set state = initializing, store in-flight Future
    Caller2->>Facade: initialize(options, config)
    Facade-->>Caller2: Await same in-flight Future
    Facade->>Init: ensureInitialized(options)
    alt Default app already exists
        Init-->>Facade: Reuse existing FirebaseApp
    else Not initialized
        Init->>Init: Firebase.initializeApp(options)
    end
    Facade->>Local: initialize(channels, tapCallback)
    opt config.requestPermission == true
        Facade->>Perms: requestPermission()
    end
    Facade->>Facade: Attach onMessage, onMessageOpenedApp, onTokenRefresh
    Facade->>Facade: Check getInitialMessage & local launch details
    opt defaultTopics configured
        Facade->>Topics: restore & subscribe defaultTopics
    end
    Facade->>Facade: Set state = initialized
    Facade-->>Caller1: Complete
    Facade-->>Caller2: Complete
```

### 4.2 Token Retrieval, Refresh & Backend Sync

```mermaid
sequenceDiagram
    participant App as App / Auth Flow
    participant Tokens as TokenService
    participant Messaging as FirebaseMessagingAdapter
    participant Sync as TokenSyncAdapter
    participant Topics as TopicService

    App->>Tokens: getToken()
    opt Platform is iOS or macOS
        Tokens->>Messaging: getAPNSToken() (with timeout/backoff)
        Messaging-->>Tokens: apnsToken
    end
    Tokens->>Messaging: getToken(vapidKey: webVapidKey)
    Messaging-->>Tokens: fcmToken
    Tokens-->>App: fcmToken

    Messaging-->>Tokens: onTokenRefresh(newToken)
    Tokens->>Sync: onTokenRefresh(newToken)
    opt autoSyncTopicsOnTokenRefresh
        Tokens->>Topics: syncDesiredTopics()
    end
```

### 4.3 Topic Subscription & Desired vs. Confirmed Reconciliation

```mermaid
sequenceDiagram
    participant App as Consuming App
    participant Topics as TopicService
    participant Validator as TopicValidator
    participant Store as TopicSubscriptionStore
    participant Messaging as FirebaseMessagingAdapter
    participant Backend as TopicBackendAdapter

    App->>Topics: subscribe('news')
    Topics->>Topics: resolveTopicName('news') -> 'prod_news'
    Topics->>Validator: validate('prod_news')
    Topics->>Store: saveDesiredTopics({...desired, 'prod_news'})
    alt Native client topic support (Android/iOS/macOS)
        Topics->>Messaging: subscribeToTopic('prod_news') (with RetryExecutor)
        Messaging-->>Topics: OK
    else Web platform
        alt TopicBackendAdapter provided
            Topics->>Backend: subscribe(token, 'prod_news')
            Backend-->>Topics: OK
        else No adapter
            Topics-->>App: throw FcmUnsupportedPlatformException
        end
    end
    Topics->>Topics: Add 'prod_news' to confirmedTopics
    Topics-->>App: Return 'prod_news'
```

### 4.4 Notification Lifecycle & Deferred Navigation

```mermaid
sequenceDiagram
    participant FCM as FCM / OS
    participant Facade as FCMConfig
    participant Fg as ForegroundMessageHandler
    participant Local as LocalNotificationService
    participant Nav as NotificationNavigationCoordinator
    participant Router as App Router (GoRouter/Navigator/etc.)

    Note over FCM,Router: Foreground Delivery
    FCM->>Facade: onMessage(RemoteMessage)
    Facade->>Fg: handle(RemoteMessage)
    Fg->>Fg: Parse FcmNotificationMessage & check DeduplicationCache
    Fg-->>Facade: Emit on onMessage stream
    opt shouldDisplayInForeground
        Fg->>Local: show(message)
    end

    Note over FCM,Router: Terminated / Background Tap
    FCM->>Facade: getInitialMessage() / onMessageOpenedApp / local tap
    Facade->>Nav: handleMessage(message)
    Nav->>Nav: Deduplicate messageId
    Nav->>Nav: Extract & validate route against RouteAllowlist
    alt App navigation not ready yet
        Nav->>Nav: Queue pending notification
        Router->>Nav: markReady()
        Nav->>Router: navigate(route, message)
    else Navigation ready
        Nav->>Router: navigate(route, message)
    end
```

---

## 5. Error Handling & Retry Design

### 5.1 Exception Hierarchy
All package errors extend `sealed class FcmConfigException implements Exception`:
- Properties: `String code`, `String message`, `Object? cause`, `StackTrace? stackTrace`, `bool isRetryable`.
- `toString()` automatically passes `message` and `cause` through `LogRedactor` so sensitive tokens are never leaked in crash logs.

| Exception Class | Default `isRetryable` | When Thrown |
| :--- | :---: | :--- |
| `FcmInitializationException` | Configurable (false for invalid config; true for transient SDK failure) | Firebase initialization or config validation fails. |
| `FcmNotInitializedException` | `false` | Service method invoked before `FCMConfig.initialize()` succeeds. |
| `FcmTokenException` | `true` (unless APNs permanently unconfigured/unsupported) | Token retrieval, deletion, or sync fails, or token is null/unavailable. |
| `FcmTopicException` | `true` | Network/SDK error subscribing or unsubscribing from a topic. |
| `FcmInvalidTopicException` | `false` | Topic name violates FCM regex `^[a-zA-Z0-9-_.~%]{1,900}$` or is empty. |
| `FcmPermissionException` | `false` | Permission request or lookup fails unexpectedly. |
| `FcmLocalNotificationException` | `false` | Local notification initialization, channel creation, show, or cancel fails. |
| `FcmUnsupportedPlatformException` | `false` | Operation is unsupported on current platform (e.g., Windows/Linux or Web topics without backend adapter). |
| `FcmPayloadException` | `false` | Strict JSON deserialization encounters malformed payload structure. |
| `FcmNavigationException` | `false` | Route rejected by allowlist or navigator callback throws. |

### 5.2 Retry Policy
- `RetryPolicy(maxAttempts: 3, initialDelay: Duration(milliseconds: 300), backoffMultiplier: 2.0, maxDelay: Duration(seconds: 10))`.
- Only retries errors where `isRetryable == true` (or matching a custom `shouldRetry` predicate).
- Never retries permanent errors: `FcmInvalidTopicException`, `FcmNotInitializedException`, `FcmUnsupportedPlatformException`, `FcmPayloadException`, `FcmNavigationException`, or config validation errors.

---

## 6. Security Architecture

1. **Zero Embedded Credentials:** No service accounts, private keys, or Firebase HTTP v1 sender utilities exist anywhere in the package or example app.
2. **Untrusted Input Boundary:** Every field parsed from `RemoteMessage` or local notification payload JSON is treated as untrusted input:
   - Strict type coercion and safe null fallbacks in `FcmNotificationMessage`.
   - `RouteAllowlist` denies unmatched routes, JavaScript/file/arbitrary schemes, and path traversal patterns (`..`) before invoking `NotificationNavigator`.
3. **Log & Exception Redaction:**
   - Verbose logging disabled by default (`enableLogging: false`).
   - `LogRedactor` masks FCM registration tokens, APNs hex tokens, Bearer tokens, and configurable sensitive map keys (`token`, `apnsToken`, `authorization`, `password`, `secret`, `otp`, `pin`, `email`, `phone`, `ssn`, `creditCard`, `apiKey`).
4. **Logout Hygiene:**
   - `FCMConfig.onUserLogout(deleteToken: true, clearTopicSubscriptions: true)` unregisters the token from the backend adapter first, deletes the FCM registration token, and clears user-specific desired subscriptions so subsequent users on the same device do not receive prior user notifications.
5. **Authorization Boundary:**
   - Documentation and APIs explicitly state that FCM topics are broadcast channels, **never** access-control lists. Private or user-authorized notifications must be targeted per-user via backend-verified device tokens.

---

## 7. Platform Compatibility Matrix

| Feature | Android | iOS | macOS | Web | Windows / Linux |
| :--- | :--- | :--- | :--- | :--- | :--- |
| Firebase Initialization | Supported | Supported | Supported | Supported | Unsupported (`FcmUnsupportedPlatformException`) |
| FCM Token Retrieval | Supported | Supported (APNs required) | Supported (APNs required) | Supported (VAPID key + Service Worker required) | Unsupported |
| Token Refresh | Supported | Supported | Supported | Supported | Unsupported |
| Client Topic Subscribe/Unsubscribe | Supported | Supported | Supported | Unsupported natively; **Supported via `TopicBackendAdapter`** | Unsupported |
| Foreground Messages | Supported | Supported | Supported | Supported | Unsupported |
| Background Handler | Top-level `@pragma('vm:entry-point')` | Top-level `@pragma('vm:entry-point')` | Top-level `@pragma('vm:entry-point')` | JS Service Worker (`firebase-messaging-sw.js`) | Unsupported |
| Terminated Launch | `getInitialMessage()` + local launch details | `getInitialMessage()` + local launch details | `getInitialMessage()` + local launch details | Service Worker notification click | Unsupported |
| Local Notifications | Full (channels, importance, priority, icon, sound, vibration) | Full (`UNUserNotificationCenter`) | Full (`UNUserNotificationCenter`, macOS 10.14+) | Immediate browser notifications only (no channels/scheduling) | Unsupported |
| Permissions | Android 13+ (`POST_NOTIFICATIONS`) | Apple permissions + provisional | Apple permissions + provisional | Browser Notification API | Unsupported |
