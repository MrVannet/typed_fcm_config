import 'dart:async';

import '../config/notification_config.dart';
import '../config/retry_policy.dart';
import '../core/firebase_adapters.dart';
import '../core/platform_info.dart';
import '../exceptions/fcm_config_exception.dart';
import '../interfaces/fcm_logger.dart';
import '../interfaces/token_sync_adapter.dart';
import '../utils/log_redactor.dart';
import '../utils/retry_executor.dart';

/// Manages FCM device tokens, Apple APNs readiness, Web VAPID keys,
/// token refresh events, and backend token synchronization.
class TokenService {
  /// Creates a [TokenService].
  TokenService({
    required this._messagingAdapter,
    required this._platformInfo,
    required this._isInitialized,
    required this._getConfig,
    required this._getLogger,
    required this._getSyncAdapter,
    DelayFunction? delay,
    this._redactor = const LogRedactor(),
  }) : _delay = delay ?? Future<void>.delayed;

  final FirebaseMessagingAdapter _messagingAdapter;
  final PlatformInfo _platformInfo;
  final bool Function() _isInitialized;
  final NotificationConfig Function() _getConfig;
  final FcmLogger Function() _getLogger;
  final TokenSyncAdapter? Function() _getSyncAdapter;
  final DelayFunction _delay;
  final LogRedactor _redactor;

  final StreamController<String> _tokenRefreshController =
      StreamController<String>.broadcast();
  StreamSubscription<String>? _refreshSubscription;

  String? _cachedToken;
  String? _activeUserId;

  /// Stream emitting refreshed FCM registration tokens.
  Stream<String> get onTokenRefresh => _tokenRefreshController.stream;

  /// Most recently retrieved or refreshed FCM token in this session, if any.
  String? get cachedToken => _cachedToken;

  /// Currently associated user ID set via `onUserLogin`, if any.
  String? get activeUserId => _activeUserId;

  /// Attaches the underlying Firebase `onTokenRefresh` listener.
  ///
  /// Called internally by `FCMConfig.initialize()`.
  void startListening({Future<void> Function(String newToken)? onRefreshed}) {
    unawaited(_refreshSubscription?.cancel());
    if (!_platformInfo.isFcmSupported) {
      return;
    }

    _refreshSubscription = _messagingAdapter.onTokenRefresh.listen(
      (String newToken) {
        unawaited(_handleTokenRefresh(newToken, onRefreshed: onRefreshed));
      },
      onError: (Object error, StackTrace stackTrace) {
        _getLogger().error(
          'Error emitted on FCM onTokenRefresh stream.',
          error: error,
          stackTrace: stackTrace,
        );
      },
    );
  }

  /// Retrieves the current FCM device token.
  ///
  /// - On **Web**, automatically forwards `config.webVapidKey` and
  ///   `config.webServiceWorkerScriptPath`.
  /// - On **iOS/macOS**, optionally waits for APNs token readiness before
  ///   fetching the FCM token (controlled by [waitForApnsToken]).
  /// - When [syncWithBackend] is `true`, synchronizes the retrieved token with
  ///   the configured [TokenSyncAdapter].
  Future<String> getToken({
    bool waitForApnsToken = true,
    bool syncWithBackend = false,
    String? userId,
    Map<String, Object?>? metadata,
  }) async {
    _ensureInitialized();
    _ensureSupported('getToken');

    final config = _getConfig();
    final logger = _getLogger();

    if (_platformInfo.isApple && waitForApnsToken) {
      final apnsToken = await waitForApnsReadiness();
      if (apnsToken == null) {
        logger.warning(
          'APNs token was not available within '
          '${config.apnsTokenTimeout.inMilliseconds}ms. '
          'Attempting FCM token retrieval anyway (simulators without APNs may fail).',
        );
      }
    }

    final executor = RetryExecutor(
      policy: config.retryPolicy,
      logger: logger,
      delay: _delay,
    );

    final token = await executor.execute<String>(() async {
      try {
        final result = await _messagingAdapter.getToken(
          vapidKey: _platformInfo.isWeb ? config.webVapidKey : null,
          serviceWorkerScriptPath: _platformInfo.isWeb
              ? config.webServiceWorkerScriptPath
              : null,
        );
        if (result == null || result.trim().isEmpty) {
          throw const FcmTokenException(
            'FCM registration token is currently unavailable (returned null or empty).',
            code: 'token_unavailable',
          );
        }
        return result;
      } on FcmConfigException {
        rethrow;
      } catch (error, stackTrace) {
        throw FcmTokenException(
          'Failed to retrieve FCM device token.',
          code: 'token_retrieval_failed',
          cause: error,
          stackTrace: stackTrace,
          isRetryable: RetryPolicy.isRetryableCause(error),
        );
      }
    }, operationName: 'getToken');

    _cachedToken = token;
    logger.debug('Retrieved FCM token: ${_redactor.redactToken(token)}');

    if (syncWithBackend) {
      await syncToken(
        token,
        userId: userId ?? _activeUserId,
        metadata: metadata,
      );
    }

    return token;
  }

