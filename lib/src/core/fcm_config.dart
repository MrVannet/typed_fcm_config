import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import '../config/flavor_config_adapter.dart';
import '../config/notification_config.dart';
import '../enums/initialization_status.dart';
import '../enums/notification_source.dart';
import '../exceptions/fcm_config_exception.dart';
import '../handlers/background_message_handler.dart';
import '../handlers/foreground_message_handler.dart';
import '../handlers/notification_navigation_coordinator.dart';
import '../interfaces/fcm_logger.dart';
import '../interfaces/notification_navigator.dart';
import '../interfaces/token_sync_adapter.dart';
import '../interfaces/topic_backend_adapter.dart';
import '../interfaces/topic_subscription_store.dart';
import '../models/fcm_notification_message.dart';
import '../models/topic_models.dart';
import '../services/local_notification_service.dart';
import '../services/permission_service.dart';
import '../services/token_service.dart';
import '../services/topic_service.dart';
import '../utils/default_fcm_logger.dart';
import '../utils/retry_executor.dart';
import 'firebase_adapters.dart';
import 'firebase_initializer.dart';
import 'initialization_state.dart';
import 'platform_info.dart';

/// Main facade for the `typed_fcm_config` package.
///
/// Use [FCMConfig.instance] for convenient global access, or construct an
/// isolated [FCMConfig] instance with custom injected adapters for dependency
/// injection containers (`get_it`, `riverpod`, `provider`) and unit testing.
class FCMConfig {
  /// Creates an isolated [FCMConfig] instance with optional injected adapters.
  FCMConfig({
    FirebaseCoreAdapter? coreAdapter,
    FirebaseMessagingAdapter? messagingAdapter,
    LocalNotificationAdapter? localNotificationAdapter,
    PlatformInfo? platformInfo,
    DelayFunction? delay,
  }) : _coreAdapter = coreAdapter ?? const DefaultFirebaseCoreAdapter(),
       _messagingAdapter =
           messagingAdapter ?? DefaultFirebaseMessagingAdapter(),
       _localNotificationAdapter =
           localNotificationAdapter ?? DefaultLocalNotificationAdapter(),
       _platformInfo = platformInfo ?? const PlatformInfo.current(),
       _delay = delay ?? Future<void>.delayed {
    _permissions = PermissionService(
      messagingAdapter: _messagingAdapter,
      localNotificationAdapter: _localNotificationAdapter,
      platformInfo: _platformInfo,
      isInitialized: () => _state.isInitialized,
      getConfig: () => _config,
      getLogger: () => _logger,
    );

    _tokens = TokenService(
      messagingAdapter: _messagingAdapter,
      platformInfo: _platformInfo,
      isInitialized: () => _state.isInitialized,
      getConfig: () => _config,
      getLogger: () => _logger,
      getSyncAdapter: () => _tokenSyncAdapter,
      delay: _delay,
    );

    _topics = TopicService(
      messagingAdapter: _messagingAdapter,
      tokenService: _tokens,
      platformInfo: _platformInfo,
      isInitialized: () => _state.isInitialized,
      getConfig: () => _config,
      getLogger: () => _logger,
      getStore: () => _topicStore,
      getBackendAdapter: () => _topicBackendAdapter,
      delay: _delay,
    );

    _localNotifications = LocalNotificationService(
      adapter: _localNotificationAdapter,
      platformInfo: _platformInfo,
      isInitialized: () => _state.isInitialized,
      getConfig: () => _config,
      getLogger: () => _logger,
    );

    _foregroundHandler = ForegroundMessageHandler(
      localNotificationService: _localNotifications,
      platformInfo: _platformInfo,
      getConfig: () => _config,
      getLogger: () => _logger,
      emitMessage: (FcmNotificationMessage message) {
        if (!_onMessageController.isClosed) {
          _onMessageController.add(message);
        }
      },
    );

    _onNotificationOpenedController =
        StreamController<FcmNotificationMessage>.broadcast(
          onListen: _flushBufferedOpenedMessages,
        );

    _navigation = NotificationNavigationCoordinator(
      getConfig: () => _config,
      getLogger: () => _logger,
      emitOpened: _emitNotificationOpened,
    );
  }

