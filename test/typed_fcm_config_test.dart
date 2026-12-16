import 'package:flutter_test/flutter_test.dart';
import 'package:typed_fcm_config/typed_fcm_config.dart';

void main() {
  test('public barrel exports core typed_fcm_config API', () {
    expect(FCMConfig.instance, isA<FCMConfig>());
    expect(NotificationEnvironment.production, 'production');
    expect(NotificationChannelConfig.defaultChannel.id, 'fcm_default_channel');
  });
}
