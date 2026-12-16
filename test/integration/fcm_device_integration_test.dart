// Device Integration Test Harness Template (Requires Configured Firebase Project)
//
// This test is intentionally skipped by default in automated unit test runs
// because real Firebase Cloud Messaging delivery requires:
// 1. A real Firebase project and generated `firebase_options.dart`.
// 2. Physical Android / iOS / macOS device or configured HTTPS Web browser.
// 3. Valid APNs key (.p8) uploaded to Firebase Console for Apple targets.
//
// Run manually on a configured device with:
//   flutter test test/integration/fcm_device_integration_test.dart --dart-define=RUN_LIVE_FCM_TESTS=true

import 'package:flutter_test/flutter_test.dart';
import 'package:typed_fcm_config/typed_fcm_config.dart';

const bool _runLiveTests = bool.fromEnvironment('RUN_LIVE_FCM_TESTS');

void main() {
  group(
    'Live Firebase Device Integration Tests',
    () {
      test('initializes real Firebase and retrieves a device token', () async {
        await FCMConfig.instance.initialize(
          config: const NotificationConfig(
            environment: NotificationEnvironment.development,
            enableLogging: true,
          ),
        );

        final token = await FCMConfig.instance.tokens.getToken();
        expect(token, isNotEmpty);

        await FCMConfig.instance.topics.subscribe('integration_test');
        await FCMConfig.instance.topics.unsubscribe('integration_test');
        await FCMConfig.instance.dispose();
      });
    },
    skip: _runLiveTests
        ? false
        : 'Skipped by default: requires a configured Firebase project and physical device.',
  );
}
