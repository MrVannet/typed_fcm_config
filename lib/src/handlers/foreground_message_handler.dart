import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';

import '../config/notification_config.dart';
import '../core/platform_info.dart';
import '../enums/notification_source.dart';
import '../interfaces/fcm_logger.dart';
import '../models/fcm_notification_message.dart';
import '../services/local_notification_service.dart';
import '../utils/deduplication_cache.dart';

/// Custom callback invoked when a foreground FCM message arrives.
typedef ForegroundMessageCallback =
    FutureOr<void> Function(FcmNotificationMessage message);

/// Processes incoming foreground FCM messages: parses payloads, prevents
/// duplicate presentations, runs custom callbacks, and optionally displays
/// local notifications.
class ForegroundMessageHandler {
  /// Creates a [ForegroundMessageHandler].
  ForegroundMessageHandler({
    required this._localNotificationService,
    required this._platformInfo,
    required this._getConfig,
    required this._getLogger,
    required this._emitMessage,
    DeduplicationCache? presentationCache,
  }) : _presentationCache = presentationCache ?? DeduplicationCache();

  final LocalNotificationService _localNotificationService;
  final PlatformInfo _platformInfo;
  final NotificationConfig Function() _getConfig;
  final FcmLogger Function() _getLogger;
  final void Function(FcmNotificationMessage message) _emitMessage;
  DeduplicationCache _presentationCache;

  final List<ForegroundMessageCallback> _callbacks =
      <ForegroundMessageCallback>[];

  /// Configures deduplication cache parameters (called during initialize).
  void configureCache({required int maxEntries, required Duration ttl}) {
    _presentationCache = DeduplicationCache(maxEntries: maxEntries, ttl: ttl);
  }

  /// Registers a custom foreground callback.
  void addCallback(ForegroundMessageCallback callback) {
    if (!_callbacks.contains(callback)) {
      _callbacks.add(callback);
    }
  }

  /// Unregisters a previously registered foreground callback.
  void removeCallback(ForegroundMessageCallback callback) {
    _callbacks.remove(callback);
  }

  /// Handles an incoming foreground [RemoteMessage].
  ///
  /// Returns the parsed [FcmNotificationMessage], or `null` if suppressed as a
  /// duplicate event.
  Future<FcmNotificationMessage?> handleRemoteMessage(
    RemoteMessage remoteMessage,
  ) async {
    final message = FcmNotificationMessage.fromRemoteMessage(
      remoteMessage,
      source: NotificationSource.foreground,
    );
    return handleMessage(message);
  }

  /// Handles a parsed foreground [FcmNotificationMessage].
  Future<FcmNotificationMessage?> handleMessage(
    FcmNotificationMessage message,
  ) async {
    final logger = _getLogger();
    final isNew = _presentationCache.addIfAbsent(message.deduplicationKey);
    if (!isNew) {
      logger.debug(
        'Suppressed duplicate foreground notification.',
        data: <String, Object?>{
          'messageId': message.messageId,
          'id': message.id,
        },
      );
      return null;
    }

    logger.debug(
      'Received foreground notification.',
      data: <String, Object?>{
        'id': message.id,
        'messageId': message.messageId,
        'type': message.type.value,
      },
    );

    _emitMessage(message);

    for (final callback in List<ForegroundMessageCallback>.of(_callbacks)) {
      try {
        await callback(message);
      } catch (error, stackTrace) {
        logger.error(
          'Custom foreground notification callback threw an error.',
          error: error,
          stackTrace: stackTrace,
        );
      }
    }

    final config = _getConfig();
    final presentation = config.foregroundPresentation;
    final appleNativeAlertEnabled =
        _platformInfo.isApple && presentation.presentAlertOnApple;

    // Prevent duplicate presentation on Apple platforms when native OS
    // foreground alert presentation is already enabled.
    if (config.enableLocalNotifications &&
        !appleNativeAlertEnabled &&
        presentation.shouldShowLocalNotification(message)) {
      try {
        await _localNotificationService.show(message);
      } catch (error, stackTrace) {
        logger.error(
          'Failed to display local notification for foreground message.',
          error: error,
          stackTrace: stackTrace,
        );
      }
    }

    return message;
  }

  /// Clears callbacks and deduplication state.
  void reset() {
    _callbacks.clear();
    _presentationCache.clear();
  }
}
