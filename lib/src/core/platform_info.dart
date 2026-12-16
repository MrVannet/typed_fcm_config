import 'package:flutter/foundation.dart';

/// Platform capability descriptor used by `fcm_config` services and injectable
/// in unit tests to simulate Android, iOS, macOS, Web, Windows, and Linux.
enum FcmPlatform {
  /// Android mobile / tablet / TV.
  android,

  /// Apple iOS / iPadOS.
  ios,

  /// Apple macOS desktop.
  macos,

  /// Web browsers supporting the Push & Notifications APIs.
  web,

  /// Microsoft Windows (FCM messaging not supported).
  windows,

  /// Linux desktop (FCM messaging not supported).
  linux,

  /// Fuchsia or unknown platform.
  other,
}

/// Provides runtime platform identification and verified SDK capability flags.
class PlatformInfo {
  /// Creates a [PlatformInfo] using the actual runtime Flutter platform.
  const PlatformInfo.current() : _overridePlatform = null;

  /// Creates a [PlatformInfo] pinned to a specific [platform] (useful for
  /// unit tests and platform compatibility verification).
  const PlatformInfo.fixed(FcmPlatform platform) : _overridePlatform = platform;

  final FcmPlatform? _overridePlatform;

  /// Resolved current [FcmPlatform].
  FcmPlatform get current {
    final override = _overridePlatform;
    if (override != null) {
      return override;
    }
    if (kIsWeb) {
      return FcmPlatform.web;
    }
    return switch (defaultTargetPlatform) {
      TargetPlatform.android => FcmPlatform.android,
      TargetPlatform.iOS => FcmPlatform.ios,
      TargetPlatform.macOS => FcmPlatform.macos,
      TargetPlatform.windows => FcmPlatform.windows,
      TargetPlatform.linux => FcmPlatform.linux,
      TargetPlatform.fuchsia => FcmPlatform.other,
    };
  }

  /// Whether Firebase Cloud Messaging is officially supported on this platform.
  bool get isFcmSupported => switch (current) {
    FcmPlatform.android ||
    FcmPlatform.ios ||
    FcmPlatform.macos ||
    FcmPlatform.web => true,
    FcmPlatform.windows || FcmPlatform.linux || FcmPlatform.other => false,
  };

  /// Whether this platform is Android.
  bool get isAndroid => current == FcmPlatform.android;

  /// Whether this platform is iOS.
  bool get isIos => current == FcmPlatform.ios;

  /// Whether this platform is macOS.
  bool get isMacos => current == FcmPlatform.macos;

  /// Whether this platform is Apple (iOS or macOS) and relies on APNs.
  bool get isApple => isIos || isMacos;

  /// Whether this platform is Web.
  bool get isWeb => current == FcmPlatform.web;

  /// Whether native client-side FCM topic subscription (`subscribeToTopic`)
  /// is supported directly by `firebase_messaging`.
  ///
  /// Web does NOT support client-side topic subscription natively; use a
  /// `TopicBackendAdapter` on Web.
  bool get supportsClientTopicSubscription => isAndroid || isIos || isMacos;

  /// Whether `flutter_local_notifications` is supported for `fcm_config`.
  bool get supportsLocalNotifications => isFcmSupported;

  /// Whether Android notification channels apply on this platform.
  bool get supportsAndroidChannels => isAndroid;
}
