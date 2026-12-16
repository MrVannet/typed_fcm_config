import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:typed_fcm_config/typed_fcm_config.dart';

/// Fake [FirebaseCoreAdapter] supporting pre-initialized state, delays,
/// duplicate-app simulation, and transient failure injection.
class FakeFirebaseCoreAdapter implements FirebaseCoreAdapter {
  FakeFirebaseCoreAdapter({
    this.hasDefaultApp = false,
    this.failAttempts = 0,
    this.errorToThrow,
    this.initCompleter,
  });

  @override
  bool hasDefaultApp;

  int failAttempts;
  Object? errorToThrow;
  Completer<void>? initCompleter;

  int initializeCalls = 0;
  FirebaseOptions? lastOptions;

  @override
  Future<void> initializeApp({FirebaseOptions? options, String? name}) async {
    initializeCalls++;
    lastOptions = options;
    if (initCompleter != null) {
      await initCompleter!.future;
    }
    if (failAttempts > 0) {
      failAttempts--;
      throw errorToThrow ??
          FirebaseException(
            plugin: 'firebase_core',
            code: 'init-failed',
            message: 'Simulated Firebase init failure',
          );
    }
    hasDefaultApp = true;
  }
}

/// Fake [FirebaseMessagingAdapter] supporting tokens, APNs readiness,
/// topic subscription failures, permissions, foreground/background/terminated
/// messages, and listener verification.
class FakeFirebaseMessagingAdapter implements FirebaseMessagingAdapter {
  FakeFirebaseMessagingAdapter({
    this.supported = true,
    this.token = 'device123456:APA91bFakeFcmTokenValue1234567890abcdef',
    this.apnsToken =
        '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef',
    this.authorizationStatus = AuthorizationStatus.notDetermined,
    this.initialMessage,
  });

  bool supported;
  String? token;
  String? apnsToken;
  int apnsNilResponsesRemaining = 0;
  int getTokenFailCount = 0;
  int deleteTokenFailCount = 0;
  AuthorizationStatus authorizationStatus;
  AuthorizationStatus? requestPermissionResultStatus;
  RemoteMessage? initialMessage;
  bool throwOnPermissionRequest = false;
  bool throwOnGetSettings = false;

  final Set<String> failingSubscribeTopics = <String>{};
  final Map<String, int> transientTopicFailures = <String, int>{};
  final Set<String> failingUnsubscribeTopics = <String>{};

  final List<String> subscribedTopics = <String>[];
  final List<String> unsubscribedTopics = <String>[];
  String? lastVapidKey;
  String? lastServiceWorkerPath;
  int getTokenCalls = 0;
  int getApnsTokenCalls = 0;
  int deleteTokenCalls = 0;
  int subscribeTopicCalls = 0;
  int requestPermissionCalls = 0;
  Object? getTokenError;
  Object? subscribeTopicError;
  bool? lastAppleAlert;
  bool? lastAppleBadge;
  bool? lastAppleSound;
  BackgroundMessageHandler? registeredBackgroundHandler;

  final StreamController<String> tokenRefreshController =
      StreamController<String>.broadcast();
  final StreamController<RemoteMessage> onMessageController =
      StreamController<RemoteMessage>.broadcast();
  final StreamController<RemoteMessage> onMessageOpenedAppController =
      StreamController<RemoteMessage>.broadcast();

  @override
  Future<bool> isSupported() async => supported;

  @override
  Future<String?> getToken({
    String? vapidKey,
    String? serviceWorkerScriptPath,
  }) async {
    getTokenCalls++;
    lastVapidKey = vapidKey;
    lastServiceWorkerPath = serviceWorkerScriptPath;
    if (getTokenError != null) {
      throw getTokenError!;
    }
    if (getTokenFailCount > 0) {
      getTokenFailCount--;
      throw Exception('Transient token error');
    }
    return token;
  }

  @override
  Future<String?> getApnsToken() async {
    getApnsTokenCalls++;
    if (apnsNilResponsesRemaining > 0) {
      apnsNilResponsesRemaining--;
      return null;
    }
    return apnsToken;
  }

