import 'dart:async';

import '../config/notification_config.dart';
import '../config/retry_policy.dart';
import '../core/firebase_adapters.dart';
import '../core/platform_info.dart';
import '../exceptions/fcm_config_exception.dart';
import '../interfaces/fcm_logger.dart';
import '../interfaces/topic_backend_adapter.dart';
import '../interfaces/topic_subscription_store.dart';
import '../models/topic_models.dart';
import '../utils/retry_executor.dart';
import '../utils/topic_validator.dart';
import 'token_service.dart';

/// Manages Firebase Cloud Messaging topic subscriptions with validation,
/// environment/prefix scoping, retry handling, optional persistence, and
/// clear separation between **desired** and **server-confirmed** state.
///
/// Security note: Topics are broadcast channels and MUST NOT be used as an
/// authorization mechanism for private or user-restricted data.
class TopicService {
  /// Creates a [TopicService].
  TopicService({
    required this._messagingAdapter,
    required this._tokenService,
    required this._platformInfo,
    required this._isInitialized,
    required this._getConfig,
    required this._getLogger,
    required this._getStore,
    required this._getBackendAdapter,
    DelayFunction? delay,
  }) : _delay = delay ?? Future<void>.delayed;

  final FirebaseMessagingAdapter _messagingAdapter;
  final TokenService _tokenService;
  final PlatformInfo _platformInfo;
  final bool Function() _isInitialized;
  final NotificationConfig Function() _getConfig;
  final FcmLogger Function() _getLogger;
  final TopicSubscriptionStore Function() _getStore;
  final TopicBackendAdapter? Function() _getBackendAdapter;
  final DelayFunction _delay;

  final Set<String> _desiredTopics = <String>{};
  final Set<String> _confirmedTopics = <String>{};

  /// Unmodifiable set of locally tracked **desired** resolved topic names.
  Set<String> get desiredTopics => Set<String>.unmodifiable(_desiredTopics);

  /// Unmodifiable set of **server-confirmed** resolved topic names for the
  /// active session.
  Set<String> get confirmedTopics => Set<String>.unmodifiable(_confirmedTopics);

  /// Current [TopicSubscriptionState] distinguishing desired from confirmed
  /// subscriptions.
  TopicSubscriptionState get state => TopicSubscriptionState(
    desiredTopics: _desiredTopics,
    confirmedTopics: _confirmedTopics,
  );

  /// Resolves [topic] using the active configuration's `topicPrefix` and
  /// `prefixTopicsWithEnvironment` settings.
  String resolveTopicName(String topic) => _getConfig().resolveTopicName(topic);

  /// Restores locally persisted desired topics from [TopicSubscriptionStore]
  /// into memory (without falsely marking them as server-confirmed).
  Future<Set<String>> restoreDesiredTopics() async {
    _ensureInitialized();
    final loaded = await _getStore().loadDesiredTopics();
    _desiredTopics.addAll(loaded);
    return desiredTopics;
  }

  /// Records `config.defaultTopics` in [desiredTopics] and persists them
  /// without waiting for server confirmation.
  ///
  /// Used during non-blocking initialization so [desiredTopics] reflects
  /// configured defaults immediately before background server confirmation
  /// finishes.
  Future<void> registerDefaultTopicsAsDesired() async {
    _ensureInitialized();
    final defaultTopics = _getConfig().defaultTopics;
    if (defaultTopics.isEmpty) {
      return;
    }
    var changed = false;
    for (final rawTopic in defaultTopics) {
      final resolved = _resolveAndValidate(rawTopic);
      if (_desiredTopics.add(resolved)) {
        changed = true;
      }
    }
    if (changed) {
      await _persistDesiredTopics();
    }
  }

  /// Subscribes to a single [topic].
  ///
  /// Returns the resolved topic name (after applying configured prefixes).
  /// Persists the topic in `desiredTopics` before attempting server
  /// confirmation, and marks it in `confirmedTopics` only upon success.
  Future<String> subscribe(String topic) => _subscribeSingle(topic);

  Future<String> _subscribeSingle(
    String topic, {
    bool waitForApns = true,
  }) async {
    _ensureInitialized();
    final resolved = _resolveAndValidate(topic);

    _desiredTopics.add(resolved);
    await _persistDesiredTopics();

    await _subscribeServer(resolved, waitForApns: waitForApns);
    _confirmedTopics.add(resolved);
    _getLogger().info(
      'Subscribed to FCM topic.',
      data: <String, Object?>{'topic': resolved},
    );
    return resolved;
  }

  /// Unsubscribes from a single [topic].
  ///
  /// Returns the resolved topic name. Removes the topic from `desiredTopics`
  /// and `confirmedTopics` upon server confirmation.
  Future<String> unsubscribe(String topic) async {
    _ensureInitialized();
    final resolved = _resolveAndValidate(topic);

    _desiredTopics.remove(resolved);
    await _persistDesiredTopics();

    await _unsubscribeServer(resolved);
    _confirmedTopics.remove(resolved);
    _getLogger().info(
      'Unsubscribed from FCM topic.',
      data: <String, Object?>{'topic': resolved},
    );
    return resolved;
  }

