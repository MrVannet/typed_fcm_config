import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:typed_fcm_config/typed_fcm_config.dart';

import '../fakes/fake_adapters.dart';

void main() {
  group('TokenService', () {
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

    test('retrieves token and retries transient failures', () async {
      messaging.getTokenFailCount = 2;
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
          retryPolicy: RetryPolicy(initialDelay: Duration.zero),
        ),
      );

      final token = await fcm.tokens.getToken();
      expect(token, messaging.token);
      expect(messaging.getTokenCalls, 3);
      expect(fcm.tokens.cachedToken, token);

      await fcm.dispose(closeStreams: true);
    });

    test('throws FcmTokenException when token is unavailable (null)', () async {
      messaging.token = null;
      final fcm = FCMConfig(
        coreAdapter: core,
        messagingAdapter: messaging,
        localNotificationAdapter: local,
        platformInfo: const PlatformInfo.fixed(FcmPlatform.android),
        delay: noDelay,
      );

      await fcm.initialize(
        options: kTestFirebaseOptions,
        config: const NotificationConfig(retryPolicy: RetryPolicy.none),
      );

      await expectLater(
        () => fcm.tokens.getToken(),
        throwsA(
          isA<FcmTokenException>().having(
            (e) => e.code,
            'code',
            'token_unavailable',
          ),
        ),
      );

      await fcm.dispose(closeStreams: true);
    });

    test(
      'forwards Web VAPID key and service worker script path on Web',
      () async {
        final fcm = FCMConfig(
          coreAdapter: core,
          messagingAdapter: messaging,
          localNotificationAdapter: local,
          platformInfo: const PlatformInfo.fixed(FcmPlatform.web),
          delay: noDelay,
        );

        await fcm.initialize(
          options: kTestFirebaseOptions,
          config: const NotificationConfig(
            webVapidKey: 'BExampleVapidPublicKey',
            webServiceWorkerScriptPath: '/custom-sw.js',
          ),
        );

        await fcm.tokens.getToken();
        expect(messaging.lastVapidKey, 'BExampleVapidPublicKey');
        expect(messaging.lastServiceWorkerPath, '/custom-sw.js');

        await fcm.dispose(closeStreams: true);
      },
    );

    test(
      'waits for APNs token readiness on iOS before fetching FCM token',
      () async {
        messaging.apnsNilResponsesRemaining = 2;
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
            apnsTokenTimeout: Duration(seconds: 2),
            apnsTokenPollInterval: Duration(milliseconds: 10),
          ),
        );

        final token = await fcm.tokens.getToken();
        expect(token, messaging.token);
        expect(messaging.apnsNilResponsesRemaining, 0);

        await fcm.dispose(closeStreams: true);
      },
    );

    test(
      'handles token refresh, backend sync, and auto topic re-sync',
      () async {
        final syncedEvents = <String>[];
        final fcm = FCMConfig(
          coreAdapter: core,
          messagingAdapter: messaging,
          localNotificationAdapter: local,
          platformInfo: const PlatformInfo.fixed(FcmPlatform.android),
          delay: noDelay,
        );

        await fcm.initialize(
          options: kTestFirebaseOptions,
          config: const NotificationConfig(defaultTopics: <String>['all']),
          tokenSyncAdapter: CallbackTokenSyncAdapter(
            onSync:
                (
                  String token, {
                  String? userId,
                  Map<String, Object?>? metadata,
                }) async {
                  syncedEvents.add('sync:$userId:$token');
                },
            onRefresh:
                (
                  String newToken, {
                  String? previousToken,
                  String? userId,
                }) async {
                  syncedEvents.add('refresh:$userId:$newToken');
                },
            onRemove: (String token, {String? userId}) async {
              syncedEvents.add('remove:$userId:$token');
            },
          ),
        );

        final refreshed = <String>[];
        final sub = fcm.tokens.onTokenRefresh.listen(refreshed.add);

        await fcm.onUserLogin('user_42');
        expect(syncedEvents.first, startsWith('sync:user_42:'));

        messaging.subscribedTopics.clear();
        const rotatedToken =
            'newDev99999:APA91bRotatedTokenValue1234567890abcdef';
        messaging.tokenRefreshController.add(rotatedToken);
        await Future<void>.delayed(Duration.zero);

        expect(refreshed, <String>[rotatedToken]);
        expect(syncedEvents, contains('refresh:user_42:$rotatedToken'));
        expect(messaging.subscribedTopics, contains('all'));

        await fcm.onUserLogout(clearTopicSubscriptions: true);
        expect(messaging.deleteTokenCalls, 1);
        expect(syncedEvents, contains('remove:user_42:$rotatedToken'));
        expect(fcm.tokens.cachedToken, isNull);
        expect(fcm.topics.desiredTopics, isEmpty);

        await sub.cancel();
        await fcm.dispose(closeStreams: true);
      },
    );

    test(
      'does not retry permanent FirebaseException codes during getToken',
      () async {
        messaging.getTokenError = FirebaseException(
          plugin: 'firebase_messaging',
          code: 'apns-token-not-set',
          message: 'APNS token has not been set yet.',
        );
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
            retryPolicy: RetryPolicy(initialDelay: Duration.zero),
          ),
        );

        await expectLater(
          () => fcm.tokens.getToken(),
          throwsA(
            isA<FcmTokenException>().having(
              (e) => e.isRetryable,
              'isRetryable',
              isFalse,
            ),
          ),
        );
        expect(messaging.getTokenCalls, 1);

        await fcm.dispose(closeStreams: true);
      },
    );

    test(
      'retries transient failures in TokenSyncAdapter.onTokenRefresh',
      () async {
        var refreshAttempts = 0;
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
            retryPolicy: RetryPolicy(initialDelay: Duration.zero),
          ),
          tokenSyncAdapter: CallbackTokenSyncAdapter(
            onSync:
                (
                  String _, {
                  String? userId,
                  Map<String, Object?>? metadata,
                }) async {},
            onRefresh:
                (String _, {String? previousToken, String? userId}) async {
                  refreshAttempts++;
                  if (refreshAttempts < 3) {
                    throw Exception('Transient backend timeout');
                  }
                },
          ),
        );

        messaging.tokenRefreshController.add(
          'newDev88888:APA91bRetriedRefreshToken1234567890',
        );
        await Future<void>.delayed(Duration.zero);

        expect(refreshAttempts, 3);
        await fcm.dispose(closeStreams: true);
      },
    );
  });
}