  @override
  Future<void> deleteToken() async {
    deleteTokenCalls++;
    if (deleteTokenFailCount > 0) {
      deleteTokenFailCount--;
      throw Exception('Transient deleteToken error');
    }
    token = null;
  }

  @override
  Stream<String> get onTokenRefresh => tokenRefreshController.stream;

  @override
  Future<void> subscribeToTopic(String topic) async {
    subscribeTopicCalls++;
    if (subscribeTopicError != null) {
      throw subscribeTopicError!;
    }
    final transient = transientTopicFailures[topic] ?? 0;
    if (transient > 0) {
      transientTopicFailures[topic] = transient - 1;
      throw Exception('Transient topic network error for $topic');
    }
    if (failingSubscribeTopics.contains(topic)) {
      throw Exception('Permanent topic failure for $topic');
    }
    subscribedTopics.add(topic);
  }

  @override
  Future<void> unsubscribeFromTopic(String topic) async {
    if (failingUnsubscribeTopics.contains(topic)) {
      throw Exception('Unsubscribe failure for $topic');
    }
    unsubscribedTopics.add(topic);
  }

  @override
  Future<NotificationSettings> getNotificationSettings() async {
    if (throwOnGetSettings) {
      throw Exception('Settings lookup error');
    }
    return buildNotificationSettings(authorizationStatus);
  }

  @override
  Future<NotificationSettings> requestPermission(
    NotificationPermissionRequestOptions options,
  ) async {
    requestPermissionCalls++;
    if (throwOnPermissionRequest) {
      throw Exception('Permission prompt failed');
    }
    final nextStatus =
        requestPermissionResultStatus ??
        (options.provisional
            ? AuthorizationStatus.provisional
            : AuthorizationStatus.authorized);
    authorizationStatus = nextStatus;
    return buildNotificationSettings(nextStatus);
  }

  @override
  Future<void> setForegroundNotificationPresentationOptions({
    required bool alert,
    required bool badge,
    required bool sound,
  }) async {
    lastAppleAlert = alert;
    lastAppleBadge = badge;
    lastAppleSound = sound;
  }

  @override
  Stream<RemoteMessage> get onMessage => onMessageController.stream;

  @override
  Stream<RemoteMessage> get onMessageOpenedApp =>
      onMessageOpenedAppController.stream;

  @override
  Future<RemoteMessage?> getInitialMessage() async {
    final current = initialMessage;
    initialMessage = null;
    return current;
  }

  @override
  void registerBackgroundHandler(BackgroundMessageHandler handler) {
    registeredBackgroundHandler = handler;
  }

  Future<void> close() async {
    await tokenRefreshController.close();
    await onMessageController.close();
    await onMessageOpenedAppController.close();
  }
}

/// Builds a [NotificationSettings] instance for testing permission mapping.
NotificationSettings buildNotificationSettings(
  AuthorizationStatus status, {
  AppleNotificationSetting? alert,
  AppleNotificationSetting? badge,
  AppleNotificationSetting? sound,
}) {
  final enabled =
      status == AuthorizationStatus.authorized ||
      status == AuthorizationStatus.provisional;
  final defaultSetting = enabled
      ? AppleNotificationSetting.enabled
      : AppleNotificationSetting.disabled;

  return NotificationSettings(
    alert: alert ?? defaultSetting,
    announcement: AppleNotificationSetting.disabled,
    authorizationStatus: status,
    badge: badge ?? defaultSetting,
    carPlay: AppleNotificationSetting.disabled,
    criticalAlert: AppleNotificationSetting.disabled,
    lockScreen: defaultSetting,
    notificationCenter: defaultSetting,
    providesAppNotificationSettings: AppleNotificationSetting.disabled,
    showPreviews: AppleShowPreviewSetting.always,
    sound: sound ?? defaultSetting,
    timeSensitive: AppleNotificationSetting.disabled,
  );
}

/// Fake [LocalNotificationAdapter] capturing channels, shown notifications,
/// cancellations, and simulated taps.
class FakeLocalNotificationAdapter implements LocalNotificationAdapter {
  FakeLocalNotificationAdapter({
    this.androidPermissionGranted = true,
    this.launchEvent,
  });

