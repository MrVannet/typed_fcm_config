import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:meta/meta.dart';

import '../config/notification_channel_config.dart';
import '../enums/notification_importance.dart';
import '../enums/notification_priority.dart';
import '../models/fcm_notification_message.dart';
import '../models/notification_permission_result.dart';

/// Optional builder allowing consuming apps to customize platform-specific
/// [NotificationDetails] (such as Android `BigPictureStyleInformation`,
/// `BigTextStyleInformation`, action buttons, or Apple attachments/interruption
/// levels) without sacrificing `fcm_config`'s channel defaults.
typedef LocalNotificationDetailsBuilder =
    FutureOr<NotificationDetails> Function(
      FcmNotificationMessage message,
      NotificationChannelConfig channel,
      NotificationDetails defaultDetails,
    );

/// Normalized tap event delivered from `flutter_local_notifications`.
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

/// Thin abstraction over `flutter_local_notifications` enabling deterministic
/// unit testing.
abstract interface class LocalNotificationAdapter {
  /// Initializes local notifications and registers Android notification
  /// channels.
  Future<bool> initialize({
    required String defaultAndroidIcon,
    required List<NotificationChannelConfig> channels,
    required void Function(LocalNotificationTapEvent event) onNotificationTap,
    DidReceiveBackgroundNotificationResponseCallback?
    onBackgroundNotificationTap,
  });

  /// Returns launch tap details if the app was opened from a local
  /// notification.
  Future<LocalNotificationTapEvent?> getLaunchNotification();

  /// Requests Android 13+ (`POST_NOTIFICATIONS`) runtime permission.
  Future<bool?> requestAndroidPermission();

  /// Displays a local notification immediately.
  ///
  /// Pass [notificationDetails] to override the default platform details for a
  /// specific notification (e.g. BigPicture, BigText, action buttons, or
  /// custom Apple attachments).
  Future<void> show({
    required FcmNotificationMessage message,
    required NotificationChannelConfig channel,
    required String defaultAndroidIcon,
    String? payload,
    NotificationDetails? notificationDetails,
  });

  /// Cancels a single notification by [id].
  Future<void> cancel(int id);

  /// Cancels all active notifications.
  Future<void> cancelAll();
}

/// Production [LocalNotificationAdapter] backed by
/// `package:flutter_local_notifications`.
class DefaultLocalNotificationAdapter implements LocalNotificationAdapter {
  /// Creates a [DefaultLocalNotificationAdapter].
  DefaultLocalNotificationAdapter({
    FlutterLocalNotificationsPlugin? plugin,
    this.detailsBuilder,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  /// Optional global builder customizing [NotificationDetails] before display.
  final LocalNotificationDetailsBuilder? detailsBuilder;

  @override
  Future<bool> initialize({
    required String defaultAndroidIcon,
    required List<NotificationChannelConfig> channels,
    required void Function(LocalNotificationTapEvent event) onNotificationTap,
    DidReceiveBackgroundNotificationResponseCallback?
    onBackgroundNotificationTap,
  }) async {
    final settings = InitializationSettings(
      android: AndroidInitializationSettings(defaultAndroidIcon),
      // Never auto-request Apple permissions during local plugin init;
      // PermissionService controls explicit permission prompts.
      iOS: const DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
      macOS: const DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
      web: const WebInitializationSettings(),
    );

    final initialized = await _plugin.initialize(
      settings: settings,
      onDidReceiveNotificationResponse: (NotificationResponse response) {
        onNotificationTap(
          LocalNotificationTapEvent(
            id: response.id,
            payload: response.payload,
            actionId: response.actionId,
          ),
        );
      },
      onDidReceiveBackgroundNotificationResponse: onBackgroundNotificationTap,
    );

    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (androidPlugin != null) {
      for (final channel in channels) {
        await androidPlugin.createNotificationChannel(
          AndroidNotificationChannel(
            channel.id,
            channel.name,
            description: channel.description,
            groupId: channel.groupId,
            importance: _mapImportance(channel.importance),
            playSound: channel.playSound,
            sound: channel.effectiveAndroidSound != null
                ? RawResourceAndroidNotificationSound(
                    channel.effectiveAndroidSound!,
                  )
                : null,
            enableVibration: channel.enableVibration,
            vibrationPattern: channel.vibrationPattern,
            showBadge: channel.showBadge,
            enableLights: channel.enableLights,
          ),
        );
      }
    }

    return initialized ?? true;
  }

  @override
  Future<LocalNotificationTapEvent?> getLaunchNotification() async {
    final details = await _plugin.getNotificationAppLaunchDetails();
    if (details == null || !details.didNotificationLaunchApp) {
      return null;
    }
    final response = details.notificationResponse;
    if (response == null) {
      return null;
    }
    return LocalNotificationTapEvent(
      id: response.id,
      payload: response.payload,
      actionId: response.actionId,
    );
  }

  @override
  Future<bool?> requestAndroidPermission() async {
    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    return androidPlugin?.requestNotificationsPermission();
  }

  @override
  Future<void> show({
    required FcmNotificationMessage message,
    required NotificationChannelConfig channel,
    required String defaultAndroidIcon,
    String? payload,
    NotificationDetails? notificationDetails,
  }) async {
    final defaultDetails = buildDefaultNotificationDetails(
      channel: channel,
      defaultAndroidIcon: defaultAndroidIcon,
    );

    final builder = detailsBuilder;
    final details =
        notificationDetails ??
        (builder != null
            ? await builder(message, channel, defaultDetails)
            : defaultDetails);

    await _plugin.show(
      id: message.id,
      title: message.title,
      body: message.body,
      notificationDetails: details,
      payload: payload ?? message.toPayloadString(),
    );
  }

  /// Builds the default platform [NotificationDetails] for [channel].
  static NotificationDetails buildDefaultNotificationDetails({
    required NotificationChannelConfig channel,
    required String defaultAndroidIcon,
  }) {
    final androidSound = channel.effectiveAndroidSound;
    final appleSound = channel.effectiveAppleSound;

    final androidDetails = AndroidNotificationDetails(
      channel.id,
      channel.name,
      channelDescription: channel.description,
      icon: channel.icon ?? defaultAndroidIcon,
      importance: _mapImportance(channel.importance),
      priority: _mapPriority(channel.priority),
      playSound: channel.playSound,
      sound: androidSound != null
          ? RawResourceAndroidNotificationSound(androidSound)
          : null,
      enableVibration: channel.enableVibration,
      vibrationPattern: channel.vibrationPattern,
      channelShowBadge: channel.showBadge,
      enableLights: channel.enableLights,
    );

    final darwinDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBanner: true,
      presentList: true,
      presentBadge: channel.showBadge,
      presentSound: channel.playSound,
      sound: appleSound,
    );

    return NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
      macOS: darwinDetails,
      web: const WebNotificationDetails(),
    );
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<void> cancelAll() => _plugin.cancelAll();

  static Importance _mapImportance(NotificationImportance importance) =>
      switch (importance) {
        NotificationImportance.none => Importance.none,
        NotificationImportance.min => Importance.min,
        NotificationImportance.low => Importance.low,
        NotificationImportance.defaultImportance =>
          Importance.defaultImportance,
        NotificationImportance.high => Importance.high,
        NotificationImportance.max => Importance.max,
      };

  static Priority _mapPriority(NotificationPriority priority) =>
      switch (priority) {
        NotificationPriority.min => Priority.min,
        NotificationPriority.low => Priority.low,
        NotificationPriority.defaultPriority => Priority.defaultPriority,
        NotificationPriority.high => Priority.high,
        NotificationPriority.max => Priority.max,
      };
}
