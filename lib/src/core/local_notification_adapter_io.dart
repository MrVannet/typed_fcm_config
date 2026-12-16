import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../config/notification_channel_config.dart';
import '../enums/notification_importance.dart';
import '../enums/notification_priority.dart';
import '../models/fcm_notification_message.dart';
import '../models/local_notification_options.dart';
import 'firebase_adapters.dart';

/// Production [LocalNotificationAdapter] for Android, iOS, and macOS backed by
/// `package:flutter_local_notifications`.
class DefaultLocalNotificationAdapter implements LocalNotificationAdapter {
  /// Creates a [DefaultLocalNotificationAdapter].
  DefaultLocalNotificationAdapter({
    FlutterLocalNotificationsPlugin? plugin,
    this.optionsBuilder,
  }) : _plugin = plugin ?? FlutterLocalNotificationsPlugin();

  final FlutterLocalNotificationsPlugin _plugin;

  /// Optional global builder customizing [LocalNotificationOptions] before
  /// display.
  final LocalNotificationOptionsBuilder? optionsBuilder;

  @override
  Future<bool> initialize({
    required String defaultAndroidIcon,
    required List<NotificationChannelConfig> channels,
    required void Function(LocalNotificationTapEvent event) onNotificationTap,
    BackgroundLocalNotificationCallback? onBackgroundNotificationTap,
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
    );

    final backgroundHandler =
        onBackgroundNotificationTap
            is DidReceiveBackgroundNotificationResponseCallback
        ? onBackgroundNotificationTap
        : null;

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
      onDidReceiveBackgroundNotificationResponse: backgroundHandler,
    );

    final androidPlugin = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (androidPlugin != null) {
      for (final channel in channels) {
        final androidSound = channel.effectiveAndroidSound;
        await androidPlugin.createNotificationChannel(
          AndroidNotificationChannel(
            channel.id,
            channel.name,
            description: channel.description,
            groupId: channel.groupId,
            importance: _mapImportance(channel.importance),
            playSound: channel.playSound,
            sound: androidSound != null
                ? RawResourceAndroidNotificationSound(androidSound)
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
    LocalNotificationOptions? options,
  }) async {
    final builder = optionsBuilder;
    final resolvedOptions =
        options ?? (builder != null ? await builder(message, channel) : null);

    final rawPlatformDetails = resolvedOptions?.platformDetails;
    final details = rawPlatformDetails is NotificationDetails
        ? rawPlatformDetails
        : buildDefaultNotificationDetails(
            channel: channel,
            defaultAndroidIcon: defaultAndroidIcon,
            message: message,
            options: resolvedOptions,
          );

    await _plugin.show(
      id: message.id,
      title: message.title,
      body: message.body,
      notificationDetails: details,
      payload: payload ?? message.toPayloadString(),
    );
  }

  @override
  Future<void> cancel(int id) => _plugin.cancel(id: id);

  @override
  Future<void> cancelAll() => _plugin.cancelAll();

  /// Builds the default platform [NotificationDetails] for [channel] and
  /// optional [options].
  static NotificationDetails buildDefaultNotificationDetails({
    required NotificationChannelConfig channel,
    required String defaultAndroidIcon,
    FcmNotificationMessage? message,
    LocalNotificationOptions? options,
  }) {
    final androidSound = channel.effectiveAndroidSound;
    final appleSound = channel.effectiveAppleSound;
    final silent = options?.silent ?? false;
    final playSound = !silent && channel.playSound;
    final styleInfo = options?.bigText != null
        ? BigTextStyleInformation(
            options!.bigText!,
            contentTitle: message?.title,
            summaryText: options.summaryText,
          )
        : null;

    final androidDetails = AndroidNotificationDetails(
      channel.id,
      channel.name,
      channelDescription: channel.description,
      icon: channel.icon ?? defaultAndroidIcon,
      importance: _mapImportance(channel.importance),
      priority: _mapPriority(channel.priority),
      playSound: playSound,
      sound: playSound && androidSound != null
          ? RawResourceAndroidNotificationSound(androidSound)
          : null,
      enableVibration: !silent && channel.enableVibration,
      vibrationPattern: silent ? null : channel.vibrationPattern,
      channelShowBadge: channel.showBadge,
      enableLights: channel.enableLights,
      styleInformation: styleInfo,
      subText: options?.subtitle,
      ticker: options?.ticker,
      tag: options?.tag,
      groupKey: options?.groupKey,
      ongoing: options?.ongoing ?? false,
      autoCancel: options?.autoCancel ?? true,
      silent: silent,
      onlyAlertOnce: options?.onlyAlertOnce ?? false,
    );

    final darwinDetails = DarwinNotificationDetails(
      presentAlert: options?.presentAlert ?? true,
      presentBanner: options?.presentBanner ?? true,
      presentList: options?.presentList ?? true,
      presentBadge: options?.presentBadge ?? channel.showBadge,
      presentSound: !silent && (options?.presentSound ?? channel.playSound),
      sound: !silent ? appleSound : null,
      subtitle: options?.subtitle,
      threadIdentifier: options?.threadIdentifier,
      badgeNumber: options?.badgeNumber,
    );

    return NotificationDetails(
      android: androidDetails,
      iOS: darwinDetails,
      macOS: darwinDetails,
    );
  }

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
