import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:meta/meta.dart';

import '../enums/notification_permission_status.dart';

/// Options used when requesting notification permissions.
@immutable
class NotificationPermissionRequestOptions {
  /// Creates [NotificationPermissionRequestOptions].
  const NotificationPermissionRequestOptions({
    this.alert = true,
    this.announcement = false,
    this.badge = true,
    this.carPlay = false,
    this.criticalAlert = false,
    this.provisional = false,
    this.sound = true,
    this.providesAppNotificationSettings = false,
  });

  /// Request permission to display alerts (Apple platforms).
  final bool alert;

  /// Request permission for Siri notification announcements (iOS only).
  final bool announcement;

  /// Request permission to update the application badge (Apple platforms).
  final bool badge;

  /// Request permission to display notifications in CarPlay (iOS only).
  final bool carPlay;

  /// Request permission for critical alerts (iOS only; requires entitlement).
  final bool criticalAlert;

  /// Request quiet provisional authorization without interrupting the user (iOS only).
  final bool provisional;

  /// Request permission to play notification sounds (Apple platforms).
  final bool sound;

  /// Indicates the app provides its own in-app notification settings UI (Apple).
  final bool providesAppNotificationSettings;
}

/// Strongly typed result of querying or requesting notification permissions.
@immutable
class NotificationPermissionResult {
  /// Creates a [NotificationPermissionResult].
  const NotificationPermissionResult({
    required this.status,
    this.alertEnabled = false,
    this.badgeEnabled = false,
    this.soundEnabled = false,
    this.announcementEnabled = false,
    this.criticalAlertEnabled = false,
    this.isPermanentlyDenied = false,
    this.rawSettings,
  });

  /// Creates an unsupported permission result for unsupported platforms.
  const NotificationPermissionResult.unsupported()
    : status = NotificationPermissionStatus.unsupported,
      alertEnabled = false,
      badgeEnabled = false,
      soundEnabled = false,
      announcementEnabled = false,
      criticalAlertEnabled = false,
      isPermanentlyDenied = false,
      rawSettings = null;

  /// Maps Firebase's [NotificationSettings] into a strongly typed
  /// [NotificationPermissionResult].
  factory NotificationPermissionResult.fromFirebaseSettings(
    NotificationSettings settings,
  ) {
    final status = switch (settings.authorizationStatus) {
      AuthorizationStatus.authorized => NotificationPermissionStatus.authorized,
      AuthorizationStatus.denied || AuthorizationStatus.deniedPermanently =>
        NotificationPermissionStatus.denied,
      AuthorizationStatus.provisional =>
        NotificationPermissionStatus.provisional,
      AuthorizationStatus.notDetermined =>
        NotificationPermissionStatus.undetermined,
    };

    return NotificationPermissionResult(
      status: status,
      alertEnabled: settings.alert == AppleNotificationSetting.enabled,
      badgeEnabled: settings.badge == AppleNotificationSetting.enabled,
      soundEnabled: settings.sound == AppleNotificationSetting.enabled,
      announcementEnabled:
          settings.announcement == AppleNotificationSetting.enabled,
      criticalAlertEnabled:
          settings.criticalAlert == AppleNotificationSetting.enabled,
      isPermanentlyDenied:
          settings.authorizationStatus == AuthorizationStatus.deniedPermanently,
      rawSettings: settings,
    );
  }

  /// Normalized permission status.
  final NotificationPermissionStatus status;

  /// Whether alert presentation is enabled (primarily Apple platforms).
  final bool alertEnabled;

  /// Whether app icon badging is enabled.
  final bool badgeEnabled;

  /// Whether notification sound playback is enabled.
  final bool soundEnabled;

  /// Whether announcement reading is enabled (iOS).
  final bool announcementEnabled;

  /// Whether critical alerts are enabled (iOS).
  final bool criticalAlertEnabled;

  /// Whether the OS indicated permissions are permanently denied and require
  /// opening system settings to re-enable.
  final bool isPermanentlyDenied;

  /// Original [NotificationSettings] returned by `firebase_messaging`, if any.
  final NotificationSettings? rawSettings;

  /// Returns `true` when the app is permitted to present notifications
  /// (either fully authorized or provisionally authorized).
  bool get isGranted =>
      status == NotificationPermissionStatus.authorized ||
      status == NotificationPermissionStatus.provisional;

  /// Returns `true` when permissions were explicitly denied.
  bool get isDenied => status == NotificationPermissionStatus.denied;

  /// Returns `true` when the user has not yet been prompted.
  bool get isUndetermined =>
      status == NotificationPermissionStatus.undetermined;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NotificationPermissionResult &&
          other.status == status &&
          other.alertEnabled == alertEnabled &&
          other.badgeEnabled == badgeEnabled &&
          other.soundEnabled == soundEnabled &&
          other.announcementEnabled == announcementEnabled &&
          other.criticalAlertEnabled == criticalAlertEnabled &&
          other.isPermanentlyDenied == isPermanentlyDenied;

  @override
  int get hashCode => Object.hash(
    status,
    alertEnabled,
    badgeEnabled,
    soundEnabled,
    announcementEnabled,
    criticalAlertEnabled,
    isPermanentlyDenied,
  );

  @override
  String toString() =>
      'NotificationPermissionResult(status: ${status.name}, '
      'alert: $alertEnabled, badge: $badgeEnabled, sound: $soundEnabled)';
}
