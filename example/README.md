# `typed_fcm_config` Example Application

A complete Material 3 Flutter example demonstrating `typed_fcm_config` integrated with **`typed_flavor_config: ^1.0.2`** across **4 configured native flavors**.

## Configured Flavors & Application / Bundle IDs

| Flavor | JSON Config | Entrypoint | Android `applicationId` & iOS/macOS Bundle ID | `FlavorBanner` |
| :--- | :--- | :--- | :--- | :--- |
| `dev` | `config/dev.json` | `lib/main_dev.dart` | `com.fcmconfig.dev` | Shown (`DEV`) |
| `staging` | `config/staging.json` | `lib/main_staging.dart` | `com.fcmconfig.staging` | Shown (`STAGING`) |
| `uat` | `config/uat.json` | `lib/main_uat.dart` | `com.fcmconfig.uat` | Shown (`UAT`) |
| `prod` | `config/prod.json` | `lib/main_prod.dart` | `com.fcmconfig.mobile` | Hidden (`isProduction: true`) |

## Running by Flavor

By default, the example app starts in **live Firebase mode** (so killed-app, background, and foreground FCM push notifications work immediately on devices with local `google-services.json` / `GoogleService-Info.plist`). To run without Firebase credentials, pass `--dart-define=DEMO_MODE=true` (or toggle **Demo Mode** in the UI):

```bash
cd example
flutter pub get

# Option 1: Per-flavor Dart entrypoints (live Firebase mode)
flutter run --flavor dev     -t lib/main_dev.dart
flutter run --flavor staging -t lib/main_staging.dart
flutter run --flavor uat     -t lib/main_uat.dart
flutter run --flavor prod    -t lib/main_prod.dart

# Option 2: Run without Firebase credentials (Demo Mode)
flutter run --flavor dev -t lib/main_dev.dart --dart-define=DEMO_MODE=true
```

### Testing Killed-App (Terminated) Notification Navigation
1. Launch the app on a device, tap **Request Permission**, and copy the FCM token (or subscribe to a topic).
2. Force-close / swipe-kill the app.
3. Send a push notification from Firebase Console → **Messaging** with custom data `route` = `/details/order-42` (or omit `route` to test the safe `/details/<messageId>` fallback).
4. Tap the notification — the app cold-starts and automatically opens `NotificationDetailScreen`.

## How `typed_flavor_config` Connects to `typed_fcm_config`

- `lib/config/app_fcm_config.dart` implements `AppFlavorFcmProvider implements FcmFlavorProvider`, translating `FlavorConfig` (`flavor.name`, `applicationId`, `baseUrl`, `enableLogging`, `isProduction`, `features`, `variables`) into an `FcmEnvironmentProfile`.
- `FCMConfig.initializeFromFlavor(flavorProvider: ...)` initializes FCM using that profile while keeping the core `typed_fcm_config` package free of external flavor dependencies.
- `FlavorBanner` wraps the dashboard and automatically hides when `FlavorConfig.isProduction == true`.

## Connecting to Real Firebase Projects

1. Run FlutterFire CLI per flavor to generate flavor-specific options files (never commit service accounts or private keys):
   ```bash
   flutterfire configure --out=lib/firebase_options_dev.dart     --android-package-name=com.fcmconfig.dev     --ios-bundle-id=com.fcmconfig.dev
   flutterfire configure --out=lib/firebase_options_staging.dart --android-package-name=com.fcmconfig.staging --ios-bundle-id=com.fcmconfig.staging
   flutterfire configure --out=lib/firebase_options_uat.dart     --android-package-name=com.fcmconfig.uat     --ios-bundle-id=com.fcmconfig.uat
   flutterfire configure --out=lib/firebase_options_prod.dart    --android-package-name=com.fcmconfig.mobile  --ios-bundle-id=com.fcmconfig.mobile
   ```
2. Place each Android flavor's `google-services.json` in `android/app/src/{dev,staging,uat,prod}/google-services.json`.
3. Add each iOS flavor's `GoogleService-Info.plist` per Xcode scheme and enable **Push Notifications** + **Background Modes -> Remote notifications**.
4. For Web, update `web/firebase-messaging-sw.js` and supply `NotificationConfig.webVapidKey`.
5. Toggle **Demo Mode** off in the app UI to test live Firebase push delivery on physical hardware.
