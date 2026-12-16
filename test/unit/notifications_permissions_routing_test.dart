import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:typed_fcm_config/typed_fcm_config.dart';

import '../fakes/fake_adapters.dart';

void main() {
  group('FcmNotificationMessage payload parsing', () {
    test('parses RemoteMessage with all fields and round-trips JSON', () {
      final sent = DateTime.utc(2026, 12, 16, 10, 30);
      final remote = RemoteMessage(
        messageId: 'msg-001',
        sentTime: sent,
        notification: const RemoteNotification(
          title: 'Order Shipped',
          body: 'Your order #42 is on the way',
          android: AndroidNotification(
            channelId: 'orders_channel',
            imageUrl: 'https://cdn.example.com/img.png',
          ),
        ),
        data: const <String, dynamic>{
          'type': 'order',
          'route': '/orders/42',
          'action': 'view_order',
          'orderId': '42',
        },
      );

      final parsed = FcmNotificationMessage.fromRemoteMessage(
        remote,
        source: NotificationSource.foreground,
      );

      expect(parsed.messageId, 'msg-001');
      expect(parsed.title, 'Order Shipped');
      expect(parsed.body, 'Your order #42 is on the way');
      expect(parsed.imageUrl, 'https://cdn.example.com/img.png');
      expect(parsed.channelId, 'orders_channel');
      expect(parsed.type, NotificationType.order);
      expect(parsed.route, '/orders/42');
      expect(parsed.action, 'view_order');
      expect(parsed.data['orderId'], '42');
      expect(parsed.sentTime, sent);
      expect(parsed.source, NotificationSource.foreground);

      final payloadString = parsed.toPayloadString();
      final decoded = FcmNotificationMessage.fromPayloadString(
        payloadString,
        source: NotificationSource.foreground,
      );
      expect(decoded, parsed);
    });

    test(
      'handles nullable fields, unknown types, and malformed payloads safely',
      () {
        final minimal = FcmNotificationMessage.fromJson(const <String, dynamic>{
          'type': 'flash_sale_v2',
          'sentTime': 'not-a-date',
          'data': 'unexpected-non-map',
        });
        expect(minimal.title, isNull);
        expect(minimal.body, isNull);
        expect(minimal.type.value, 'flash_sale_v2');
        expect(minimal.type.isUnknownOrCustom, isTrue);
        expect(minimal.sentTime, isNull);
        expect(minimal.data, isEmpty);

        expect(
          () => FcmNotificationMessage.fromPayloadString('not json'),
          throwsA(isA<FcmPayloadException>()),
        );
        expect(
          () =>
              FcmNotificationMessage.fromPayloadString('["array_not_object"]'),
          throwsA(isA<FcmPayloadException>()),
        );
        expect(
          () => FcmNotificationMessage.fromJson(const <String, dynamic>{
            'data': 'not-a-map',
          }, strict: true),
          throwsA(isA<FcmPayloadException>()),
        );
      },
    );
  });

  group('PermissionService mapping', () {
    test(
      'maps authorized, denied, deniedPermanently, provisional, undetermined',
      () async {
        final messaging = FakeFirebaseMessagingAdapter();
        final local = FakeLocalNotificationAdapter(
          androidPermissionGranted: null,
        );
        final fcm = FCMConfig(
          coreAdapter: FakeFirebaseCoreAdapter(),
          messagingAdapter: messaging,
          localNotificationAdapter: local,
          platformInfo: const PlatformInfo.fixed(FcmPlatform.ios),
          delay: noDelay,
        );

        await fcm.initialize(options: kTestFirebaseOptions);

        final observed = <NotificationPermissionStatus>[];
        fcm.permissions.addListener((r) => observed.add(r.status));

        expect(
          (await fcm.permissions.getStatus()).status,
          NotificationPermissionStatus.undetermined,
        );

        messaging.requestPermissionResultStatus =
            AuthorizationStatus.provisional;
        final provisional = await fcm.permissions.requestPermission(
          options: const NotificationPermissionRequestOptions(
            provisional: true,
          ),
        );
        expect(provisional.status, NotificationPermissionStatus.provisional);
        expect(provisional.isGranted, isTrue);

        messaging.requestPermissionResultStatus =
            AuthorizationStatus.deniedPermanently;
        final denied = await fcm.permissions.requestPermission();
        expect(denied.status, NotificationPermissionStatus.denied);
        expect(denied.isDenied, isTrue);
        expect(denied.isPermanentlyDenied, isTrue);
        expect(
          denied,
          isNot(
            const NotificationPermissionResult(
              status: NotificationPermissionStatus.denied,
            ),
          ),
        );

        messaging.requestPermissionResultStatus =
            AuthorizationStatus.authorized;
        final authorized = await fcm.permissions.requestPermission();
        expect(authorized.status, NotificationPermissionStatus.authorized);
        expect(authorized.isGranted, isTrue);
        expect(authorized.alertEnabled, isTrue);

        expect(observed, <NotificationPermissionStatus>[
          NotificationPermissionStatus.undetermined,
          NotificationPermissionStatus.provisional,
          NotificationPermissionStatus.denied,
          NotificationPermissionStatus.authorized,
        ]);

        await fcm.dispose(closeStreams: true);
        await messaging.close();
      },
    );
  });

  group('Lifecycle, local notifications, deduplication, and routing', () {
    late FakeFirebaseCoreAdapter core;
    late FakeFirebaseMessagingAdapter messaging;
    late FakeLocalNotificationAdapter local;

    setUp(() {
      core = FakeFirebaseCoreAdapter();
      messaging = FakeFirebaseMessagingAdapter();
      local = FakeLocalNotificationAdapter();
    });

    tearDown(() async {
      await messaging.close();
    });

    test(
      'foreground messages emit once, display local notification, and prevent duplicates',
      () async {
        final fcm = FCMConfig(
          coreAdapter: core,
          messagingAdapter: messaging,
          localNotificationAdapter: local,
          platformInfo: const PlatformInfo.fixed(FcmPlatform.android),
          delay: noDelay,
        );

        final callbackMessages = <FcmNotificationMessage>[];
        await fcm.initialize(
          options: kTestFirebaseOptions,
          config: const NotificationConfig(
            channels: <NotificationChannelConfig>[
              NotificationChannelConfig(id: 'general', name: 'General'),
              NotificationChannelConfig(id: 'orders', name: 'Orders'),
            ],
            defaultChannelId: 'general',
          ),
          onForegroundMessage: callbackMessages.add,
        );

        final streamMessages = <FcmNotificationMessage>[];
        final sub = fcm.onMessage.listen(streamMessages.add);

        const duplicateRemote = RemoteMessage(
          messageId: 'dup-fg-1',
          notification: RemoteNotification(title: 'Hello', body: 'World'),
          data: <String, dynamic>{'channelId': 'orders', 'route': '/orders/1'},
        );

        messaging.onMessageController.add(duplicateRemote);
        messaging.onMessageController.add(duplicateRemote);
        await Future<void>.delayed(Duration.zero);

        expect(streamMessages, hasLength(1));
        expect(callbackMessages, hasLength(1));
        expect(local.shownNotifications, hasLength(1));
        expect(local.shownNotifications.first.$2.id, 'orders');

        await fcm.localNotifications.cancel(streamMessages.first.id);
        await fcm.localNotifications.cancelAll();
        expect(local.cancelledIds, <int>[streamMessages.first.id]);
        expect(local.cancelAllCalls, 1);

        await sub.cancel();
        await fcm.dispose(closeStreams: true);
      },
    );

    test(
      'prevents duplicate Apple foreground display when presentAlertOnApple is true',
      () async {
        final fcm = FCMConfig(
          coreAdapter: core,
          messagingAdapter: messaging,
          localNotificationAdapter: local,
          platformInfo: const PlatformInfo.fixed(FcmPlatform.ios),
          delay: noDelay,
        );

        await fcm.initialize(
          options: kTestFirebaseOptions,
          config: const NotificationConfig(
            foregroundPresentation: ForegroundPresentationConfig(
              presentAlertOnApple: true,
            ),
          ),
        );

        messaging.onMessageController.add(
          const RemoteMessage(
            messageId: 'apple-fg-1',
            notification: RemoteNotification(
              title: 'iOS Push',
              body: 'Native banner',
            ),
          ),
        );
        await Future<void>.delayed(Duration.zero);

        // Native OS banner already shown -> local notification suppressed to avoid duplicate.
        expect(local.shownNotifications, isEmpty);

        await fcm.dispose(closeStreams: true);
      },
    );

    test(
      'defers terminated-state navigation until markReady(), enforces RouteAllowlist, and deduplicates opens',
      () async {
        messaging.initialMessage = const RemoteMessage(
          messageId: 'cold-start-1',
          notification: RemoteNotification(
            title: 'Cold Start',
            body: 'Open order',
          ),
          data: <String, dynamic>{'route': '/orders/99'},
        );

        final navigated = <String>[];
        final fcm = FCMConfig(
          coreAdapter: core,
          messagingAdapter: messaging,
          localNotificationAdapter: local,
          platformInfo: const PlatformInfo.fixed(FcmPlatform.android),
          delay: noDelay,
        );

        await fcm.initialize(
          options: kTestFirebaseOptions,
          config: const NotificationConfig(
            routeAllowlist: RouteAllowlist(
              exactRoutes: <String>{'/home'},
              allowedPrefixes: <String>['/orders/'],
            ),
          ),
          navigator: CallbackNotificationNavigator((
            String route,
            FcmNotificationMessage message,
          ) async {
            navigated.add('$route:${message.messageId}');
          }),
        );

        // Queued while router is not yet ready.
        expect(navigated, isEmpty);
        expect(fcm.navigation.pendingCount, 1);

        await fcm.navigation.markReady();
        expect(navigated, <String>['/orders/99:cold-start-1']);
        expect(fcm.navigation.pendingCount, 0);

        // Duplicate open event for same messageId must be suppressed.
        messaging.onMessageOpenedAppController.add(
          const RemoteMessage(
            messageId: 'cold-start-1',
            data: <String, dynamic>{'route': '/orders/99'},
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(navigated, hasLength(1));

        // Malicious / disallowed routes MUST be blocked.
        for (final unsafeRoute in const <String>[
          'https://evil.example/phish',
          'javascript:alert(1)',
          '//evil.example/redirect',
          '/orders/../../admin',
          '/admin/secret',
        ]) {
          messaging.onMessageOpenedAppController.add(
            RemoteMessage(
              messageId: 'blocked-$unsafeRoute',
              data: <String, dynamic>{'route': unsafeRoute},
            ),
          );
        }
        await Future<void>.delayed(Duration.zero);
        expect(navigated, hasLength(1));

        // Local notification tap with allowed route navigates cleanly.
        final localMsg = FcmNotificationMessage(
          id: 77,
          messageId: 'local-tap-1',
          title: 'Local',
          body: 'Tap me',
          route: '/home',
        );
        local.simulateTap(
          LocalNotificationTapEvent(
            id: 77,
            payload: localMsg.toPayloadString(),
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(navigated, <String>[
          '/orders/99:cold-start-1',
          '/home:local-tap-1',
        ]);

        await fcm.dispose(closeStreams: true);
      },
    );

    test(
      'replays terminated-state launch notification to onNotificationOpened listeners attached after initialize()',
      () async {
        messaging.initialMessage = const RemoteMessage(
          messageId: 'cold-replay-1',
          notification: RemoteNotification(
            title: 'Cold Launch',
            body: 'Attached after initialize()',
          ),
          data: <String, dynamic>{'route': '/orders/55'},
        );

        final fcm = FCMConfig(
          coreAdapter: core,
          messagingAdapter: messaging,
          localNotificationAdapter: local,
          platformInfo: const PlatformInfo.fixed(FcmPlatform.android),
          delay: noDelay,
        );

        await fcm.initialize(options: kTestFirebaseOptions);
        expect(fcm.initialMessage?.messageId, 'cold-replay-1');

        final opened = <FcmNotificationMessage>[];
        final sub = fcm.onNotificationOpened.listen(opened.add);
        await Future<void>.delayed(Duration.zero);

        expect(opened, hasLength(1));
        expect(opened.first.messageId, 'cold-replay-1');
        expect(opened.first.source, NotificationSource.terminated);

        await sub.cancel();
        await fcm.dispose(closeStreams: true);
      },
    );

    test(
      'BackgroundMessageSupport registers handler and initializes Firebase safely',
      () async {
        Future<void> dummyHandler(RemoteMessage _) async {}
        BackgroundMessageSupport.registerHandler(
          dummyHandler,
          messagingAdapter: messaging,
        );
        expect(messaging.registeredBackgroundHandler, equals(dummyHandler));

        await BackgroundMessageSupport.ensureFirebaseInitializedInBackground(
          options: kTestFirebaseOptions,
          coreAdapter: core,
        );
        expect(core.hasDefaultApp, isTrue);

        final parsed = BackgroundMessageSupport.parseBackgroundMessage(
          const RemoteMessage(
            messageId: 'bg-1',
            data: <String, dynamic>{'type': 'alert'},
          ),
        );
        expect(parsed.source, NotificationSource.background);
        expect(parsed.type, NotificationType.alert);
      },
    );
  });

  group('Logging, redaction, and error handling', () {
    test(
      'LogRedactor redacts FCM tokens, APNs hex tokens, Bearer tokens, and sensitive fields',
      () {
        const redactor = LogRedactor();
        const fakeFcm =
            'cX9aBcDeFg12345:APA91bHz9x8y7w6v5u4t3s2r1q0p9o8n7m6l5k4j3i2h1g';
        const fakeApns =
            '0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef';

        final redactedText = redactor.redactText(
          'Token=$fakeFcm apns=$fakeApns Authorization: Bearer secretToken123456789',
        );
        expect(redactedText, isNot(contains('APA91b')));
        expect(redactedText, isNot(contains(fakeApns)));
        expect(redactedText, isNot(contains('secretToken123456789')));

        final redactedMap = redactor.redactMap(<String, Object?>{
          'fcmToken': fakeFcm,
          'email': 'alice@example.com',
          'otp': '123456',
          'nested': <String, Object?>{'password': 'hunter2', 'safe': 'ok'},
        });
        expect(redactedMap['fcmToken'], '[REDACTED]');
        expect(redactedMap['email'], '[REDACTED]');
        expect(redactedMap['otp'], '[REDACTED]');
        final nested = redactedMap['nested']! as Map<String, Object?>;
        expect(nested['password'], '[REDACTED]');
        expect(nested['safe'], 'ok');
      },
    );

    test(
      'DefaultFcmLogger disables output by default and redacts when enabled',
      () {
        final emitted = <String>[];
        final disabledLogger = DefaultFcmLogger(
          sink: (_, String msg, {Object? error, StackTrace? stackTrace}) =>
              emitted.add(msg),
        );
        disabledLogger.error('Should not emit when disabled');
        expect(emitted, isEmpty);

        final enabledLogger = DefaultFcmLogger(
          enabled: true,
          sink: (_, String msg, {Object? error, StackTrace? stackTrace}) =>
              emitted.add(msg),
        );
        enabledLogger.debug('Filtered below minLevel');
        enabledLogger.info(
          'Synced device',
          data: const <String, Object?>{'token': 'secret_value_12345'},
        );
        expect(emitted, hasLength(1));
        expect(emitted.first, isNot(contains('secret_value_12345')));
        expect(emitted.first, contains('[REDACTED]'));
      },
    );

    test('FcmConfigException redacts sensitive tokens in toString()', () {
      const ex = FcmTokenException(
        'Failed syncing cX9aBcDeFg12345:APA91bHz9x8y7w6v5u4t3s2r1q0p9o8n7m6l5k4j3i2h1g',
      );
      expect(ex.toString(), isNot(contains('APA91b')));
      expect(ex.toString(), contains('[REDACTED]'));
    });
  });
}