  static final FCMConfig _instance = FCMConfig();

  /// Shared singleton instance for straightforward application integration.
  static FCMConfig get instance => _instance;

  final FirebaseCoreAdapter _coreAdapter;
  final FirebaseMessagingAdapter _messagingAdapter;
  final LocalNotificationAdapter _localNotificationAdapter;
  final PlatformInfo _platformInfo;
  final DelayFunction _delay;

  late final PermissionService _permissions;
  late final TokenService _tokens;
  late final TopicService _topics;
  late final LocalNotificationService _localNotifications;
  late final ForegroundMessageHandler _foregroundHandler;
  late final NotificationNavigationCoordinator _navigation;

  final StreamController<FcmNotificationMessage> _onMessageController =
      StreamController<FcmNotificationMessage>.broadcast();
  late final StreamController<FcmNotificationMessage>
  _onNotificationOpenedController;
  final StreamController<InitializationState> _stateController =
      StreamController<InitializationState>.broadcast();

  static const int _maxBufferedOpenedMessages = 20;
  final List<FcmNotificationMessage> _bufferedOpenedMessages =
      <FcmNotificationMessage>[];
  bool _isFlushScheduled = false;
  FcmNotificationMessage? _initialMessage;

  StreamSubscription<RemoteMessage>? _onMessageSub;
  StreamSubscription<RemoteMessage>? _onMessageOpenedAppSub;

  NotificationConfig _config = const NotificationConfig();
  FcmLogger _logger = DefaultFcmLogger();
  TokenSyncAdapter? _tokenSyncAdapter;
  TopicBackendAdapter? _topicBackendAdapter;
  TopicSubscriptionStore _topicStore = InMemoryTopicSubscriptionStore();

  InitializationState _state = InitializationState.uninitialized;
  Future<void>? _inFlightInit;
  bool _isPermanentlyClosed = false;

  /// Current [InitializationState] snapshot.
  InitializationState get state => _state;

  /// Stream of [InitializationState] transitions.
  Stream<InitializationState> get onStateChanged => _stateController.stream;

  /// Whether [FCMConfig] has been initialized successfully.
  bool get isInitialized => _state.isInitialized;

  /// Active [NotificationConfig].
  NotificationConfig get config => _config;

  /// Platform capability descriptor for the current runtime.
  PlatformInfo get platform => _platformInfo;

  /// FCM device token management service.
  TokenService get tokens => _tokens;

  /// FCM topic subscription management service.
  TopicService get topics => _topics;

  /// Notification permission management service.
  PermissionService get permissions => _permissions;

  /// Local notification management service.
  LocalNotificationService get localNotifications => _localNotifications;

  /// Framework-independent notification navigation coordinator.
  NotificationNavigationCoordinator get navigation => _navigation;

  /// Stream emitting incoming foreground notifications.
  Stream<FcmNotificationMessage> get onMessage => _onMessageController.stream;

  /// Stream emitting notifications that were tapped/opened from terminated,
  /// background, or local notification states.
  ///
  /// Any notification-open event (including a cold-start launch notification)
  /// that occurred before the first listener attached is buffered and replayed
  /// automatically when a listener subscribes.
  Stream<FcmNotificationMessage> get onNotificationOpened =>
      _onNotificationOpenedController.stream;

  /// The terminated-state launch notification inspected during [initialize],
  /// if the app was opened from a push or local notification tap.
  FcmNotificationMessage? get initialMessage => _initialMessage;