  /// Subscribes to all [topics], continuing across individual failures and
  /// reporting every success and failure in the returned [TopicBatchResult].
  Future<TopicBatchResult> subscribeAll(Iterable<String> topics) async {
    _ensureInitialized();
    final topicList = topics.toList(growable: false);
    if (topicList.isEmpty) {
      return const TopicBatchResult.empty();
    }

    // Wait for Apple APNs readiness at most once per batch rather than once
    // per topic, preventing N * apnsTokenTimeout stalls on simulators or cold
    // starts.
    if (_platformInfo.isApple &&
        _platformInfo.supportsClientTopicSubscription) {
      await _tokenService.waitForApnsReadiness();
    }

    final succeeded = <String>[];
    final failures = <TopicOperationFailure>[];

    for (final rawTopic in topicList) {
      final resolved = resolveTopicName(rawTopic);
      try {
        final confirmedTopic = await _subscribeSingle(
          rawTopic,
          waitForApns: false,
        );
        succeeded.add(confirmedTopic);
      } on FcmConfigException catch (error) {
        failures.add(
          TopicOperationFailure(
            topic: rawTopic,
            resolvedTopic: resolved,
            error: error,
          ),
        );
      }
    }

    return TopicBatchResult(succeeded: succeeded, failures: failures);
  }

  /// Unsubscribes from all [topics], continuing across individual failures and
  /// reporting every outcome in [TopicBatchResult].
  Future<TopicBatchResult> unsubscribeAll(Iterable<String> topics) async {
    _ensureInitialized();
    final succeeded = <String>[];
    final failures = <TopicOperationFailure>[];

    for (final rawTopic in topics) {
      final resolved = resolveTopicName(rawTopic);
      try {
        final removedTopic = await unsubscribe(rawTopic);
        succeeded.add(removedTopic);
      } on FcmConfigException catch (error) {
        failures.add(
          TopicOperationFailure(
            topic: rawTopic,
            resolvedTopic: resolved,
            error: error,
          ),
        );
      }
    }

    return TopicBatchResult(succeeded: succeeded, failures: failures);
  }

  /// Subscribes to `config.defaultTopics`.
  ///
  /// To also reconcile previously persisted desired topics restored from
  /// [TopicSubscriptionStore], call [syncDesiredTopics].
  Future<TopicBatchResult> subscribeDefaultTopics() async {
    _ensureInitialized();
    final defaultTopics = _getConfig().defaultTopics;
    if (defaultTopics.isEmpty) {
      return const TopicBatchResult.empty();
    }
    return subscribeAll(defaultTopics);
  }

  /// Reconciles all locally tracked [desiredTopics] with FCM (or the
  /// configured [TopicBackendAdapter]), useful after token refresh, network
  /// recovery, or user session changes.
  Future<TopicBatchResult> syncDesiredTopics() async {
    _ensureInitialized();
    final snapshot = List<String>.of(_desiredTopics);
    if (snapshot.isEmpty) {
      return const TopicBatchResult.empty();
    }

    if (_platformInfo.isApple &&
        _platformInfo.supportsClientTopicSubscription) {
      await _tokenService.waitForApnsReadiness();
    }

    final succeeded = <String>[];
    final failures = <TopicOperationFailure>[];

    for (final resolvedTopic in snapshot) {
      try {
        TopicValidator.validate(resolvedTopic);
        await _subscribeServer(resolvedTopic, waitForApns: false);
        _confirmedTopics.add(resolvedTopic);
        succeeded.add(resolvedTopic);
      } on FcmConfigException catch (error) {
        failures.add(
          TopicOperationFailure(
            topic: resolvedTopic,
            resolvedTopic: resolvedTopic,
            error: error,
          ),
        );
      }
    }

    return TopicBatchResult(succeeded: succeeded, failures: failures);
  }

  /// Unsubscribes from all tracked desired/confirmed topics and clears
  /// persisted subscriptions (typically used during user logout).
  ///
  /// Unsubscribes already-resolved topic names directly without re-applying
  /// configured prefixes so topics restored from a previous prefix or
  /// environment are cleaned up accurately.
  Future<TopicBatchResult> clearAllSubscriptions() async {
    _ensureInitialized();
    final allTracked = <String>{..._desiredTopics, ..._confirmedTopics};
    final succeeded = <String>[];
    final failures = <TopicOperationFailure>[];

    for (final resolvedTopic in allTracked) {
      try {
        TopicValidator.validate(resolvedTopic);
        await _unsubscribeServer(resolvedTopic);
        succeeded.add(resolvedTopic);
      } on FcmConfigException catch (error) {
        failures.add(
          TopicOperationFailure(
            topic: resolvedTopic,
            resolvedTopic: resolvedTopic,
            error: error,
          ),
        );
      }
    }

    _desiredTopics.clear();
    _confirmedTopics.clear();
    await _getStore().clear();
    return TopicBatchResult(succeeded: succeeded, failures: failures);
  }

  /// Clears in-memory tracking without invoking remote unsubscribe calls.
  void reset() {
    _desiredTopics.clear();
    _confirmedTopics.clear();
  }

