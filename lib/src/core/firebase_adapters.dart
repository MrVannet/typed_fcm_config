import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:meta/meta.dart';

import '../config/notification_channel_config.dart';
import '../models/fcm_notification_message.dart';
import '../models/local_notification_options.dart';
import '../models/notification_permission_result.dart';

export 'local_notification_adapter_default.dart'
    show DefaultLocalNotificationAdapter;

/// Platform-agnostic signature for a top-level `@pragma('vm:entry-point')`
/// background local notification tap handler.
///
/// On Android, iOS, and macOS, supply a top-level function accepting
/// `NotificationResponse` from `package:flutter_local_notifications` (e.g.
/// `void onBackgroundTap(NotificationResponse response)`). Ignored on Web,
/// where Service Workers handle background notification clicks.
typedef BackgroundLocalNotificationCallback = void Function(Never response);

/// Normalized tap event delivered from local notification plugins.
@immutable
class LocalNotificationTapEvent {
  /// Creates a [LocalNotificationTapEvent].
  const LocalNotificationTapEvent({this.id, this.payload, this.actionId});

  /// Notification identifier, if provided by the OS.
  final int? id;

  /// Serialized payload string attached when the notification was shown.
  final String? payload;

  /// Optional action button ID tapped by the user.
  final String? actionId;
}

/// Thin abstraction over `firebase_core` enabling deterministic unit testing.
abstract interface class FirebaseCoreAdapter {
  /// Returns `true` if a default Firebase application is already initialized.
  bool get hasDefaultApp;

  /// Initializes a Firebase application with optional [options] and [name].
  Future<void> initializeApp({FirebaseOptions? options, String? name});
}

/// Production [FirebaseCoreAdapter] backed by `package:firebase_core`.
class DefaultFirebaseCoreAdapter implements FirebaseCoreAdapter {
  /// Creates a [DefaultFirebaseCoreAdapter].
  const DefaultFirebaseCoreAdapter();

  @override
  bool get hasDefaultApp =>
      Firebase.apps.any((app) => app.name == defaultFirebaseAppName);

  @override
  Future<void> initializeApp({FirebaseOptions? options, String? name}) async {
    await Firebase.initializeApp(name: name, options: options);
  }
}

/// Thin abstraction over `firebase_messaging` enabling deterministic unit
/// testing without live Firebase services.
abstract interface class FirebaseMessagingAdapter {
  /// Returns whether Firebase Messaging is supported in the current runtime.
  Future<bool> isSupported();

  /// Retrieves the current FCM registration token.
  Future<String?> getToken({String? vapidKey, String? serviceWorkerScriptPath});

  /// Retrieves the Apple APNs token (`null` on non-Apple platforms or before
  /// APNs registration finishes).
  Future<String?> getApnsToken();

  /// Deletes the current FCM registration token.
  Future<void> deleteToken();

  /// Stream of rotated FCM tokens.
  Stream<String> get onTokenRefresh;

  /// Subscribes this client instance to [topic].
  Future<void> subscribeToTopic(String topic);

  /// Unsubscribes this client instance from [topic].
  Future<void> unsubscribeFromTopic(String topic);

  /// Queries current notification permission settings.
  Future<NotificationSettings> getNotificationSettings();

  /// Requests OS notification permissions.
  Future<NotificationSettings> requestPermission(
    NotificationPermissionRequestOptions options,
  );

  /// Configures Apple foreground presentation options.
  Future<void> setForegroundNotificationPresentationOptions({
    required bool alert,
    required bool badge,
    required bool sound,
  });

  /// Stream of foreground incoming [RemoteMessage]s.
  Stream<RemoteMessage> get onMessage;

  /// Stream of [RemoteMessage]s that opened the app from background.
  Stream<RemoteMessage> get onMessageOpenedApp;

  /// Returns the [RemoteMessage] that launched the app from terminated state.
  Future<RemoteMessage?> getInitialMessage();

  /// Registers a top-level background message handler.
  void registerBackgroundHandler(BackgroundMessageHandler handler);
}

