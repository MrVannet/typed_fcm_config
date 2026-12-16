import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:typed_fcm_config/typed_fcm_config.dart';

import '../fakes/fake_adapters.dart';

void main() {
  group('DeduplicationCache', () {
    test('evicts oldest entries beyond maxEntries and expires after ttl', () {
      var now = DateTime.utc(2026, 12, 16, 12);
      final cache = DeduplicationCache(
        maxEntries: 2,
        ttl: const Duration(minutes: 5),
        clock: () => now,
      );

      expect(cache.addIfAbsent('a'), isTrue);
      expect(cache.addIfAbsent('a'), isFalse);
      expect(cache.addIfAbsent('b'), isTrue);
      expect(cache.addIfAbsent('c'), isTrue); // Evicts 'a'

      expect(cache.contains('a'), isFalse);
      expect(cache.contains('b'), isTrue);
      expect(cache.contains('c'), isTrue);
      expect(cache.length, 2);

      // Advance past TTL -> entries expire.
      now = now.add(const Duration(minutes: 6));
      expect(cache.length, 0);
      expect(cache.addIfAbsent('b'), isTrue);
    });
  });

  group('RetryPolicy & RetryExecutor', () {
    test('computes exponential backoff capped at maxDelay', () {
      const policy = RetryPolicy(
        maxAttempts: 5,
        initialDelay: Duration(milliseconds: 200),
        maxDelay: Duration(milliseconds: 500),
      );

      expect(policy.delayForAttempt(1), const Duration(milliseconds: 200));
      expect(policy.delayForAttempt(2), const Duration(milliseconds: 400));
      expect(policy.delayForAttempt(3), const Duration(milliseconds: 500));
      expect(policy.delayForAttempt(4), const Duration(milliseconds: 500));
    });

    test('never retries permanent exceptions or ArgumentError', () async {
      var attempts = 0;
      final executor = RetryExecutor(
        policy: const RetryPolicy(initialDelay: Duration.zero),
        delay: noDelay,
      );

      await expectLater(
        () => executor.execute<void>(() async {
          attempts++;
          throw const FcmInvalidTopicException('bad topic');
        }, operationName: 'testOp'),
        throwsA(isA<FcmInvalidTopicException>()),
      );
      expect(attempts, 1);

      attempts = 0;
      await expectLater(
        () => executor.execute<void>(() async {
          attempts++;
          throw ArgumentError('permanent');
        }, operationName: 'testArgError'),
        throwsA(isA<ArgumentError>()),
      );
      expect(attempts, 1);
    });
  });

  group('Flavor profiles & NotificationConfig.copyWith', () {
    test(
      'builds development, staging, and production profiles and supports fallback',
      () {
        final staging = FcmEnvironmentProfile.staging(
          firebaseOptions: kTestFirebaseOptions,
          topicPrefix: 'corp',
        );
        final prod = FcmEnvironmentProfile.production(
          firebaseOptions: kTestFirebaseOptions,
        );

        expect(staging.config.environment, NotificationEnvironment.staging);
        expect(staging.config.prefixTopicsWithEnvironment, isTrue);
        expect(prod.config.enableLogging, isFalse);
        expect(prod.config.defaultTopics, <String>['all', 'announcements']);

        final provider = MapFcmFlavorProvider(
          activeFlavor: 'qa',
          fallbackFlavor: 'staging',
          profiles: <String, FcmEnvironmentProfile>{
            'staging': staging,
            'production': prod,
          },
        );
        expect(provider.resolveProfile().environment, 'staging');

        final missingProvider = MapFcmFlavorProvider(
          activeFlavor: 'unknown',
          profiles: <String, FcmEnvironmentProfile>{'production': prod},
        );
        expect(missingProvider.resolveProfile, throwsStateError);

        final copied = prod.config.copyWith(
          environment: 'custom_env',
          enableLogging: true,
          topicPrefix: 'x',
        );
        expect(copied.environment, 'custom_env');
        expect(copied.enableLogging, isTrue);
        expect(copied.resolveTopicName('alerts'), 'x_alerts');
      },
    );
  });

  group('Local notifications, Android 13+ permissions & custom route resolver', () {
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

    test('showSimple displays notification and wraps adapter errors', () async {
      final fcm = FCMConfig(
        coreAdapter: core,
        messagingAdapter: messaging,
        localNotificationAdapter: local,
        platformInfo: const PlatformInfo.fixed(FcmPlatform.android),
        delay: noDelay,
      );
      await fcm.initialize(options: kTestFirebaseOptions);

      await fcm.localNotifications.showSimple(
        id: 101,
        title: 'Simple',
        body: 'Message',
        route: '/home',
      );
      expect(local.shownNotifications, hasLength(1));

      local.throwOnShow = true;
      await expectLater(
        () => fcm.localNotifications.showSimple(
          id: 102,
          title: 'Fail',
          body: 'Now',
        ),
        throwsA(isA<FcmLocalNotificationException>()),
      );

      local.throwOnCancel = true;
      await expectLater(
        () => fcm.localNotifications.cancel(101),
        throwsA(isA<FcmLocalNotificationException>()),
      );

      local.throwOnCancelAll = true;
      await expectLater(
        () => fcm.localNotifications.cancelAll(),
        throwsA(isA<FcmLocalNotificationException>()),
      );

      await fcm.dispose(closeStreams: true);
    });

    test(
      'avoids double-prompting Android 13+ permissions, falls back only when undetermined, and wraps permission errors',
      () async {
        local.androidPermissionGranted = false;
        messaging.requestPermissionResultStatus =
            AuthorizationStatus.authorized;
        final fcm = FCMConfig(
          coreAdapter: core,
          messagingAdapter: messaging,
          localNotificationAdapter: local,
          platformInfo: const PlatformInfo.fixed(FcmPlatform.android),
          delay: noDelay,
        );
        await fcm.initialize(options: kTestFirebaseOptions);

        // When Firebase Messaging resolves the permission status directly,
        // localNotificationAdapter.requestAndroidPermission() is NOT called
        // (preventing duplicate OS dialogs).
        final granted = await fcm.permissions.requestPermission();
        expect(granted.status, NotificationPermissionStatus.authorized);
        expect(messaging.requestPermissionCalls, 1);
        expect(local.requestAndroidPermissionCalls, 0);

        // If Firebase Messaging returns notDetermined on Android, falls back
        // to localNotificationAdapter.requestAndroidPermission().
        messaging.requestPermissionResultStatus =
            AuthorizationStatus.notDetermined;
        final fallbackDenied = await fcm.permissions.requestPermission();
        expect(fallbackDenied.status, NotificationPermissionStatus.denied);
        expect(local.requestAndroidPermissionCalls, 1);

        messaging.throwOnPermissionRequest = true;
        await expectLater(
          () => fcm.permissions.requestPermission(),
          throwsA(isA<FcmPermissionException>()),
        );

        await fcm.dispose(closeStreams: true);
      },
    );

    test(
      'resolves platform-specific channel sounds and supports LocalNotificationOptions builder',
      () async {
        const channel = NotificationChannelConfig(
          id: 'alerts',
          name: 'Urgent Alerts',
          sound: 'fallback_sound',
          androidSound: 'urgent_chime',
          appleSound: 'urgent_chime.caf',
        );
        expect(channel.effectiveAndroidSound, 'urgent_chime');
        expect(channel.effectiveAppleSound, 'urgent_chime.caf');

        const fallbackChannel = NotificationChannelConfig(
          id: 'general',
          name: 'General',
          sound: 'default_chime',
        );
        expect(fallbackChannel.effectiveAndroidSound, 'default_chime');
        expect(fallbackChannel.effectiveAppleSound, 'default_chime');

        final defaultDetails =
            DefaultLocalNotificationAdapter.buildDefaultNotificationDetails(
              channel: channel,
              defaultAndroidIcon: '@mipmap/ic_launcher',
              options: const LocalNotificationOptions(
                subtitle: 'Operations',
                bigText: 'Detailed multi-line maintenance alert body.',
                summaryText: 'Ops Team',
                threadIdentifier: 'ops-thread',
                ongoing: true,
                badgeNumber: 3,
              ),
            );
        expect(defaultDetails.android?.sound?.sound, 'urgent_chime');
        expect(defaultDetails.android?.ongoing, isTrue);
        expect(defaultDetails.android?.subText, 'Operations');
        expect(defaultDetails.android?.styleInformation, isNotNull);
        expect(defaultDetails.iOS?.sound, 'urgent_chime.caf');
        expect(defaultDetails.iOS?.subtitle, 'Operations');
        expect(defaultDetails.iOS?.threadIdentifier, 'ops-thread');
        expect(defaultDetails.iOS?.badgeNumber, 3);
        expect(defaultDetails.macOS?.sound, 'urgent_chime.caf');

        final fcm = FCMConfig(
          coreAdapter: core,
          messagingAdapter: messaging,
          localNotificationAdapter: local,
          platformInfo: const PlatformInfo.fixed(FcmPlatform.android),
          delay: noDelay,
        );

        const builderOptions = LocalNotificationOptions(
          ongoing: true,
          bigText: 'Expanded alert details',
        );

        await fcm.initialize(
          options: kTestFirebaseOptions,
          config: const NotificationConfig(
            channels: <NotificationChannelConfig>[channel],
          ),
          localNotificationOptionsBuilder: (msg, ch) => builderOptions,
        );

        await fcm.localNotifications.showSimple(
          id: 501,
          title: 'Ongoing Alert',
          body: 'Custom options from builder',
          channelId: 'alerts',
        );
        expect(local.shownNotificationOptions.last, same(builderOptions));

        const perCallOverride = LocalNotificationOptions(
          silent: true,
          tag: 'quiet-update',
        );
        await fcm.localNotifications.showSimple(
          id: 502,
          title: 'Override',
          body: 'Per-call override',
          channelId: 'alerts',
          options: perCallOverride,
        );
        expect(local.shownNotificationOptions.last, same(perCallOverride));

        await fcm.dispose(closeStreams: true);
      },
    );

    test(
      'supports custom routeResolver, markNotReady, and tolerates navigator errors',
      () async {
        final logger = RecordingFcmLogger();
        final navigated = <String>[];
        var throwOnNav = false;

        final fcm = FCMConfig(
          coreAdapter: core,
          messagingAdapter: messaging,
          localNotificationAdapter: local,
          platformInfo: const PlatformInfo.fixed(FcmPlatform.android),
          delay: noDelay,
        );

        await fcm.initialize(
          options: kTestFirebaseOptions,
          logger: logger,
          config: const NotificationConfig(
            routeAllowlist: RouteAllowlist(allowedPrefixes: <String>['/chat/']),
          ),
          routeResolver: (FcmNotificationMessage message) {
            final roomId = message.data['roomId'];
            return roomId != null ? '/chat/$roomId' : null;
          },
          navigator: CallbackNotificationNavigator((
            String route,
            FcmNotificationMessage _,
          ) async {
            if (throwOnNav) {
              throw Exception('Router crashed');
            }
            navigated.add(route);
          }),
        );

        await fcm.navigation.markReady();

        messaging.onMessageOpenedAppController.add(
          const RemoteMessage(
            messageId: 'chat-1',
            data: <String, dynamic>{'roomId': 'room-7'},
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(navigated, <String>['/chat/room-7']);

        // Mark not ready -> queues instead of navigating immediately.
        fcm.navigation.markNotReady();
        messaging.onMessageOpenedAppController.add(
          const RemoteMessage(
            messageId: 'chat-2',
            data: <String, dynamic>{'roomId': 'room-8'},
          ),
        );
        await Future<void>.delayed(Duration.zero);
        expect(fcm.navigation.pendingCount, 1);

        // Navigator error is caught and logged cleanly without crashing stream.
        throwOnNav = true;
        await fcm.navigation.markReady();
        expect(logger.entries.any((e) => e.$1 == LogLevel.error), isTrue);

        await fcm.dispose(closeStreams: true);
      },
    );
  });
}
