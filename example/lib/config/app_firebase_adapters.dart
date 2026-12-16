import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:typed_fcm_config/typed_fcm_config.dart';

/// In-memory demo adapters allowing the example application to demonstrate
/// every `fcm_config` feature interactively without committing real Firebase
/// project credentials.
class AppFirebaseCoreAdapter implements FirebaseCoreAdapter {
  bool _initialized = false;

  @override
  bool get hasDefaultApp => _initialized;

  @override
  Future<void> initializeApp({FirebaseOptions? options, String? name}) async {
    await Future<void>.delayed(const Duration(milliseconds: 120));
    _initialized = true;
  }
}

class AppFirebaseMessagingAdapter implements FirebaseMessagingAdapter {
  AppFirebaseMessagingAdapter({this.initialMessage});

  RemoteMessage? initialMessage;

  final StreamController<String> _tokenRefreshController =
      StreamController<String>.broadcast();
  final StreamController<RemoteMessage> _onMessageController =
      StreamController<RemoteMessage>.broadcast();
  final StreamController<RemoteMessage> _onMessageOpenedController =
      StreamController<RemoteMessage>.broadcast();

  int _tokenVersion = 1;
  AuthorizationStatus _authStatus = AuthorizationStatus.notDetermined;

  @override
  Future<bool> isSupported() async => true;

  @override
  Future<String?> getToken({
    String? vapidKey,
    String? serviceWorkerScriptPath,
  }) async =>
      'demoDeviceId$_tokenVersion:APA91bExampleSimulatedTokenValue000$_tokenVersion';

  @override
  Future<String?> getApnsToken() async =>
      '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

  @override
  Future<void> deleteToken() async {
    _tokenVersion++;
  }

  @override
  Stream<String> get onTokenRefresh => _tokenRefreshController.stream;

  @override
  Future<void> subscribeToTopic(String topic) async {
    await Future<void>.delayed(const Duration(milliseconds: 60));
  }

  @override
  Future<void> unsubscribeFromTopic(String topic) async {
    await Future<void>.delayed(const Duration(milliseconds: 60));
  }

  @override
  Future<NotificationSettings> getNotificationSettings() async =>
      _buildSettings(_authStatus);

  @override
  Future<NotificationSettings> requestPermission(
    NotificationPermissionRequestOptions options,
  ) async {
    _authStatus = options.provisional
        ? AuthorizationStatus.provisional
        : AuthorizationStatus.authorized;
    return _buildSettings(_authStatus);
  }

  @override
  Future<void> setForegroundNotificationPresentationOptions({
    required bool alert,
    required bool badge,
    required bool sound,
  }) async {}

  @override
  Stream<RemoteMessage> get onMessage => _onMessageController.stream;

  @override
  Stream<RemoteMessage> get onMessageOpenedApp =>
      _onMessageOpenedController.stream;

  @override
  Future<RemoteMessage?> getInitialMessage() async {
    final current = initialMessage;
    initialMessage = null;
    return current;
  }

  @override
  void registerBackgroundHandler(BackgroundMessageHandler handler) {}

  void simulateTokenRefresh() {
    _tokenVersion++;
    _tokenRefreshController.add(
      'demoDeviceId$_tokenVersion:APA91bRefreshedTokenValue000$_tokenVersion',
    );
  }

  void simulateForegroundMessage({
    required String title,
    required String body,
    required String channelId,
    required String route,
    required String type,
  }) {
    final now = DateTime.now().toUtc();
    _onMessageController.add(
      RemoteMessage(
        messageId: 'sim-${now.millisecondsSinceEpoch}',
        sentTime: now,
        notification: RemoteNotification(title: title, body: body),
        data: <String, dynamic>{
          'title': title,
          'body': body,
          'channelId': channelId,
          'route': route,
          'type': type,
        },
      ),
    );
  }

  void simulateBackgroundTap({
    required String title,
    required String body,
    required String route,
  }) {
    final now = DateTime.now().toUtc();
    _onMessageOpenedController.add(
      RemoteMessage(
        messageId: 'tap-${now.millisecondsSinceEpoch}',
        sentTime: now,
        notification: RemoteNotification(title: title, body: body),
        data: <String, dynamic>{
          'title': title,
          'body': body,
          'route': route,
          'type': 'announcement',
        },
      ),
    );
  }

  Future<void> close() async {
    await _tokenRefreshController.close();
    await _onMessageController.close();
    await _onMessageOpenedController.close();
  }

  NotificationSettings _buildSettings(AuthorizationStatus status) =>
      NotificationSettings(
        alert: status == AuthorizationStatus.authorized
            ? AppleNotificationSetting.enabled
            : AppleNotificationSetting.disabled,
        announcement: AppleNotificationSetting.disabled,
        authorizationStatus: status,
        badge: status == AuthorizationStatus.authorized
            ? AppleNotificationSetting.enabled
            : AppleNotificationSetting.disabled,
        carPlay: AppleNotificationSetting.disabled,
        criticalAlert: AppleNotificationSetting.disabled,
        lockScreen: AppleNotificationSetting.enabled,
        notificationCenter: AppleNotificationSetting.enabled,
        providesAppNotificationSettings: AppleNotificationSetting.disabled,
        showPreviews: AppleShowPreviewSetting.always,
        sound: status == AuthorizationStatus.authorized
            ? AppleNotificationSetting.enabled
            : AppleNotificationSetting.disabled,
        timeSensitive: AppleNotificationSetting.disabled,
      );
}

class AppLocalNotificationAdapter implements LocalNotificationAdapter {
  void Function(LocalNotificationTapEvent event)? _onTap;
  final List<FcmNotificationMessage> shownMessages = <FcmNotificationMessage>[];

  @override
  Future<bool> initialize({
    required String defaultAndroidIcon,
    required List<NotificationChannelConfig> channels,
    required void Function(LocalNotificationTapEvent event) onNotificationTap,
    dynamic onBackgroundNotificationTap,
  }) async {
    _onTap = onNotificationTap;
    return true;
  }

  @override
  Future<LocalNotificationTapEvent?> getLaunchNotification() async => null;

  @override
  Future<bool?> requestAndroidPermission() async => true;

  @override
  Future<void> show({
    required FcmNotificationMessage message,
    required NotificationChannelConfig channel,
    required String defaultAndroidIcon,
    String? payload,
    NotificationDetails? notificationDetails,
  }) async {
    shownMessages.add(message);
  }

  @override
  Future<void> cancel(int id) async {
    shownMessages.removeWhere((m) => m.id == id);
  }

  @override
  Future<void> cancelAll() async {
    shownMessages.clear();
  }

  void simulateTap(FcmNotificationMessage message) {
    _onTap?.call(
      LocalNotificationTapEvent(
        id: message.id,
        payload: message.toPayloadString(),
      ),
    );
  }
}