  /// Initializes Firebase, local notifications, listeners, permissions (if
  /// explicitly configured), and default topics.
  ///
  /// Safe to call repeatedly and concurrently:
  /// - Repeated calls after successful initialization are idempotent no-ops.
  /// - Concurrent calls await the same in-flight initialization [Future].
  /// - Failed attempts reset the in-flight guard and transition to
  ///   [InitializationStatus.failed] so subsequent calls can recover cleanly.
  Future<void> initialize({
    FirebaseOptions? options,
    NotificationConfig config = const NotificationConfig(),
    FcmLogger? logger,
    TokenSyncAdapter? tokenSyncAdapter,
    TopicBackendAdapter? topicBackendAdapter,
    TopicSubscriptionStore? topicSubscriptionStore,
    NotificationNavigator? navigator,
    NotificationRouteResolver? routeResolver,
    ForegroundMessageCallback? onForegroundMessage,
    BackgroundMessageHandler? onBackgroundMessage,
    DidReceiveBackgroundNotificationResponseCallback?
    onBackgroundLocalNotificationTap,
    LocalNotificationDetailsBuilder? notificationDetailsBuilder,
  }) async {
    if (_isPermanentlyClosed) {
      throw const FcmInitializationException(
        'This FCMConfig instance has closed streams and cannot be reused.',
        code: 'instance_closed',
      );
    }

    if (_state.isInitialized) {
      _logger.debug('FCMConfig.initialize() skipped: already initialized.');
      return;
    }

    final existingInFlight = _inFlightInit;
    if (existingInFlight != null) {
      return existingInFlight;
    }

    final future = _runInitialization(
      options: options,
      config: config,
      logger: logger,
      tokenSyncAdapter: tokenSyncAdapter,
      topicBackendAdapter: topicBackendAdapter,
      topicSubscriptionStore: topicSubscriptionStore,
      navigator: navigator,
      routeResolver: routeResolver,
      onForegroundMessage: onForegroundMessage,
      onBackgroundMessage: onBackgroundMessage,
      onBackgroundLocalNotificationTap: onBackgroundLocalNotificationTap,
      notificationDetailsBuilder: notificationDetailsBuilder,
    );
    _inFlightInit = future;

    try {
      await future;
    } finally {
      if (identical(_inFlightInit, future)) {
        _inFlightInit = null;
      }
    }
  }

  /// Convenience initializer that resolves configuration and adapters from an
  /// [FcmFlavorProvider] (e.g. integrating with an external `flavor_config`
  /// package).
  Future<void> initializeFromFlavor({
    required FcmFlavorProvider flavorProvider,
    FcmLogger? logger,
    TopicSubscriptionStore? topicSubscriptionStore,
    NotificationNavigator? navigator,
    NotificationRouteResolver? routeResolver,
    ForegroundMessageCallback? onForegroundMessage,
    BackgroundMessageHandler? onBackgroundMessage,
    DidReceiveBackgroundNotificationResponseCallback?
    onBackgroundLocalNotificationTap,
    LocalNotificationDetailsBuilder? notificationDetailsBuilder,
  }) {
    final profile = flavorProvider.resolveProfile();
    return initialize(
      options: profile.firebaseOptions,
      config: profile.config,
      logger: logger,
      tokenSyncAdapter: profile.tokenSyncAdapter,
      topicBackendAdapter: profile.topicBackendAdapter,
      topicSubscriptionStore: topicSubscriptionStore,
      navigator: navigator,
      routeResolver: routeResolver,
      onForegroundMessage: onForegroundMessage,
      onBackgroundMessage: onBackgroundMessage,
      onBackgroundLocalNotificationTap: onBackgroundLocalNotificationTap,
      notificationDetailsBuilder: notificationDetailsBuilder,
    );
  }

  /// Registers a custom foreground notification callback.
  void addForegroundMessageListener(ForegroundMessageCallback callback) =>
      _foregroundHandler.addCallback(callback);

  /// Removes a previously registered foreground notification callback.
  void removeForegroundMessageListener(ForegroundMessageCallback callback) =>
      _foregroundHandler.removeCallback(callback);

  /// Registers a top-level `@pragma('vm:entry-point')` background message
  /// handler with Firebase Messaging.
  void registerBackgroundHandler(BackgroundMessageHandler handler) {
    BackgroundMessageSupport.registerHandler(
      handler,
      messagingAdapter: _messagingAdapter,
    );
  }

  /// Coordinates user login lifecycle: binds [userId], syncs the FCM token
  /// with the backend adapter, and optionally reconciles desired topics.
  Future<String> onUserLogin(
    String userId, {
    Map<String, Object?>? metadata,
    bool syncTopics = true,
  }) async {
    _ensureInitialized();
    final token = await _tokens.syncForUser(userId, metadata: metadata);
    if (syncTopics && _topics.desiredTopics.isNotEmpty) {
      await _topics.syncDesiredTopics();
    }
    return token;
  }