  bool? androidPermissionGranted;
  LocalNotificationTapEvent? launchEvent;
  bool throwOnInitialize = false;
  bool throwOnShow = false;
  bool throwOnCancel = false;
  bool throwOnCancelAll = false;

  int initializeCalls = 0;
  int requestAndroidPermissionCalls = 0;
  String? lastDefaultIcon;
  List<NotificationChannelConfig> registeredChannels =
      <NotificationChannelConfig>[];
  final List<(FcmNotificationMessage, NotificationChannelConfig, String?)>
  shownNotifications =
      <(FcmNotificationMessage, NotificationChannelConfig, String?)>[];
  final List<NotificationDetails?> shownNotificationDetails =
      <NotificationDetails?>[];
  final List<int> cancelledIds = <int>[];
  int cancelAllCalls = 0;

  void Function(LocalNotificationTapEvent event)? onTapCallback;

  @override
  Future<bool> initialize({
    required String defaultAndroidIcon,
    required List<NotificationChannelConfig> channels,
    required void Function(LocalNotificationTapEvent event) onNotificationTap,
    DidReceiveBackgroundNotificationResponseCallback?
    onBackgroundNotificationTap,
  }) async {
    initializeCalls++;
    if (throwOnInitialize) {
      throw Exception('Local init failed');
    }
    lastDefaultIcon = defaultAndroidIcon;
    registeredChannels = List<NotificationChannelConfig>.of(channels);
    onTapCallback = onNotificationTap;
    return true;
  }

  @override
  Future<LocalNotificationTapEvent?> getLaunchNotification() async {
    final current = launchEvent;
    launchEvent = null;
    return current;
  }

  @override
  Future<bool?> requestAndroidPermission() async {
    requestAndroidPermissionCalls++;
    return androidPermissionGranted;
  }

  @override
  Future<void> show({
    required FcmNotificationMessage message,
    required NotificationChannelConfig channel,
    required String defaultAndroidIcon,
    String? payload,
    NotificationDetails? notificationDetails,
  }) async {
    if (throwOnShow) {
      throw Exception('Local show failed');
    }
    shownNotifications.add((message, channel, payload));
    shownNotificationDetails.add(notificationDetails);
  }

  @override
  Future<void> cancel(int id) async {
    if (throwOnCancel) {
      throw Exception('Local cancel failed');
    }
    cancelledIds.add(id);
  }

  @override
  Future<void> cancelAll() async {
    if (throwOnCancelAll) {
      throw Exception('Local cancelAll failed');
    }
    cancelAllCalls++;
    shownNotifications.clear();
  }

  void simulateTap(LocalNotificationTapEvent event) {
    onTapCallback?.call(event);
  }
}

/// Capturing [FcmLogger] for assertions.
class RecordingFcmLogger implements FcmLogger {
  final List<(LogLevel, String, Map<String, Object?>?, Object?)> entries =
      <(LogLevel, String, Map<String, Object?>?, Object?)>[];

  @override
  void debug(String message, {Map<String, Object?>? data}) =>
      log(LogLevel.debug, message, data: data);

  @override
  void info(String message, {Map<String, Object?>? data}) =>
      log(LogLevel.info, message, data: data);

  @override
  void warning(
    String message, {
    Map<String, Object?>? data,
    Object? error,
    StackTrace? stackTrace,
  }) => log(
    LogLevel.warning,
    message,
    data: data,
    error: error,
    stackTrace: stackTrace,
  );

  @override
  void error(
    String message, {
    Map<String, Object?>? data,
    Object? error,
    StackTrace? stackTrace,
  }) => log(
    LogLevel.error,
    message,
    data: data,
    error: error,
    stackTrace: stackTrace,
  );

  @override
  void log(
    LogLevel level,
    String message, {
    Map<String, Object?>? data,
    Object? error,
    StackTrace? stackTrace,
  }) {
    entries.add((level, message, data, error));
  }
}

/// Instant zero-delay function for deterministic retry unit tests.
Future<void> noDelay(Duration _) async {}

/// Sample [FirebaseOptions] for tests.
const FirebaseOptions kTestFirebaseOptions = FirebaseOptions(
  apiKey: 'test-api-key',
  appId: '1:1234567890:android:testappid',
  messagingSenderId: '1234567890',
  projectId: 'test-project-id',
);