/// Production [FirebaseMessagingAdapter] backed by `package:firebase_messaging`.
class DefaultFirebaseMessagingAdapter implements FirebaseMessagingAdapter {
  /// Creates a [DefaultFirebaseMessagingAdapter].
  DefaultFirebaseMessagingAdapter({this._messaging});

  final FirebaseMessaging? _messaging;

  FirebaseMessaging get _instance => _messaging ?? FirebaseMessaging.instance;

  @override
  Future<bool> isSupported() => _instance.isSupported();

  @override
  Future<String?> getToken({
    String? vapidKey,
    String? serviceWorkerScriptPath,
  }) =>
      // ignore: deprecated_member_use
      _instance.getToken(
        vapidKey: vapidKey,
        serviceWorkerScriptPath: serviceWorkerScriptPath,
      );

  @override
  Future<String?> getApnsToken() => _instance.getAPNSToken();

  @override
  Future<void> deleteToken() =>
      // ignore: deprecated_member_use
      _instance.deleteToken();

  @override
  Stream<String> get onTokenRefresh =>
      // ignore: deprecated_member_use
      _instance.onTokenRefresh;

  @override
  Future<void> subscribeToTopic(String topic) =>
      _instance.subscribeToTopic(topic);

  @override
  Future<void> unsubscribeFromTopic(String topic) =>
      _instance.unsubscribeFromTopic(topic);

  @override
  Future<NotificationSettings> getNotificationSettings() =>
      _instance.getNotificationSettings();

  @override
  Future<NotificationSettings> requestPermission(
    NotificationPermissionRequestOptions options,
  ) => _instance.requestPermission(
    alert: options.alert,
    announcement: options.announcement,
    badge: options.badge,
    carPlay: options.carPlay,
    criticalAlert: options.criticalAlert,
    provisional: options.provisional,
    sound: options.sound,
    providesAppNotificationSettings: options.providesAppNotificationSettings,
  );

  @override
  Future<void> setForegroundNotificationPresentationOptions({
    required bool alert,
    required bool badge,
    required bool sound,
  }) => _instance.setForegroundNotificationPresentationOptions(
    alert: alert,
    badge: badge,
    sound: sound,
  );

  @override
  Stream<RemoteMessage> get onMessage => FirebaseMessaging.onMessage;

  @override
  Stream<RemoteMessage> get onMessageOpenedApp =>
      FirebaseMessaging.onMessageOpenedApp;

  @override
  Future<RemoteMessage?> getInitialMessage() => _instance.getInitialMessage();

  @override
  void registerBackgroundHandler(BackgroundMessageHandler handler) {
    FirebaseMessaging.onBackgroundMessage(handler);
  }
}

/// Thin abstraction over local notifications enabling deterministic unit
/// testing and WASM-safe Web support.
abstract interface class LocalNotificationAdapter {
  /// Initializes local notifications and registers Android notification
  /// channels.
  Future<bool> initialize({
    required String defaultAndroidIcon,
    required List<NotificationChannelConfig> channels,
    required void Function(LocalNotificationTapEvent event) onNotificationTap,
    BackgroundLocalNotificationCallback? onBackgroundNotificationTap,
  });

  /// Returns launch tap details if the app was opened from a local
  /// notification.
  Future<LocalNotificationTapEvent?> getLaunchNotification();

  /// Requests Android 13+ (`POST_NOTIFICATIONS`) runtime permission.
  Future<bool?> requestAndroidPermission();

  /// Displays a local notification immediately.
  ///
  /// Pass [options] to customize presentation (such as Android big-text style,
  /// grouping, ongoing flags, Apple subtitle/threading, or platform-native
  /// escape-hatch details via `LocalNotificationOptions.platformDetails`).
  Future<void> show({
    required FcmNotificationMessage message,
    required NotificationChannelConfig channel,
    required String defaultAndroidIcon,
    String? payload,
    LocalNotificationOptions? options,
  });

  /// Cancels a single notification by [id].
  Future<void> cancel(int id);

  /// Cancels all active notifications.
  Future<void> cancelAll();
}
