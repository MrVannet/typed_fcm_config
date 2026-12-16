import 'dart:async';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../config/notification_channel_config.dart';
import '../config/notification_config.dart';
import '../core/firebase_adapters.dart';
import '../core/platform_info.dart';
import '../enums/notification_source.dart';
import '../exceptions/fcm_config_exception.dart';
import '../interfaces/fcm_logger.dart';
import '../models/fcm_notification_message.dart';

/// Callback invoked when the user taps a local notification.
typedef LocalNotificationTapCallback =
    void Function(FcmNotificationMessage message);

/// Manages local notification initialization, Android notification channels,
/// display, cancellation, and tap response handling.
class LocalNotificationService {
  /// Creates a [LocalNotificationService].
  LocalNotificationService({
    required this._adapter,
    required this._platformInfo,
    required this._isInitialized,
    required this._getConfig,
    required this._getLogger,
  });

  final LocalNotificationAdapter _adapter;
  final PlatformInfo _platformInfo;
  final bool Function() _isInitialized;
  final NotificationConfig Function() _getConfig;
  final FcmLogger Function() _getLogger;

  final Map<String, NotificationChannelConfig> _channels =
      <String, NotificationChannelConfig>{};
  final List<LocalNotificationTapCallback> _tapCallbacks =
      <LocalNotificationTapCallback>[];

  LocalNotificationDetailsBuilder? _detailsBuilder;
  bool _localInitialized = false;

  /// Configures an optional [LocalNotificationDetailsBuilder] used to customize
  /// platform [NotificationDetails] (e.g. rich images via `message.imageUrl`,
  /// `BigTextStyleInformation`, action buttons, or Apple attachments) whenever
  /// a local notification is shown.
  void setDetailsBuilder(LocalNotificationDetailsBuilder? builder) {
    _detailsBuilder = builder;
  }

  /// Whether local notifications have been initialized.
  bool get isLocalInitialized => _localInitialized;

  /// Registered notification channels keyed by channel ID.
  Map<String, NotificationChannelConfig> get channels =>
      Map<String, NotificationChannelConfig>.unmodifiable(_channels);

  /// Registers a tap callback invoked when a local notification is tapped.
  void addTapListener(LocalNotificationTapCallback callback) {
    if (!_tapCallbacks.contains(callback)) {
      _tapCallbacks.add(callback);
    }
  }

  /// Unregisters a previously added tap callback.
  void removeTapListener(LocalNotificationTapCallback callback) {
    _tapCallbacks.remove(callback);
  }

