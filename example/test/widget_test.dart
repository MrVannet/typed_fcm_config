import 'package:fcm_config_example/main.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:typed_flavor_config/typed_flavor_config.dart';

void main() {
  tearDown(FlavorConfig.reset);

  testWidgets(
    'Example app loads typed_flavor_config JSON, renders FlavorBanner, and switches to prod',
    (WidgetTester tester) async {
      await tester.pumpWidget(const FcmConfigExampleApp(initialDemoMode: true));
      await tester.pump(const Duration(milliseconds: 600));
      await tester.pumpAndSettle();

      // Default dev flavor loaded from config/dev.json
      expect(find.text('FCM Config Dev'), findsOneWidget);
      expect(
        find.text('1. Initialization & Flavor (typed_flavor_config)'),
        findsOneWidget,
      );
      expect(
        find.text('Application / Bundle ID: com.fcmconfig.dev'),
        findsOneWidget,
      );
      expect(
        find.text('API Base URL: https://api-dev.fcmconfig.example.com'),
        findsOneWidget,
      );
      // FlavorBanner renders a Banner widget in non-production flavors.
      expect(find.byType(Banner), findsOneWidget);

      // Switch to Prod flavor at runtime.
      await tester.tap(find.text('Prod'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      for (var i = 0; i < 4; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
      await tester.pumpAndSettle();

      expect(find.text('FCM Config'), findsOneWidget);
      expect(
        find.text('Application / Bundle ID: com.fcmconfig.mobile'),
        findsOneWidget,
      );
      expect(
        find.text('API Base URL: https://api.fcmconfig.example.com'),
        findsOneWidget,
      );
      expect(
        find.text('Logging enabled: false | debugTools: false'),
        findsOneWidget,
      );
      // FlavorBanner automatically hides in production.
      expect(find.byType(Banner), findsNothing);

      await tester.scrollUntilVisible(
        find.text('3. Topic Subscriptions'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('3. Topic Subscriptions'), findsOneWidget);
    },
  );

  testWidgets(
    'Killed-app cold start notification tap navigates directly to NotificationDetailScreen',
    (WidgetTester tester) async {
      await tester.pumpWidget(
        FcmConfigExampleApp(
          initialDemoMode: true,
          initialFlavorConfig: FlavorConfig(
            flavor: Flavor.dev,
            app: const AppConfig(
              name: 'FCM Config Dev',
              applicationId: 'com.fcmconfig.dev',
              enableLogging: true,
            ),
            api: ApiConfig(baseUrl: 'https://api-dev.fcmconfig.example.com'),
            features: const <String, bool>{
              'promoNotifications': true,
              'debugTools': true,
            },
            variables: const <String, String>{
              'topicPrefix': 'fcmconfig',
              'defaultChannelId': 'general_channel',
            },
          ),
          simulatedInitialMessage: const RemoteMessage(
            messageId: 'killed-msg-99',
            notification: RemoteNotification(
              title: 'Killed App Push',
              body: 'Opened from terminated state',
            ),
            data: <String, dynamic>{
              'route': '/details/order-99',
              'orderId': '99',
            },
          ),
        ),
      );
      for (var i = 0; i < 6; i++) {
        await tester.pump(const Duration(milliseconds: 150));
      }
      await tester.pumpAndSettle();

      expect(find.text('Destination: /details/order-99'), findsOneWidget);
      expect(find.text('Killed App Push'), findsOneWidget);
      expect(find.text('Opened from terminated state'), findsOneWidget);
      expect(find.text('Source: terminated'), findsOneWidget);
      expect(find.text('orderId: 99'), findsOneWidget);
    },
  );
}
