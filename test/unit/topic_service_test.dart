import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:typed_fcm_config/typed_fcm_config.dart';

import '../fakes/fake_adapters.dart';

void main() {
  group('TopicValidator', () {
    test('accepts valid FCM topics', () {
      for (final topic in const <String>[
        'all',
        'news',
        'promotions',
        'announcements',
        'language_km',
        'language_en',
        'maintenance',
        'prod.v1-alerts~2026%20',
      ]) {
        expect(TopicValidator.isValid(topic), isTrue, reason: topic);
      }
    });

    test('rejects invalid or oversized topics', () {
      expect(TopicValidator.isValid(''), isFalse);
      expect(TopicValidator.isValid('has space'), isFalse);
      expect(TopicValidator.isValid('bad/topic'), isFalse);
      expect(TopicValidator.isValid('emoji_🔥'), isFalse);
      expect(TopicValidator.isValid('a' * 901), isFalse);
      expect(
        () => TopicValidator.validate('invalid topic!'),
        throwsA(isA<FcmInvalidTopicException>()),
      );
    });
  });

  group('TopicService', () {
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
      'subscribes and unsubscribes with prefix + environment naming',
      () async {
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
            environment: NotificationEnvironment.staging,
            topicPrefix: 'shop',
            prefixTopicsWithEnvironment: true,
          ),
        );

        final resolved = await fcm.topics.subscribe('news');
        expect(resolved, 'shop_staging_news');
        expect(messaging.subscribedTopics, <String>['shop_staging_news']);
        expect(fcm.topics.desiredTopics, <String>{'shop_staging_news'});
        expect(fcm.topics.confirmedTopics, <String>{'shop_staging_news'});
        expect(fcm.topics.state.isSynchronized, isTrue);

        await fcm.topics.unsubscribe('news');
        expect(messaging.unsubscribedTopics, <String>['shop_staging_news']);
        expect(fcm.topics.desiredTopics, isEmpty);
        expect(fcm.topics.confirmedTopics, isEmpty);

        await fcm.dispose(closeStreams: true);
      },
    );

    test(
      'distinguishes desired vs confirmed subscriptions and restores persistence',
      () async {
        final store = InMemoryTopicSubscriptionStore(
          initialTopics: <String>{'news', 'promotions'},
        );
        messaging.failingSubscribeTopics.add('promotions');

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
          topicSubscriptionStore: store,
        );

        // Persisted topics are restored as desired, NOT prematurely marked confirmed.
        expect(fcm.topics.desiredTopics, <String>{'news', 'promotions'});
        expect(fcm.topics.confirmedTopics, isEmpty);
        expect(fcm.topics.state.pendingConfirmation, <String>{
          'news',
          'promotions',
        });

        final syncResult = await fcm.topics.syncDesiredTopics();
        expect(syncResult.isPartialSuccess, isTrue);
        expect(syncResult.succeeded, <String>['news']);
        expect(syncResult.failures, hasLength(1));
        expect(syncResult.failures.first.topic, 'promotions');
        expect(fcm.topics.confirmedTopics, <String>{'news'});
        expect(fcm.topics.state.pendingConfirmation, <String>{'promotions'});

        await fcm.dispose(closeStreams: true);
      },
    );

    test(
      'subscribeAll and unsubscribeAll report individual failures without aborting',
      () async {
        messaging.failingSubscribeTopics.add('maintenance');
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

        final result = await fcm.topics.subscribeAll(<String>[
          'news',
          'bad topic!',
          'maintenance',
          'announcements',
        ]);

        expect(result.succeeded, <String>['news', 'announcements']);
        expect(result.failures, hasLength(2));
        expect(result.failures[0].error, isA<FcmInvalidTopicException>());
        expect(result.failures[1].error, isA<FcmTopicException>());

        messaging.failingUnsubscribeTopics.add('news');
        final unsubResult = await fcm.topics.unsubscribeAll(<String>[
          'news',
          'announcements',
        ]);
        expect(unsubResult.succeeded, <String>['announcements']);
        expect(unsubResult.failures, hasLength(1));

        await fcm.dispose(closeStreams: true);
      },
    );

    test(
      'retries transient topic errors but does not retry invalid topics',
      () async {
        messaging.transientTopicFailures['news'] = 2;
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

        await fcm.topics.subscribe('news');
        expect(messaging.subscribedTopics, <String>['news']);
        expect(messaging.transientTopicFailures['news'], 0);

        await expectLater(
          () => fcm.topics.subscribe('invalid topic!'),
          throwsA(isA<FcmInvalidTopicException>()),
        );

        await fcm.dispose(closeStreams: true);
      },
    );

    test(
      'Web topic subscription uses TopicBackendAdapter or throws FcmUnsupportedPlatformException',
      () async {
        final fcmNoAdapter = FCMConfig(
          coreAdapter: core,
          messagingAdapter: messaging,
          localNotificationAdapter: local,
          platformInfo: const PlatformInfo.fixed(FcmPlatform.web),
          delay: noDelay,
        );

        await fcmNoAdapter.initialize(
          options: kTestFirebaseOptions,
          config: const NotificationConfig(webVapidKey: 'BTestKey'),
        );

        await expectLater(
          () => fcmNoAdapter.topics.subscribe('news'),
          throwsA(isA<FcmUnsupportedPlatformException>()),
        );
        await fcmNoAdapter.dispose(closeStreams: true);

        final backendEvents = <String>[];
        final fcmWithAdapter = FCMConfig(
          coreAdapter: FakeFirebaseCoreAdapter(),
          messagingAdapter: messaging,
          localNotificationAdapter: FakeLocalNotificationAdapter(),
          platformInfo: const PlatformInfo.fixed(FcmPlatform.web),
          delay: noDelay,
        );

        await fcmWithAdapter.initialize(
          options: kTestFirebaseOptions,
          config: const NotificationConfig(webVapidKey: 'BTestKey'),
          topicBackendAdapter: CallbackTopicBackendAdapter(
            onSubscribe:
                ({required String token, required String topic}) async {
                  backendEvents.add('sub:$topic:$token');
                },
            onUnsubscribe:
                ({required String token, required String topic}) async {
                  backendEvents.add('unsub:$topic:$token');
                },
          ),
        );

        await fcmWithAdapter.topics.subscribe('news');
        await fcmWithAdapter.topics.unsubscribe('news');
        expect(backendEvents, hasLength(2));
        expect(backendEvents[0], startsWith('sub:news:'));
        expect(backendEvents[1], startsWith('unsub:news:'));

        await fcmWithAdapter.dispose(closeStreams: true);
      },
    );

    test(
      'waits for APNs readiness only once per batch on Apple platforms',
      () async {
        final fcm = FCMConfig(
          coreAdapter: core,
          messagingAdapter: messaging,
          localNotificationAdapter: local,
          platformInfo: const PlatformInfo.fixed(FcmPlatform.ios),
          delay: noDelay,
        );

        await fcm.initialize(options: kTestFirebaseOptions);

        final result = await fcm.topics.subscribeAll(<String>[
          'all',
          'news',
          'announcements',
          'alerts',
        ]);
        expect(result.succeeded, hasLength(4));
        expect(messaging.getApnsTokenCalls, 1);

        await fcm.topics.syncDesiredTopics();
        expect(messaging.getApnsTokenCalls, 2);

        await fcm.dispose(closeStreams: true);
      },
    );

    test(
      'does not retry permanent FirebaseException codes during topic subscribe',
      () async {
        messaging.subscribeTopicError = FirebaseException(
          plugin: 'firebase_messaging',
          code: 'permission-denied',
          message: 'Permission denied',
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
          () => fcm.topics.subscribe('news'),
          throwsA(
            isA<FcmTopicException>().having(
              (e) => e.isRetryable,
              'isRetryable',
              isFalse,
            ),
          ),
        );
        expect(messaging.subscribeTopicCalls, 1);

        await fcm.dispose(closeStreams: true);
      },
    );

    test(
      'clearAllSubscriptions unsubscribes restored topics from a previous prefix without double-prefixing',
      () async {
        final store = InMemoryTopicSubscriptionStore(
          initialTopics: <String>{'legacy_dev_news', 'newapp_prod_alerts'},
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
            topicPrefix: 'newapp',
            prefixTopicsWithEnvironment: true,
          ),
          topicSubscriptionStore: store,
        );

        final result = await fcm.topics.clearAllSubscriptions();
        expect(result.hasFailures, isFalse);
        expect(
          messaging.unsubscribedTopics,
          containsAll(<String>['legacy_dev_news', 'newapp_prod_alerts']),
        );
        expect(fcm.topics.desiredTopics, isEmpty);
        expect(fcm.topics.confirmedTopics, isEmpty);

        await fcm.dispose(closeStreams: true);
      },
    );
  });
}