  String _resolveAndValidate(String rawTopic) {
    final resolved = resolveTopicName(rawTopic);
    TopicValidator.validate(resolved);
    return resolved;
  }

  Future<void> _subscribeServer(
    String resolvedTopic, {
    bool waitForApns = true,
  }) async {
    _ensureFcmSupported('subscribeToTopic');

    final config = _getConfig();
    final logger = _getLogger();
    final executor = RetryExecutor(
      policy: config.retryPolicy,
      logger: logger,
      delay: _delay,
    );

    if (_platformInfo.supportsClientTopicSubscription) {
      if (waitForApns && _platformInfo.isApple) {
        await _tokenService.waitForApnsReadiness();
      }
      await executor.execute<void>(() async {
        try {
          await _messagingAdapter.subscribeToTopic(resolvedTopic);
        } on FcmConfigException {
          rethrow;
        } catch (error, stackTrace) {
          throw FcmTopicException(
            'Failed to subscribe to topic "$resolvedTopic".',
            topic: resolvedTopic,
            code: 'topic_subscribe_failed',
            cause: error,
            stackTrace: stackTrace,
            isRetryable: RetryPolicy.isRetryableCause(error),
          );
        }
      }, operationName: 'subscribe($resolvedTopic)');
      return;
    }

    final backendAdapter = _getBackendAdapter();
    if (backendAdapter == null) {
      throw FcmUnsupportedPlatformException(
        'Client-side topic subscription is not supported on ${_platformInfo.current.name}. '
        'Provide a TopicBackendAdapter to manage topic subscriptions via your backend.',
        platform: _platformInfo.current.name,
        operation: 'subscribeToTopic',
      );
    }

    final token = await _tokenService.getToken(waitForApnsToken: false);
    await executor.execute<void>(() async {
      try {
        await backendAdapter.subscribe(token: token, topic: resolvedTopic);
      } on FcmConfigException {
        rethrow;
      } catch (error, stackTrace) {
        throw FcmTopicException(
          'Backend topic subscription failed for "$resolvedTopic".',
          topic: resolvedTopic,
          code: 'backend_topic_subscribe_failed',
          cause: error,
          stackTrace: stackTrace,
          isRetryable: RetryPolicy.isRetryableCause(error),
        );
      }
    }, operationName: 'backend.subscribe($resolvedTopic)');
  }

  Future<void> _unsubscribeServer(String resolvedTopic) async {
    _ensureFcmSupported('unsubscribeFromTopic');

    final config = _getConfig();
    final logger = _getLogger();
    final executor = RetryExecutor(
      policy: config.retryPolicy,
      logger: logger,
      delay: _delay,
    );

    if (_platformInfo.supportsClientTopicSubscription) {
      await executor.execute<void>(() async {
        try {
          await _messagingAdapter.unsubscribeFromTopic(resolvedTopic);
        } on FcmConfigException {
          rethrow;
        } catch (error, stackTrace) {
          throw FcmTopicException(
            'Failed to unsubscribe from topic "$resolvedTopic".',
            topic: resolvedTopic,
            code: 'topic_unsubscribe_failed',
            cause: error,
            stackTrace: stackTrace,
            isRetryable: RetryPolicy.isRetryableCause(error),
          );
        }
      }, operationName: 'unsubscribe($resolvedTopic)');
      return;
    }

    final backendAdapter = _getBackendAdapter();
    if (backendAdapter == null) {
      throw FcmUnsupportedPlatformException(
        'Client-side topic unsubscription is not supported on ${_platformInfo.current.name}. '
        'Provide a TopicBackendAdapter to manage topic subscriptions via your backend.',
        platform: _platformInfo.current.name,
        operation: 'unsubscribeFromTopic',
      );
    }

    final token = await _tokenService.getToken(waitForApnsToken: false);
    await executor.execute<void>(() async {
      try {
        await backendAdapter.unsubscribe(token: token, topic: resolvedTopic);
      } on FcmConfigException {
        rethrow;
      } catch (error, stackTrace) {
        throw FcmTopicException(
          'Backend topic unsubscription failed for "$resolvedTopic".',
          topic: resolvedTopic,
          code: 'backend_topic_unsubscribe_failed',
          cause: error,
          stackTrace: stackTrace,
          isRetryable: RetryPolicy.isRetryableCause(error),
        );
      }
    }, operationName: 'backend.unsubscribe($resolvedTopic)');
  }

  Future<void> _persistDesiredTopics() async {
    try {
      await _getStore().saveDesiredTopics(_desiredTopics);
    } catch (error, stackTrace) {
      _getLogger().warning(
        'Failed to persist desired topic subscriptions.',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  void _ensureInitialized() {
    if (!_isInitialized()) {
      throw const FcmNotInitializedException();
    }
  }

  void _ensureFcmSupported(String operation) {
    if (!_platformInfo.isFcmSupported) {
      throw FcmUnsupportedPlatformException(
        'FCM topic operation "$operation" is not supported on ${_platformInfo.current.name}.',
        platform: _platformInfo.current.name,
        operation: operation,
      );
    }
  }
}