  /// Retrieves the Apple APNs token directly (`null` on non-Apple platforms).
  Future<String?> getApnsToken() async {
    _ensureInitialized();
    if (!_platformInfo.isApple) {
      return null;
    }
    try {
      final apnsToken = await _messagingAdapter.getApnsToken();
      _getLogger().debug(
        'APNs token lookup: ${_redactor.redactToken(apnsToken)}',
      );
      return apnsToken;
    } catch (error, stackTrace) {
      throw FcmTokenException(
        'Failed to retrieve APNs token.',
        code: 'apns_token_failed',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Polls for APNs token availability on Apple platforms up to
  /// `config.apnsTokenTimeout`. Returns `null` if unavailable or on non-Apple
  /// platforms.
  Future<String?> waitForApnsReadiness({Duration? timeout}) async {
    _ensureInitialized();
    if (!_platformInfo.isApple) {
      return null;
    }

    final config = _getConfig();
    final effectiveTimeout = timeout ?? config.apnsTokenTimeout;
    final pollInterval = config.apnsTokenPollInterval;
    final stopwatch = Stopwatch()..start();

    while (true) {
      final token = await getApnsToken();
      if (token != null && token.isNotEmpty) {
        return token;
      }
      if (effectiveTimeout == Duration.zero ||
          stopwatch.elapsed >= effectiveTimeout) {
        return null;
      }
      await _delay(pollInterval);
    }
  }

  /// Synchronizes [token] with the configured [TokenSyncAdapter].
  Future<void> syncToken(
    String token, {
    String? userId,
    Map<String, Object?>? metadata,
  }) async {
    _ensureInitialized();
    final adapter = _getSyncAdapter();
    if (adapter == null) {
      _getLogger().debug(
        'No TokenSyncAdapter configured; skipping backend token sync.',
      );
      return;
    }

    final executor = RetryExecutor(
      policy: _getConfig().retryPolicy,
      logger: _getLogger(),
      delay: _delay,
    );

    await executor.execute<void>(() async {
      try {
        await adapter.syncToken(
          token,
          userId: userId ?? _activeUserId,
          metadata: metadata,
        );
      } catch (error, stackTrace) {
        throw FcmTokenException(
          'Backend token synchronization failed.',
          code: 'token_sync_failed',
          cause: error,
          stackTrace: stackTrace,
          isRetryable: RetryPolicy.isRetryableCause(error),
        );
      }
    }, operationName: 'syncToken');
  }

  /// Deletes the current FCM registration token and optionally notifies the
  /// configured [TokenSyncAdapter] to unbind it from the backend first.
  Future<void> deleteToken({bool notifyBackend = true}) async {
    _ensureInitialized();
    _ensureSupported('deleteToken');

    final logger = _getLogger();
    final adapter = _getSyncAdapter();
    final tokenToRemove = _cachedToken;

    if (notifyBackend && adapter != null && tokenToRemove != null) {
      try {
        await adapter.removeToken(tokenToRemove, userId: _activeUserId);
      } catch (error, stackTrace) {
        logger.warning(
          'Backend token removal failed before local deleteToken.',
          error: error,
          stackTrace: stackTrace,
        );
      }
    }

    final executor = RetryExecutor(
      policy: _getConfig().retryPolicy,
      logger: logger,
      delay: _delay,
    );

    await executor.execute<void>(() async {
      try {
        await _messagingAdapter.deleteToken();
      } catch (error, stackTrace) {
        throw FcmTokenException(
          'Failed to delete FCM device token.',
          code: 'token_deletion_failed',
          cause: error,
          stackTrace: stackTrace,
          isRetryable: RetryPolicy.isRetryableCause(error),
        );
      }
    }, operationName: 'deleteToken');

    _cachedToken = null;
    logger.info('Deleted FCM device token.');
  }

  /// Associates [userId] with this session, retrieves the current token, and
  /// synchronizes it with the configured [TokenSyncAdapter].
  Future<String> syncForUser(
    String userId, {
    Map<String, Object?>? metadata,
  }) async {
    _activeUserId = userId;
    return getToken(syncWithBackend: true, userId: userId, metadata: metadata);
  }

  /// Detaches the active user session and optionally deletes the local FCM
  /// registration token to prevent cross-user notification leakage.
  Future<void> clearForLogout({bool deleteToken = true}) async {
    _ensureInitialized();
    final previousUserId = _activeUserId;
    final adapter = _getSyncAdapter();

    if (deleteToken) {
      await this.deleteToken();
    } else if (adapter != null && _cachedToken != null) {
      try {
        await adapter.removeToken(_cachedToken!, userId: previousUserId);
      } catch (error, stackTrace) {
        _getLogger().warning(
          'Backend token unbind failed during logout.',
          error: error,
          stackTrace: stackTrace,
        );
      }
    }

    _activeUserId = null;
  }

  /// Cancels internal subscriptions and resets cached token state.
  Future<void> reset({bool closeStreams = false}) async {
    await _refreshSubscription?.cancel();
    _refreshSubscription = null;
    _cachedToken = null;
    _activeUserId = null;
    if (closeStreams && !_tokenRefreshController.isClosed) {
      await _tokenRefreshController.close();
    }
  }

  Future<void> _handleTokenRefresh(
    String newToken, {
    Future<void> Function(String newToken)? onRefreshed,
  }) async {
    final previousToken = _cachedToken;
    _cachedToken = newToken;
    final logger = _getLogger();

    logger.info('FCM token refreshed: ${_redactor.redactToken(newToken)}');

    if (!_tokenRefreshController.isClosed) {
      _tokenRefreshController.add(newToken);
    }

    final adapter = _getSyncAdapter();
    if (adapter != null) {
      final executor = RetryExecutor(
        policy: _getConfig().retryPolicy,
        logger: logger,
        delay: _delay,
      );
      try {
        await executor.execute<void>(() async {
          try {
            await adapter.onTokenRefresh(
              newToken,
              previousToken: previousToken,
              userId: _activeUserId,
            );
          } on FcmConfigException {
            rethrow;
          } catch (error, stackTrace) {
            throw FcmTokenException(
              'Backend token refresh synchronization failed.',
              code: 'token_refresh_sync_failed',
              cause: error,
              stackTrace: stackTrace,
              isRetryable: RetryPolicy.isRetryableCause(error),
            );
          }
        }, operationName: 'onTokenRefresh');
      } catch (error, stackTrace) {
        logger.error(
          'TokenSyncAdapter.onTokenRefresh failed.',
          error: error,
          stackTrace: stackTrace,
        );
      }
    }

    if (onRefreshed != null) {
      try {
        await onRefreshed(newToken);
      } catch (error, stackTrace) {
        logger.warning(
          'Post-token-refresh callback failed.',
          error: error,
          stackTrace: stackTrace,
        );
      }
    }
  }

  void _ensureInitialized() {
    if (!_isInitialized()) {
      throw const FcmNotInitializedException();
    }
  }

  void _ensureSupported(String operation) {
    if (!_platformInfo.isFcmSupported) {
      throw FcmUnsupportedPlatformException(
        'FCM token operation "$operation" is not supported on ${_platformInfo.current.name}.',
        platform: _platformInfo.current.name,
        operation: operation,
      );
    }
  }
}
