import '../models/fcm_notification_message.dart';

/// Framework-independent navigation adapter for notification tap handling.
///
/// Implement this interface to connect `fcm_config` with Flutter `Navigator`,
/// `GoRouter`, `AutoRoute`, `GetX`, or any custom routing solution without
/// adding navigation framework dependencies to `fcm_config`.
abstract interface class NotificationNavigator {
  /// Navigates to the validated [route] triggered by [message].
  Future<void> navigate(String route, FcmNotificationMessage message);
}

/// Callback-based convenience implementation of [NotificationNavigator].
class CallbackNotificationNavigator implements NotificationNavigator {
  /// Creates a [CallbackNotificationNavigator].
  const CallbackNotificationNavigator(this.onNavigate);

  /// Callback invoked with the validated route and parsed notification message.
  final Future<void> Function(String route, FcmNotificationMessage message)
  onNavigate;

  @override
  Future<void> navigate(String route, FcmNotificationMessage message) =>
      onNavigate(route, message);
}

/// Custom route resolution function extracting an application route from a
/// notification [message].
typedef NotificationRouteResolver =
    String? Function(FcmNotificationMessage message);
