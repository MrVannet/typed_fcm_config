# Navigation, Deep Links & Flavor Integration Guide

`fcm_config` has **zero** runtime dependencies on navigation or flavor packages. Instead, it exposes lightweight interfaces so your application integrates cleanly with any router or flavor library.

---

## 1. Notification Navigation Integrations

Always configure a `RouteAllowlist` in `NotificationConfig` to block untrusted or malicious routes, and call `FCMConfig.instance.navigation.markReady()` once your widget tree and router are mounted.

### Flutter `Navigator`
```dart
final navigatorKey = GlobalKey<NavigatorState>();

class FlutterNavigatorAdapter implements NotificationNavigator {
  FlutterNavigatorAdapter(this.navigatorKey);
  final GlobalKey<NavigatorState> navigatorKey;

  @override
  Future<void> navigate(String route, FcmNotificationMessage message) async {
    unawaited(navigatorKey.currentState?.pushNamed(route, arguments: message));
  }
}
```

### `GoRouter`
```dart
class GoRouterNotificationAdapter implements NotificationNavigator {
  GoRouterNotificationAdapter(this.router);
  final GoRouter router;

  @override
  Future<void> navigate(String route, FcmNotificationMessage message) async {
    router.push(route, extra: message);
  }
}
```

### `AutoRoute`
```dart
class AutoRouteNotificationAdapter implements NotificationNavigator {
  AutoRouteNotificationAdapter(this.router);
  final AppRouter router;

  @override
  Future<void> navigate(String route, FcmNotificationMessage message) async {
    await router.pushNamed(route);
  }
}
```

### `GetX`
```dart
class GetXNotificationAdapter implements NotificationNavigator {
  @override
  Future<void> navigate(String route, FcmNotificationMessage message) async {
    await Get.toNamed<void>(route, arguments: message);
  }
}
```

### Authentication-Aware Navigation
```dart
class AuthAwareNotificationNavigator implements NotificationNavigator {
  AuthAwareNotificationNavigator({
    required this.isAuthenticated,
    required this.onNavigate,
    required this.onQueueAfterLogin,
  });

  final bool Function() isAuthenticated;
  final Future<void> Function(String route, FcmNotificationMessage message) onNavigate;
  final void Function(String route, FcmNotificationMessage message) onQueueAfterLogin;

  static const Set<String> _publicRoutes = {'/announcements', '/maintenance'};

  @override
  Future<void> navigate(String route, FcmNotificationMessage message) async {
    if (!isAuthenticated() && !_publicRoutes.contains(route)) {
      onQueueAfterLogin(route, message);
      await onNavigate('/login', message);
      return;
    }
    await onNavigate(route, message);
  }
}
```

---

## 2. Flavor & External `typed_flavor_config` Integration

Native Android `applicationId` and iOS/macOS bundle identifiers must be configured in your consuming app's native build flavors (Gradle `productFlavors` / Xcode Schemes & Configurations). `fcm_config` pairs cleanly with `typed_flavor_config` (or any flavor package) via `FcmFlavorProvider` — see [example/lib/config/app_fcm_config.dart](../../example/lib/config/app_fcm_config.dart) for a complete runnable 4-flavor (`dev`, `staging`, `uat`, `prod`) implementation:

```dart
import 'package:fcm_config/fcm_config.dart';
import 'package:typed_flavor_config/typed_flavor_config.dart';

class AppFlavorFcmProvider implements FcmFlavorProvider {
  const AppFlavorFcmProvider(this.flavorConfig);
  final FlavorConfig flavorConfig;

  @override
  FcmEnvironmentProfile resolveProfile() {
    final env = flavorConfig.flavor.name; // dev | staging | uat | prod
    return FcmEnvironmentProfile(
      environment: env,
      firebaseOptions: firebaseOptionsFor(env),
      expectedAndroidApplicationId: flavorConfig.applicationId,
      expectedIosBundleId: flavorConfig.applicationId,
      config: NotificationConfig(
        environment: env,
        topicPrefix: flavorConfig.variable('topicPrefix') ?? 'myapp',
        prefixTopicsWithEnvironment: true,
        enableLogging: flavorConfig.enableLogging,
        minLogLevel: flavorConfig.isProduction ? LogLevel.warning : LogLevel.debug,
      ),
    );
  }
}

final flavorConfig = await JsonLoader.load('config/uat.json');
FlavorConfig.initialize(flavorConfig);

await FCMConfig.instance.initializeFromFlavor(
  flavorProvider: AppFlavorFcmProvider(flavorConfig),
);
```