  /// Coordinates user logout lifecycle: unbinds/deletes the FCM token and
  /// optionally clears user topic subscriptions to protect subsequent users on
  /// shared devices.
  Future<TopicBatchResult?> onUserLogout({
    bool deleteToken = true,
    bool clearTopicSubscriptions = false,
  }) async {
    _ensureInitialized();
    TopicBatchResult? topicResult;
    if (clearTopicSubscriptions) {
      topicResult = await _topics.clearAllSubscriptions();
    }
    await _tokens.clearForLogout(deleteToken: deleteToken);
    return topicResult;
  }

  /// Cancels active stream subscriptions and resets internal state.
  ///
  /// Set [closeStreams] to `true` only when discarding a non-singleton
  /// instance permanently. Keeping [closeStreams] `false` allows safe
  /// re-initialization (e.g. across app resets or tests).
  Future<void> dispose({bool closeStreams = false}) async {
    await _onMessageSub?.cancel();
    _onMessageSub = null;
    await _onMessageOpenedAppSub?.cancel();
    _onMessageOpenedAppSub = null;

    await _tokens.reset(closeStreams: closeStreams);
    await _permissions.reset(closeStreams: closeStreams);
    _topics.reset();
    _localNotifications.reset();
    _foregroundHandler.reset();
    _navigation.reset();

    _tokenSyncAdapter = null;
    _topicBackendAdapter = null;
    _inFlightInit = null;
    _bufferedOpenedMessages.clear();
    _isFlushScheduled = false;
    _initialMessage = null;

    _setState(const InitializationState(status: InitializationStatus.disposed));

    if (closeStreams) {
      _isPermanentlyClosed = true;
      if (!_onMessageController.isClosed) {
        await _onMessageController.close();
      }
      if (!_onNotificationOpenedController.isClosed) {
        await _onNotificationOpenedController.close();
      }
      if (!_stateController.isClosed) {
        await _stateController.close();
      }
    }
  }

