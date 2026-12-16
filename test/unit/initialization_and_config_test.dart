import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:typed_fcm_config/typed_fcm_config.dart';

import '../fakes/fake_adapters.dart';

void main() {
  group('Configuration validation', () {
    test('accepts valid default NotificationConfig', () {
      const config = NotificationConfig(
        defaultTopics: <String>['all', 'announcements'],
      );
      expect(config.validate, returnsNormally);
    });

    test('rejects invalid environment name', () {
      const config = NotificationConfig(environment: 'bad env!');
      expect(
        config.validate,
        throwsA(
          isA<FcmInitializationException>().having(
            (e) => e.code,
            'code',
            'invalid_config',
          ),
        ),
      );
    });

    test('rejects invalid default topic name', () {
      const config = NotificationConfig(
        defaultTopics: <String>['invalid topic!'],
      );
      expect(config.validate, throwsA(isA<FcmInitializationException>()));
    });

    test('rejects invalid topicPrefix', () {
      const config = NotificationConfig(topicPrefix: 'bad/prefix');
      expect(config.validate, throwsA(isA<FcmInitializationException>()));
    });

    test('rejects duplicate channel IDs and missing defaultChannelId', () {
      const duplicateChannels = NotificationConfig(
        channels: <NotificationChannelConfig>[
          NotificationChannelConfig(id: 'ch1', name: 'Channel 1'),
          NotificationChannelConfig(id: 'ch1', name: 'Channel 1 Copy'),
        ],
      );
      expect(
        duplicateChannels.validate,
        throwsA(isA<FcmInitializationException>()),
      );

      const unknownDefault = NotificationConfig(
        channels: <NotificationChannelConfig>[
          NotificationChannelConfig(id: 'ch1', name: 'Channel 1'),
        ],
        defaultChannelId: 'missing_channel',
      );
      expect(
        unknownDefault.validate,
        throwsA(isA<FcmInitializationException>()),
      );
    });

    test('rejects invalid RetryPolicy parameters', () {
      const invalidRetry = NotificationConfig(
        retryPolicy: RetryPolicy(maxAttempts: 0),
      );
      expect(invalidRetry.validate, throwsA(isA<FcmInitializationException>()));

      const invalidBackoff = NotificationConfig(
        retryPolicy: RetryPolicy(backoffMultiplier: 0.5),
      );
      expect(
        invalidBackoff.validate,
        throwsA(isA<FcmInitializationException>()),
      );
    });
  });

  group('FCMConfig initialization lifecycle', () {
    late FakeFirebaseCoreAdapter core;
    late FakeFirebaseMessagingAdapter messaging;
    late FakeLocalNotificationAdapter local;
    late FCMConfig fcm;

    setUp(() {
      core = FakeFirebaseCoreAdapter();
      messaging = FakeFirebaseMessagingAdapter();
      local = FakeLocalNotificationAdapter();
      fcm = FCMConfig(
        coreAdapter: core,
        messagingAdapter: messaging,
        localNotificationAdapter: local,
        platformInfo: const PlatformInfo.fixed(FcmPlatform.android),
        delay: noDelay,
      );
    });

    tearDown(() async {
      await fcm.dispose(closeStreams: true);
      await messaging.close();
    });

    test('throws FcmNotInitializedException before initialize()', () async {
      await expectLater(
        () => fcm.tokens.getToken(),
        throwsA(isA<FcmNotInitializedException>()),
      );
      await expectLater(
        () => fcm.topics.subscribe('news'),
        throwsA(isA<FcmNotInitializedException>()),
      );
      await expectLater(
        () => fcm.permissions.getStatus(),
        throwsA(isA<FcmNotInitializedException>()),
      );
    });

    test(
      'initializes cleanly, registers channels, and subscribes default topics without blocking by default',
      () async {
        final states = <InitializationStatus>[];
        final sub = fcm.onStateChanged.listen((s) => states.add(s.status));

        await fcm.initialize(
          options: kTestFirebaseOptions,
          config: const NotificationConfig(
            environment: NotificationEnvironment.staging,
            defaultTopics: <String>['all', 'announcements'],
            prefixTopicsWithEnvironment: true,
          ),
        );

        // Default topics are recorded as desired synchronously on initialize().
        expect(
          fcm.topics.desiredTopics,
          containsAll(<String>['staging_all', 'staging_announcements']),
        );

        // Allow background subscription microtasks to confirm.
        await Future<void>.delayed(Duration.zero);
        await sub.cancel();

        expect(fcm.isInitialized, isTrue);
        expect(fcm.state.status, InitializationStatus.initialized);
        expect(fcm.state.reusedExistingFirebaseApp, isFalse);
        expect(core.initializeCalls, 1);
        expect(core.lastOptions, kTestFirebaseOptions);
        expect(local.initializeCalls, 1);
        expect(
          messaging.subscribedTopics,
          containsAll(<String>['staging_all', 'staging_announcements']),
        );
        expect(
          states,
          containsAllInOrder(<InitializationStatus>[
            InitializationStatus.initializing,
            InitializationStatus.initialized,
          ]),
        );
      },
    );

    test(
      'awaits default topic confirmation during initialize() when awaitDefaultTopicsOnInit is true',
      () async {
        await fcm.initialize(
          options: kTestFirebaseOptions,
          config: const NotificationConfig(
            defaultTopics: <String>['all', 'news'],
            awaitDefaultTopicsOnInit: true,
          ),
        );

        expect(
          fcm.topics.confirmedTopics,
          containsAll(<String>['all', 'news']),
        );
        expect(
          messaging.subscribedTopics,
          containsAll(<String>['all', 'news']),
        );
      },
    );

    test('reuses an already-initialized default Firebase app', () async {
      core.hasDefaultApp = true;

      await fcm.initialize(options: kTestFirebaseOptions);

      expect(fcm.isInitialized, isTrue);
      expect(fcm.state.reusedExistingFirebaseApp, isTrue);
      expect(core.initializeCalls, 0);
    });

    test('tolerates duplicate-app FirebaseException gracefully', () async {
      core.failAttempts = 1;
      core.errorToThrow = FirebaseException(
        plugin: 'firebase_core',
        code: 'duplicate-app',
        message: 'Default app already exists',
      );

      await fcm.initialize(options: kTestFirebaseOptions);

      expect(fcm.isInitialized, isTrue);
      expect(fcm.state.reusedExistingFirebaseApp, isTrue);
    });

    test('repeated initialize() calls are idempotent', () async {
      await fcm.initialize(options: kTestFirebaseOptions);
      await fcm.initialize(options: kTestFirebaseOptions);
      await fcm.initialize(options: kTestFirebaseOptions);

      expect(core.initializeCalls, 1);
      expect(local.initializeCalls, 1);
    });

    test(
      'concurrent initialize() calls share a single in-flight initialization',
      () async {
        final gate = Completer<void>();
        core.initCompleter = gate;

        final f1 = fcm.initialize(options: kTestFirebaseOptions);
        final f2 = fcm.initialize(options: kTestFirebaseOptions);
        final f3 = fcm.initialize(options: kTestFirebaseOptions);

        expect(fcm.state.status, InitializationStatus.initializing);
        gate.complete();

        await Future.wait(<Future<void>>[f1, f2, f3]);

        expect(fcm.isInitialized, isTrue);
        expect(core.initializeCalls, 1);
        expect(local.initializeCalls, 1);
      },
    );

    test('recovers cleanly after a failed initialization attempt', () async {
      core.failAttempts = 1;

      await expectLater(
        () => fcm.initialize(options: kTestFirebaseOptions),
        throwsA(isA<FcmInitializationException>()),
      );
      expect(fcm.state.status, InitializationStatus.failed);
      expect(fcm.state.lastError, isA<FcmInitializationException>());

      // Second attempt should recover and succeed.
      await fcm.initialize(options: kTestFirebaseOptions);
      expect(fcm.isInitialized, isTrue);
      expect(fcm.state.status, InitializationStatus.initialized);
    });

    test(
      'does not auto-request permission unless requestPermission is true',
      () async {
        await fcm.initialize(options: kTestFirebaseOptions);
        expect(
          messaging.authorizationStatus,
          AuthorizationStatus.notDetermined,
        );

        await fcm.dispose();
        await fcm.initialize(
          options: kTestFirebaseOptions,
          config: const NotificationConfig(requestPermission: true),
        );
        expect(messaging.authorizationStatus, AuthorizationStatus.authorized);
      },
    );

    test('dispose() cleans up listeners and allows re-initialization', () async {
      await fcm.initialize(options: kTestFirebaseOptions);
      final received = <FcmNotificationMessage>[];
      final sub = fcm.onMessage.listen(received.add);

      await fcm.dispose();
      expect(fcm.state.status, InitializationStatus.disposed);
      expect(fcm.isInitialized, isFalse);

      // Emitting while disposed should not be processed by detached listeners.
      messaging.onMessageController.add(
        const RemoteMessage(messageId: 'ignored-while-disposed'),
      );
      await Future<void>.delayed(Duration.zero);
      expect(received, isEmpty);

      // Re-initializing works seamlessly when closeStreams was false.
      await fcm.initialize(options: kTestFirebaseOptions);
      expect(fcm.isInitialized, isTrue);

      await sub.cancel();
    });

    test(
      'initializeFromFlavor applies profile options, config, and adapters',
      () async {
        String? syncedToken;
        final provider = MapFcmFlavorProvider(
          activeFlavor: 'development',
          profiles: <String, FcmEnvironmentProfile>{
            'development': FcmEnvironmentProfile.development(
              firebaseOptions: kTestFirebaseOptions,
              topicPrefix: 'acme',
              tokenSyncAdapter: CallbackTokenSyncAdapter(
                onSync:
                    (
                      String token, {
                      String? userId,
                      Map<String, Object?>? metadata,
                    }) async {
                      syncedToken = token;
                    },
              ),
            ),
          },
        );

        await fcm.initializeFromFlavor(flavorProvider: provider);
        await Future<void>.delayed(Duration.zero);
        expect(fcm.config.environment, NotificationEnvironment.development);
        expect(fcm.topics.confirmedTopics, contains('acme_development_all'));

        await fcm.tokens.getToken(syncWithBackend: true);
        expect(syncedToken, isNotNull);
      },
    );
  });

  group('Platform compatibility', () {
    test('throws FcmUnsupportedPlatformException on Windows/Linux', () async {
      final fcm = FCMConfig(
        coreAdapter: FakeFirebaseCoreAdapter(),
        messagingAdapter: FakeFirebaseMessagingAdapter(),
        localNotificationAdapter: FakeLocalNotificationAdapter(),
        platformInfo: const PlatformInfo.fixed(FcmPlatform.windows),
        delay: noDelay,
      );

      await expectLater(
        () => fcm.initialize(options: kTestFirebaseOptions),
        throwsA(
          isA<FcmUnsupportedPlatformException>().having(
            (e) => e.platform,
            'platform',
            'windows',
          ),
        ),
      );
      await fcm.dispose(closeStreams: true);
    });

    test('requires FirebaseOptions on Web', () async {
      final fcm = FCMConfig(
        coreAdapter: FakeFirebaseCoreAdapter(),
        messagingAdapter: FakeFirebaseMessagingAdapter(),
        localNotificationAdapter: FakeLocalNotificationAdapter(),
        platformInfo: const PlatformInfo.fixed(FcmPlatform.web),
        delay: noDelay,
      );

      await expectLater(
        () => fcm.initialize(),
        throwsA(
          isA<FcmInitializationException>().having(
            (e) => e.code,
            'code',
            'missing_firebase_options',
          ),
        ),
      );
      await fcm.dispose(closeStreams: true);
    });

    test(
      'sets Apple foreground presentation options explicitly on iOS/macOS',
      () async {
        final messaging = FakeFirebaseMessagingAdapter();
        final fcm = FCMConfig(
          coreAdapter: FakeFirebaseCoreAdapter(),
          messagingAdapter: messaging,
          localNotificationAdapter: FakeLocalNotificationAdapter(),
          platformInfo: const PlatformInfo.fixed(FcmPlatform.macos),
          delay: noDelay,
        );

        await fcm.initialize(
          options: kTestFirebaseOptions,
          config: const NotificationConfig(
            foregroundPresentation: ForegroundPresentationConfig(
              presentAlertOnApple: true,
              presentBadgeOnApple: false,
              presentSoundOnApple: true,
            ),
          ),
        );

        expect(messaging.lastAppleAlert, isTrue);
        expect(messaging.lastAppleBadge, isFalse);
        expect(messaging.lastAppleSound, isTrue);

        await fcm.dispose(closeStreams: true);
        await messaging.close();
      },
    );
  });
}
