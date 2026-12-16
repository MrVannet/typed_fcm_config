import 'package:meta/meta.dart';

import '../models/fcm_notification_message.dart';

/// Predicate deciding whether a foreground [message] should be presented as a
/// local notification.
typedef ForegroundDisplayPredicate =
    bool Function(FcmNotificationMessage message);

/// Controls how FCM messages received while the app is in the foreground are
/// presented across platforms, preventing duplicate OS + local alerts.
@immutable
class ForegroundPresentationConfig {
  /// Creates a [ForegroundPresentationConfig].
  const ForegroundPresentationConfig({
    this.showLocalNotification = true,
    this.presentAlertOnApple = false,
    this.presentBadgeOnApple = true,
    this.presentSoundOnApple = false,
    this.shouldDisplay,
  });

  /// Suppresses automatic foreground alerts while still delivering messages
  /// to `FCMConfig.instance.onMessage`.
  static const ForegroundPresentationConfig silent =
      ForegroundPresentationConfig(
        showLocalNotification: false,
        presentBadgeOnApple: false,
      );

  /// Whether to render a local notification via `flutter_local_notifications`
  /// when a foreground FCM message arrives.
  ///
  /// When `true` on Apple platforms, keep [presentAlertOnApple] `false` to
  /// avoid showing duplicate notifications (one from APNs, one from local
  /// notifications).
  final bool showLocalNotification;

  /// Apple-only (`iOS`/`macOS`): whether the OS should natively display an
  /// alert banner for foreground FCM messages.
  final bool presentAlertOnApple;

  /// Apple-only (`iOS`/`macOS`): whether the OS should update the app badge
  /// for foreground FCM messages.
  final bool presentBadgeOnApple;

  /// Apple-only (`iOS`/`macOS`): whether the OS should play a sound for
  /// foreground FCM messages.
  final bool presentSoundOnApple;

  /// Optional per-message predicate overriding [showLocalNotification].
  final ForegroundDisplayPredicate? shouldDisplay;

  /// Evaluates whether a local notification should be displayed for [message].
  bool shouldShowLocalNotification(FcmNotificationMessage message) {
    if (!message.hasDisplayContent) {
      return false;
    }
    final predicate = shouldDisplay;
    if (predicate != null) {
      return predicate(message);
    }
    return showLocalNotification;
  }
}