  Future<void> _runInitialization({
    required FirebaseOptions? options,
    required NotificationConfig config,
    required FcmLogger? logger,
    required TokenSyncAdapter? tokenSyncAdapter,
    required TopicBackendAdapter? topicBackendAdapter,
    required TopicSubscriptionStore? topicSubscriptionStore,
    required NotificationNavigator? navigator,
    required NotificationRouteResolver? routeResolver,
    required ForegroundMessageCallback? onForegroundMessage,
    required BackgroundMessageHandler? onBackgroundMessage,
    required DidReceiveBackgroundNotificationResponseCallback?
    onBackgroundLocalNotificationTap,
    required LocalNotificationDetailsBuilder? notificationDetailsBuilder,
  }) async {
    try {
      // Fail fast on invalid configuration before performing any side effects.
      config.validate();

      _config = config;
      _logger =
          logger ??
          DefaultFcmLogger(
            enabled: config.enableLogging,
            minLevel: config.minLogLevel,
          );
      _tokenSyncAdapter = tokenSyncAdapter;
      _topicBackendAdapter = topicBackendAdapter;
      _topicStore = topicSubscriptionStore ?? InMemoryTopicSubscriptionStore();

      _setState(
        const InitializationState(status: InitializationStatus.initializing),
      );

      final firebaseInitializer = FirebaseInitializer(
        coreAdapter: _coreAdapter,
        platformInfo: _platformInfo,
        logger: _logger,
      );
      final firebaseResult = await firebaseInitializer.ensureInitialized(
        options: options,
      );

      final supported = await _messagingAdapter.isSupported();
      if (!supported) {
        throw FcmUnsupportedPlatformException(
          'Firebase Messaging reported that this runtime environment is not supported.',
          platform: _platformInfo.current.name,
          operation: 'initialize',
        );
      }

      if (onBackgroundMessage != null) {
        _messagingAdapter.registerBackgroundHandler(onBackgroundMessage);
      }

      _foregroundHandler.configureCache(
        maxEntries: config.deduplicationCacheSize,
        ttl: config.deduplicationTtl,
      );
      _navigation.configureCache(
        maxEntries: config.deduplicationCacheSize,
        ttl: config.deduplicationTtl,
      );
      if (navigator != null) {
        _navigation.setNavigator(navigator);
      }
      if (routeResolver != null) {
        _navigation.setRouteResolver(routeResolver);
      }
      if (onForegroundMessage != null) {
        _foregroundHandler.addCallback(onForegroundMessage);
      }

      // Configure Apple foreground presentation options explicitly to avoid
      // unintended persistent flags and duplicate alerts.
      if (_platformInfo.isApple) {
        final fp = config.foregroundPresentation;
        await _messagingAdapter.setForegroundNotificationPresentationOptions(
          alert: fp.presentAlertOnApple,
          badge: fp.presentBadgeOnApple,
          sound: fp.presentSoundOnApple,
        );
      }

      if (notificationDetailsBuilder != null) {
        _localNotifications.setDetailsBuilder(notificationDetailsBuilder);
      }
      await _localNotifications.initializeInternal(
        onTap: (FcmNotificationMessage message) {
          unawaited(_navigation.handleNotificationOpened(message));
        },
        onBackgroundTap: onBackgroundLocalNotificationTap,
      );

      // Attach FCM listeners once.
      await _attachListeners();

      // Transition to initialized before executing optional post-init steps
      // (permissions, initial messages, default topics) that rely on services.
      _setState(
        InitializationState(
          status: InitializationStatus.initialized,
          initializedAt: DateTime.now().toUtc(),
          reusedExistingFirebaseApp: firebaseResult.reusedExistingApp,
        ),
      );

      // Only request notification permissions when explicitly opted in.
      if (config.requestPermission) {
        try {
          await _permissions.requestPermission(
            options: config.permissionRequestOptions,
          );
        } catch (error, stackTrace) {
          _logger.warning(
            'Optional permission request during initialize() failed.',
            error: error,
            stackTrace: stackTrace,
          );
        }
      }

      // Restore persisted desired topics and subscribe default topics.
      await _topics.restoreDesiredTopics();
      if (config.subscribeDefaultTopicsOnInit &&
          config.defaultTopics.isNotEmpty) {
        await _topics.registerDefaultTopicsAsDesired();
        final canManageTopics =
            _platformInfo.supportsClientTopicSubscription ||
            _topicBackendAdapter != null;
        if (canManageTopics) {
          if (config.awaitDefaultTopicsOnInit) {
            await _subscribeDefaultTopicsSafe();
          } else {
            unawaited(_subscribeDefaultTopicsSafe());
          }
        } else {
          _logger.debug(
            'Skipping default topic subscriptions on ${_platformInfo.current.name} '
            '(no client topic support or TopicBackendAdapter configured).',
          );
        }
      }

      // Check terminated-state launch notifications (FCM & local notifications).
      await _checkInitialMessages();
    } catch (error, stackTrace) {
      await _cleanupPartialInit();
      final fcmError = error is FcmConfigException
          ? error
          : FcmInitializationException(
              'FCMConfig initialization failed.',
              cause: error,
              stackTrace: stackTrace,
            );
      _setState(
        InitializationState(
          status: InitializationStatus.failed,
          lastError: fcmError,
        ),
      );
      Error.throwWithStackTrace(fcmError, stackTrace);
    }
  }

