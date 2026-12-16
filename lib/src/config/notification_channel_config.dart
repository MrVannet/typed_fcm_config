import 'dart:typed_data';

import 'package:meta/meta.dart';

import '../enums/notification_importance.dart';
import '../enums/notification_priority.dart';
import '../exceptions/fcm_config_exception.dart';

/// Declarative configuration for a notification channel (primarily used on
/// Android 8.0+ notification channels and default local presentation settings).
@immutable
class NotificationChannelConfig {
  /// Creates a [NotificationChannelConfig].
  const NotificationChannelConfig({
    required this.id,
    required this.name,
    this.description,
    this.importance = NotificationImportance.high,
    this.priority = NotificationPriority.high,
    this.playSound = true,
    this.sound,
    this.androidSound,
    this.appleSound,
    this.enableVibration = true,
    this.vibrationPattern,
    this.showBadge = true,
    this.enableLights = false,
    this.groupId,
    this.icon,
  });

  /// Built-in default high-importance notification channel.
  static const NotificationChannelConfig defaultChannel =
      NotificationChannelConfig(
        id: 'fcm_default_channel',
        name: 'General Notifications',
        description: 'Default channel for general push notifications.',
      );

  /// Unique Android notification channel identifier.
  final String id;

  /// User-visible channel name shown in system notification settings.
  final String name;

  /// Optional user-visible description of the channel.
  final String? description;

  /// Importance level determining interruption behavior on Android 8.0+.
  final NotificationImportance importance;

  /// Priority level for pre-Oreo Android devices and heads-up hints.
  final NotificationPriority priority;

  /// Whether notifications on this channel play a sound.
  final bool playSound;

  /// Optional custom sound fallback used when platform-specific [androidSound]
  /// or [appleSound] is not specified.
  ///
  /// Because Android requires a raw resource name **without** an extension
  /// (e.g. `'urgent_chime'`) while Apple requires a bundle filename **with**
  /// an extension (e.g. `'urgent_chime.caf'`), prefer setting [androidSound]
  /// and [appleSound] separately when targeting both platforms.
  final String? sound;

  /// Optional Android raw sound resource name without file extension
  /// (e.g. `'urgent_chime'` for `res/raw/urgent_chime.mp3`).
  ///
  /// Takes precedence over [sound] on Android.
  final String? androidSound;

  /// Optional Apple notification sound filename with extension bundled in the
  /// iOS/macOS app (e.g. `'urgent_chime.caf'` or `'urgent_chime.aiff'`).
  ///
  /// Takes precedence over [sound] on iOS and macOS.
  final String? appleSound;

  /// Resolved sound resource name for Android.
  String? get effectiveAndroidSound => androidSound ?? sound;

  /// Resolved sound filename for Apple platforms (iOS/macOS).
  String? get effectiveAppleSound => appleSound ?? sound;

  /// Whether notifications on this channel vibrate.
  final bool enableVibration;

  /// Optional custom vibration pattern in milliseconds (Android only).
  final Int64List? vibrationPattern;

  /// Whether notifications on this channel can display app icon badges.
  final bool showBadge;

  /// Whether notification LED lights are enabled on supported Android devices.
  final bool enableLights;

  /// Optional Android notification channel group ID.
  final String? groupId;

  /// Optional per-channel Android small icon drawable override.
  final String? icon;

  /// Validates channel fields and throws [FcmInitializationException] on
  /// invalid values.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FcmInitializationException(
        'NotificationChannelConfig.id must not be empty.',
        code: 'invalid_config',
      );
    }
    if (name.trim().isEmpty) {
      throw FcmInitializationException(
        'NotificationChannelConfig.name must not be empty for channel "$id".',
        code: 'invalid_config',
      );
    }
  }
}