  /// Initializes `flutter_local_notifications` and registers all configured
  /// Android channels. Called internally by `FCMConfig.initialize()`.
  Future<void> initializeInternal({
    required void Function(FcmNotificationMessage message) onTap,
    DidReceiveBackgroundNotificationResponseCallback? onBackgroundTap,
  }) async {
    final config = _getConfig();
    if (!config.enableLocalNotifications) {
      return;
    }
    if (!_platformInfo.supportsLocalNotifications) {
      _getLogger().debug(
        'Skipping local notification initialization on unsupported platform '
        '${_platformInfo.current.name}.',
      );
      return;
    }

    _channels.clear();
    final configuredChannels = config.channels.isNotEmpty
        ? config.channels
        : const <NotificationChannelConfig>[
            NotificationChannelConfig.defaultChannel,
          ];
    for (final channel in configuredChannels) {
      _channels[channel.id] = channel;
    }

    try {
      await _adapter.initialize(
        defaultAndroidIcon: config.defaultAndroidIcon,
        channels: configuredChannels,
        onNotificationTap: (LocalNotificationTapEvent event) {
          final parsed = _parseTapEvent(event);
          onTap(parsed);
          for (final callback in List<LocalNotificationTapCallback>.of(
            _tapCallbacks,
          )) {
            callback(parsed);
          }
        },
        onBackgroundNotificationTap: onBackgroundTap,
      );
      _localInitialized = true;
      _getLogger().info(
        'Initialized local notifications.',
        data: <String, Object?>{'channelCount': _channels.length},
      );
    } catch (error, stackTrace) {
      throw FcmLocalNotificationException(
        'Failed to initialize local notifications.',
        code: 'local_init_failed',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Returns the notification that launched the app from a local notification
  /// tap, if any.
  Future<FcmNotificationMessage?> getLaunchNotification() async {
    if (!_localInitialized) {
      return null;
    }
    try {
      final event = await _adapter.getLaunchNotification();
      if (event == null) {
        return null;
      }
      return _parseTapEvent(event, source: NotificationSource.terminated);
    } catch (error, stackTrace) {
      _getLogger().warning(
        'Failed to inspect local notification launch details.',
        error: error,
        stackTrace: stackTrace,
      );
      return null;
    }
  }

  /// Displays a local notification for [message], resolving its Android
  /// channel from [channelId], `message.channelId`, or the configured default
  /// channel.
  ///
  /// Supply [notificationDetails] to customize platform-specific options for
  /// this notification, or configure a global builder via [setDetailsBuilder].
  Future<void> show(
    FcmNotificationMessage message, {
    String? channelId,
    NotificationDetails? notificationDetails,
  }) async {
    _ensureInitialized();
    _ensureLocalSupported('show');

    final config = _getConfig();
    if (!config.enableLocalNotifications) {
      return;
    }

    final resolvedChannel = _resolveChannel(channelId ?? message.channelId);

    try {
      var effectiveDetails = notificationDetails;
      final builder = _detailsBuilder;
      if (effectiveDetails == null && builder != null) {
        final defaultDetails =
            DefaultLocalNotificationAdapter.buildDefaultNotificationDetails(
              channel: resolvedChannel,
              defaultAndroidIcon: config.defaultAndroidIcon,
            );
        effectiveDetails = await builder(
          message,
          resolvedChannel,
          defaultDetails,
        );
      }

      await _adapter.show(
        message: message,
        channel: resolvedChannel,
        defaultAndroidIcon: config.defaultAndroidIcon,
        payload: message.toPayloadString(),
        notificationDetails: effectiveDetails,
      );
      _getLogger().debug(
        'Displayed local notification.',
        data: <String, Object?>{
          'id': message.id,
          'channelId': resolvedChannel.id,
        },
      );
    } catch (error, stackTrace) {
      throw FcmLocalNotificationException(
        'Failed to display local notification (id: ${message.id}).',
        code: 'local_show_failed',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Convenience helper to display a local notification directly from fields.
  Future<void> showSimple({
    required int id,
    required String title,
    required String body,
    String? channelId,
    String? route,
    Map<String, dynamic> data = const <String, dynamic>{},
    NotificationDetails? notificationDetails,
  }) => show(
    FcmNotificationMessage(
      id: id,
      title: title,
      body: body,
      channelId: channelId,
      route: route,
      data: data,
      source: NotificationSource.local,
    ),
    channelId: channelId,
    notificationDetails: notificationDetails,
  );

  /// Cancels a single displayed notification by [id].
  Future<void> cancel(int id) async {
    _ensureInitialized();
    _ensureLocalSupported('cancel');
    try {
      await _adapter.cancel(id);
    } catch (error, stackTrace) {
      throw FcmLocalNotificationException(
        'Failed to cancel local notification (id: $id).',
        code: 'local_cancel_failed',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Cancels all displayed notifications.
  Future<void> cancelAll() async {
    _ensureInitialized();
    _ensureLocalSupported('cancelAll');
    try {
      await _adapter.cancelAll();
    } catch (error, stackTrace) {
      throw FcmLocalNotificationException(
        'Failed to cancel all local notifications.',
        code: 'local_cancel_all_failed',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Resets in-memory state during `FCMConfig.dispose()`.
  void reset() {
    _localInitialized = false;
    _detailsBuilder = null;
    _channels.clear();
    _tapCallbacks.clear();
  }

  NotificationChannelConfig _resolveChannel(String? requestedId) {
    if (requestedId != null && _channels.containsKey(requestedId)) {
      return _channels[requestedId]!;
    }
    final defaultId = _getConfig().effectiveDefaultChannelId;
    return _channels[defaultId] ??
        (_channels.isNotEmpty
            ? _channels.values.first
            : NotificationChannelConfig.defaultChannel);
  }

  FcmNotificationMessage _parseTapEvent(
    LocalNotificationTapEvent event, {
    NotificationSource source = NotificationSource.local,
  }) {
    final payload = event.payload;
    if (payload != null && payload.trim().isNotEmpty) {
      try {
        final parsed = FcmNotificationMessage.fromPayloadString(
          payload,
          source: source,
        );
        return event.actionId != null && parsed.action == null
            ? parsed.copyWith(action: event.actionId)
            : parsed;
      } on FcmPayloadException catch (error) {
        _getLogger().warning(
          'Malformed local notification payload; falling back to minimal model.',
          error: error,
        );
      }
    }

    return FcmNotificationMessage(
      id: event.id ?? 0,
      action: event.actionId,
      data: payload != null
          ? <String, dynamic>{'rawPayload': payload}
          : const <String, dynamic>{},
      source: source,
    );
  }

  void _ensureInitialized() {
    if (!_isInitialized()) {
      throw const FcmNotInitializedException();
    }
  }

  void _ensureLocalSupported(String operation) {
    if (!_platformInfo.supportsLocalNotifications) {
      throw FcmUnsupportedPlatformException(
        'Local notification operation "$operation" is not supported on '
        '${_platformInfo.current.name}.',
        platform: _platformInfo.current.name,
        operation: operation,
      );
    }
  }
}
