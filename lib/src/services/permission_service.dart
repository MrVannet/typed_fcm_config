import 'dart:async';

import '../config/notification_config.dart';
import '../core/firebase_adapters.dart';
import '../core/platform_info.dart';
import '../enums/notification_permission_status.dart';
import '../exceptions/fcm_config_exception.dart';
import '../interfaces/fcm_logger.dart';
import '../models/notification_permission_result.dart';

/// Callback invoked whenever a notification permission check or request
/// observes a new [NotificationPermissionResult].
typedef PermissionStatusCallback =
    void Function(NotificationPermissionResult result);

/// Manages notification permission queries and explicit user prompts across
/// Android 13+, iOS, macOS, and Web.
class PermissionService {
  /// Creates a [PermissionService].
  PermissionService({
    required this._messagingAdapter,
    required this._platformInfo,
    required this._isInitialized,
    required this._getConfig,
    required this._getLogger,
    this._localNotificationAdapter,
  });

  final FirebaseMessagingAdapter _messagingAdapter;
  final LocalNotificationAdapter? _localNotificationAdapter;
  final PlatformInfo _platformInfo;
  final bool Function() _isInitialized;
  final NotificationConfig Function() _getConfig;
  final FcmLogger Function() _getLogger;

  final StreamController<NotificationPermissionResult> _statusController =
      StreamController<NotificationPermissionResult>.broadcast();
  final List<PermissionStatusCallback> _callbacks =
      <PermissionStatusCallback>[];

  NotificationPermissionResult? _lastResult;

  /// Broadcast stream emitting permission results whenever status changes or
  /// permission is requested.
  Stream<NotificationPermissionResult> get onStatusChanged =>
      _statusController.stream;

  /// Last observed [NotificationPermissionResult], if queried or requested.
  NotificationPermissionResult? get lastResult => _lastResult;

  /// Registers a callback invoked when permission status updates.
  void addListener(PermissionStatusCallback callback) {
    if (!_callbacks.contains(callback)) {
      _callbacks.add(callback);
    }
  }

  /// Unregisters a previously registered permission callback.
  void removeListener(PermissionStatusCallback callback) {
    _callbacks.remove(callback);
  }

  /// Retrieves the current notification permission status without prompting
  /// the user.
  Future<NotificationPermissionResult> getStatus() async {
    _ensureInitialized();
    if (!_platformInfo.isFcmSupported) {
      return const NotificationPermissionResult.unsupported();
    }

    try {
      final settings = await _messagingAdapter.getNotificationSettings();
      final result = NotificationPermissionResult.fromFirebaseSettings(
        settings,
      );
      _notify(result);
      return result;
    } catch (error, stackTrace) {
      throw FcmPermissionException(
        'Failed to retrieve notification permission status.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Requests OS notification permissions using [options] (or the defaults in
  /// [NotificationConfig.permissionRequestOptions]).
  ///
  /// Invokes Firebase Messaging's permission API (which natively prompts for
  /// `POST_NOTIFICATIONS` on Android 13+, Apple permissions on iOS/macOS, and
  /// browser permissions on Web) without issuing duplicate OS prompts. On
  /// Android, if Firebase Messaging reports `undetermined` without prompting,
  /// falls back to the local notification plugin's Android 13+ permission
  /// prompt when local notifications are enabled.
  Future<NotificationPermissionResult> requestPermission({
    NotificationPermissionRequestOptions? options,
  }) async {
    _ensureInitialized();
    if (!_platformInfo.isFcmSupported) {
      const unsupported = NotificationPermissionResult.unsupported();
      _notify(unsupported);
      return unsupported;
    }

    final effectiveOptions = options ?? _getConfig().permissionRequestOptions;
    final logger = _getLogger();

    try {
      final settings = await _messagingAdapter.requestPermission(
        effectiveOptions,
      );
      var result = NotificationPermissionResult.fromFirebaseSettings(settings);

      // On Android, only fall back to flutter_local_notifications' runtime
      // POST_NOTIFICATIONS prompt if Firebase Messaging did not resolve the
      // permission state, preventing duplicate OS permission dialogs.
      if (_platformInfo.isAndroid &&
          result.isUndetermined &&
          _getConfig().enableLocalNotifications &&
          _localNotificationAdapter != null) {
        final androidGranted = await _localNotificationAdapter
            .requestAndroidPermission();
        if (androidGranted != null) {
          final normalizedStatus = androidGranted
              ? NotificationPermissionStatus.authorized
              : NotificationPermissionStatus.denied;
          result = NotificationPermissionResult(
            status: normalizedStatus,
            alertEnabled: androidGranted,
            badgeEnabled: result.badgeEnabled,
            soundEnabled: androidGranted,
            announcementEnabled: result.announcementEnabled,
            criticalAlertEnabled: result.criticalAlertEnabled,
            isPermanentlyDenied: result.isPermanentlyDenied,
            rawSettings: settings,
          );
        }
      }

      logger.info(
        'Notification permission resolved.',
        data: <String, Object?>{'status': result.status.name},
      );
      _notify(result);
      return result;
    } catch (error, stackTrace) {
      if (error is FcmConfigException) {
        rethrow;
      }
      throw FcmPermissionException(
        'Failed to request notification permissions.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Clears callbacks and resets cached state without closing the broadcast
  /// controller unless [closeStreams] is `true`.
  Future<void> reset({bool closeStreams = false}) async {
    _lastResult = null;
    _callbacks.clear();
    if (closeStreams && !_statusController.isClosed) {
      await _statusController.close();
    }
  }

  void _notify(NotificationPermissionResult result) {
    final changed = _lastResult != result;
    _lastResult = result;
    if (changed) {
      if (!_statusController.isClosed) {
        _statusController.add(result);
      }
      for (final callback in List<PermissionStatusCallback>.of(_callbacks)) {
        callback(result);
      }
    }
  }

  void _ensureInitialized() {
    if (!_isInitialized()) {
      throw const FcmNotInitializedException();
    }
  }
}
