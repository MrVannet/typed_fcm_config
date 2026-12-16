# Platform Setup & Backend Integration Guide

## 1. Android Setup

1. Add `google-services.json` per flavor in your consuming app (e.g. `android/app/src/dev/google-services.json` and `android/app/src/prod/google-services.json`).
2. Enable core library desugaring in `android/app/build.gradle.kts` (required by `flutter_local_notifications`):
   ```kotlin
   android {
     compileOptions {
       isCoreLibraryDesugaringEnabled = true
     }
   }
   dependencies {
     coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
   }
   ```
3. Add `POST_NOTIFICATIONS` permission and default FCM channel metadata in `android/app/src/main/AndroidManifest.xml` (see `example/android/AndroidManifest.sample.xml`).
4. Ensure your custom small icon resource (e.g. `@drawable/ic_stat_notify` or `@mipmap/ic_launcher`) exists and matches `NotificationConfig.defaultAndroidIcon`.

## 2. iOS & macOS Setup

1. Add `GoogleService-Info.plist` to Xcode (`Runner`).
2. In Xcode **Signing & Capabilities**, add:
   - **Push Notifications**
   - **Background Modes** → check **Remote notifications** (iOS)
3. On macOS, ensure `DebugProfile.entitlements` and `Release.entitlements` include `com.apple.security.network.client` and `aps-environment`.
4. Upload your Apple Push Notification Authentication Key (`.p8`) to **Firebase Console → Project Settings → Cloud Messaging**.
5. Set `UNUserNotificationCenter.current().delegate = self` in `AppDelegate.swift` (see `example/ios/AppDelegate.sample.swift`).
6. Test push delivery on a **physical device** (simulators and free Apple Developer accounts cannot reliably issue APNs tokens).

## 3. Web Setup

1. Create `web/firebase-messaging-sw.js` with your Firebase Web client config (see `example/web/firebase-messaging-sw.js`).
2. Generate a **Web Push certificate (VAPID public key)** in Firebase Console → Cloud Messaging → Web configuration and pass it to `NotificationConfig.webVapidKey`.
3. Serve over **HTTPS** or `localhost`.
4. Because Firebase Messaging JS SDK does not support client-side `subscribeToTopic`, provide a `TopicBackendAdapter` to manage Web topics through your backend server.

## 4. Trusted Backend Integration (Firebase Admin SDK)

Never send FCM HTTP v1 requests directly from Flutter clients. Instead:

1. **Sync Tokens via `TokenSyncAdapter`:**
   - `POST /api/devices/fcm-token` on login and token refresh.
   - `DELETE /api/devices/fcm-token` on logout.
2. **Manage Web Topics via `TopicBackendAdapter`:**
   - `POST /api/notifications/topics/subscribe` → backend calls `admin.messaging().subscribeToTopic([token], topic)`.
   - `POST /api/notifications/topics/unsubscribe` → backend calls `admin.messaging().unsubscribeFromTopic([token], topic)`.
3. **Send Messages via Firebase Admin SDK (Node.js example):**
   ```js
   await admin.messaging().send({
     token: userDeviceToken,
     notification: {
       title: "Order Shipped",
       body: "Your order #42 is on its way.",
     },
     data: {
       type: "order",
       route: "/orders/42",
       channelId: "orders_channel",
       orderId: "42",
     },
   });
   ```
   Never include sensitive PII, passwords, or OTPs in push payloads, and never use topics for private user-authorized messages.
