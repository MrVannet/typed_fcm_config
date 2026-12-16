import 'dart:async';

import 'package:meta/meta.dart';

import '../config/notification_channel_config.dart';
import 'fcm_notification_message.dart';

/// Optional builder customizing [LocalNotificationOptions] per displayed
/// notification (such as Android big-text styles, grouping, ongoing flags,
/// Apple subtitles/threading, or platform-native escape-hatch details).
typedef LocalNotificationOptionsBuilder =
    FutureOr<LocalNotificationOptions?> Function(
      FcmNotificationMessage message,
      NotificationChannelConfig channel,
    );

/// Platform-independent, WASM-safe customization options for displaying local
/// notifications.
///
/// Maps cleanly to Android, iOS, macOS, and Web notification features without
/// leaking platform-specific `dart:io` dependencies into Web or WASM builds.
/// For advanced native-only features on Android/iOS/macOS (such as
/// `BigPictureStyleInformation` or custom action buttons), pass a
/// `flutter_local_notifications` `NotificationDetails` instance via
/// [platformDetails].
@immutable
class LocalNotificationOptions {
  /// Creates a [LocalNotificationOptions].
  const LocalNotificationOptions({
    this.subtitle,
    this.bigText,
    this.summaryText,
    this.ticker,
    this.tag,
    this.groupKey,
    this.threadIdentifier,
    this.ongoing = false,
    this.autoCancel = true,
    this.silent = false,
    this.onlyAlertOnce = false,
    this.badgeNumber,
    this.presentAlert = true,
    this.presentBanner = true,
    this.presentList = true,
    this.presentBadge,
    this.presentSound,
    this.platformDetails,
  });

  /// Secondary subtitle shown on Apple platforms (`subtitle`) and Android
  /// (`subText`).
  final String? subtitle;

  /// Expanded multi-line text rendered using `BigTextStyleInformation` on
  /// Android.
  final String? bigText;

  /// Optional summary line displayed alongside [bigText] on Android.
  final String? summaryText;

  /// Optional accessibility ticker string announced on Android.
  final String? ticker;

  /// Optional notification tag used for deduplication/replacement on Android
  /// and Web browsers.
  final String? tag;

  /// Optional Android notification group key.
  final String? groupKey;

  /// Optional Apple notification thread identifier for grouping.
  final String? threadIdentifier;

  /// Whether this notification is ongoing and cannot be dismissed by swiping
  /// (Android).
  final bool ongoing;

  /// Whether tapping the notification automatically dismisses it (Android).
  final bool autoCancel;

  /// Whether to suppress alert sound and vibration for this notification.
  final bool silent;

  /// Whether sound/vibration only plays on first display when updating an
  /// existing notification ID (Android).
  final bool onlyAlertOnce;

  /// Optional application icon badge number (Apple platforms).
  final int? badgeNumber;

  /// Whether to show an alert banner on Apple platforms.
  final bool presentAlert;

  /// Whether to show a banner notification on iOS 14+ / macOS 11+.
  final bool presentBanner;

  /// Whether to include the notification in Notification Center on iOS 14+ /
  /// macOS 11+.
  final bool presentList;

  /// Optional override for Apple badge presentation (defaults to the channel's
  /// `showBadge`).
  final bool? presentBadge;

  /// Optional override for Apple sound presentation (defaults to the channel's
  /// `playSound`).
  final bool? presentSound;

  /// Optional escape hatch for passing a raw `flutter_local_notifications`
  /// `NotificationDetails` instance on Android, iOS, and macOS.
  ///
  /// Ignored on Web/WASM builds where native plugin details do not apply.
  final Object? platformDetails;
}