  Future<void> _attachListeners() async {
    await _onMessageSub?.cancel();
    await _onMessageOpenedAppSub?.cancel();

    _onMessageSub = _messagingAdapter.onMessage.listen(
      (RemoteMessage message) {
        unawaited(_foregroundHandler.handleRemoteMessage(message));
      },
      onError: (Object error, StackTrace stackTrace) {
        _logger.error(
          'Error on FirebaseMessaging.onMessage stream.',
          error: error,
          stackTrace: stackTrace,
        );
      },
    );

    _onMessageOpenedAppSub = _messagingAdapter.onMessageOpenedApp.listen(
      (RemoteMessage remoteMessage) {
        final parsed = FcmNotificationMessage.fromRemoteMessage(
          remoteMessage,
          source: NotificationSource.background,
        );
        unawaited(_navigation.handleNotificationOpened(parsed));
      },
      onError: (Object error, StackTrace stackTrace) {
        _logger.error(
          'Error on FirebaseMessaging.onMessageOpenedApp stream.',
          error: error,
          stackTrace: stackTrace,
        );
      },
    );

    _tokens.startListening(
      onRefreshed: (String _) async {
        if (_config.autoSyncTopicsOnTokenRefresh &&
            _topics.desiredTopics.isNotEmpty) {
          final canManageTopics =
              _platformInfo.supportsClientTopicSubscription ||
              _topicBackendAdapter != null;
          if (canManageTopics) {
            await _topics.syncDesiredTopics();
          }
        }
      },
    );
  }

  Future<void> _subscribeDefaultTopicsSafe() async {
    if (!_state.isInitialized) {
      return;
    }
    try {
      final batchResult = await _topics.subscribeDefaultTopics();
      if (batchResult.hasFailures) {
        _logger.warning(
          'Some default topic subscriptions failed during initialize().',
          data: <String, Object?>{
            'succeeded': batchResult.succeeded.length,
            'failed': batchResult.failures.length,
          },
        );
      }
    } on FcmNotInitializedException {
      // Instance was disposed while background topic subscription was running.
    } catch (error, stackTrace) {
      _logger.warning(
        'Background default topic subscription failed during initialize().',
        error: error,
        stackTrace: stackTrace,
      );
    }
  }

  void _emitNotificationOpened(FcmNotificationMessage message) {
    if (_onNotificationOpenedController.isClosed) {
      return;
    }
    if (_onNotificationOpenedController.hasListener) {
      _onNotificationOpenedController.add(message);
      return;
    }
    if (_bufferedOpenedMessages.length >= _maxBufferedOpenedMessages) {
      _bufferedOpenedMessages.removeAt(0);
    }
    _bufferedOpenedMessages.add(message);
  }

  void _flushBufferedOpenedMessages() {
    if (_bufferedOpenedMessages.isEmpty || _isFlushScheduled) {
      return;
    }
    _isFlushScheduled = true;
    scheduleMicrotask(() {
      _isFlushScheduled = false;
      if (_onNotificationOpenedController.isClosed ||
          !_onNotificationOpenedController.hasListener) {
        return;
      }
      final pending = List<FcmNotificationMessage>.of(_bufferedOpenedMessages);
      _bufferedOpenedMessages.clear();
      for (final message in pending) {
        if (_onNotificationOpenedController.isClosed) {
          break;
        }
        _onNotificationOpenedController.add(message);
      }
    });
  }

  Future<void> _checkInitialMessages() async {
    try {
      final initialRemote = await _messagingAdapter.getInitialMessage();
      if (initialRemote != null) {
        final message = FcmNotificationMessage.fromRemoteMessage(
          initialRemote,
          source: NotificationSource.terminated,
        );
        _initialMessage ??= message;
        await _navigation.handleNotificationOpened(message);
      }
    } catch (error, stackTrace) {
      _logger.warning(
        'Failed to inspect FirebaseMessaging.getInitialMessage().',
        error: error,
        stackTrace: stackTrace,
      );
    }

    final initialLocal = await _localNotifications.getLaunchNotification();
    if (initialLocal != null) {
      _initialMessage ??= initialLocal;
      await _navigation.handleNotificationOpened(initialLocal);
    }
  }

  Future<void> _cleanupPartialInit() async {
    await _onMessageSub?.cancel();
    _onMessageSub = null;
    await _onMessageOpenedAppSub?.cancel();
    _onMessageOpenedAppSub = null;
    await _tokens.reset();
    _localNotifications.reset();
  }

  void _setState(InitializationState next) {
    _state = next;
    if (!_stateController.isClosed) {
      _stateController.add(next);
    }
  }

  void _ensureInitialized() {
    if (!_state.isInitialized) {
      throw const FcmNotInitializedException();
    }
  }
}
