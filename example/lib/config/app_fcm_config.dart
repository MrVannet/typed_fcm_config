import 'package:typed_fcm_config/typed_fcm_config.dart';
import 'package:flutter/material.dart';
import 'package:typed_flavor_config/typed_flavor_config.dart';

import '../firebase_options_placeholder.dart';

/// Shared notification channels demonstrated by the example app.
class AppChannels {
  const AppChannels._();

  static const NotificationChannelConfig general = NotificationChannelConfig(
    id: 'general_channel',
    name: 'General Updates',
    description: 'General announcements and app updates.',
    importance: NotificationImportance.high,
    priority: NotificationPriority.high,
  );

  static const NotificationChannelConfig promotions = NotificationChannelConfig(
    id: 'promotions_channel',
    name: 'Promotions & Offers',
    description: 'Special offers, discounts, and marketing campaigns.',
    importance: NotificationImportance.defaultImportance,
    priority: NotificationPriority.defaultPriority,
    enableVibration: false,
  );

  static const NotificationChannelConfig alerts = NotificationChannelConfig(
    id: 'alerts_channel',
    name: 'Urgent Alerts',
    description: 'Critical operational and maintenance notifications.',
    importance: NotificationImportance.max,
    priority: NotificationPriority.max,
    enableLights: true,
  );

  static const List<NotificationChannelConfig> all =
      <NotificationChannelConfig>[general, promotions, alerts];
}

/// Ordered list of all 4 flavors configured in this example app.
const List<Flavor> kAppFlavors = <Flavor>[
  Flavor.dev,
  Flavor.staging,
  Flavor.uat,
  Flavor.prod,
];

/// Example topic presets matching common mobile app segments.
const List<String> kAppPresetTopics = <String>[
  'all',
  'news',
  'promotions',
  'announcements',
  'language_km',
  'language_en',
  'maintenance',
];

/// Route allowlist enforcing that notification taps only open permitted
/// in-app destinations.
const RouteAllowlist kAppRouteAllowlist = RouteAllowlist(
  exactRoutes: <String>{'/', '/notifications', '/announcements', '/settings'},
  allowedPrefixes: <String>['/details/'],
);

/// Resolves a [Flavor] from a `--dart-define=FLAVOR=...` string, defaulting to
/// [Flavor.dev].
Flavor resolveAppFlavor(String raw) {
  final normalized = raw.trim().toLowerCase();
  for (final flavor in kAppFlavors) {
    if (flavor.name == normalized) {
      return flavor;
    }
  }
  return Flavor.dev;
}

/// Loads the bundled JSON asset (`config/<flavor>.json`) into a validated
/// [FlavorConfig] using `typed_flavor_config`'s [JsonLoader].
Future<FlavorConfig> loadAppFlavorConfig(Flavor flavor) =>
    JsonLoader.load('config/${flavor.name}.json');

/// Returns a distinct [FlavorBanner] ribbon color per non-production flavor.
Color bannerColorForFlavor(Flavor flavor) => switch (flavor.name) {
  'dev' => Colors.teal,
  'staging' => Colors.deepOrange,
  'uat' => Colors.purple,
  _ => Colors.blueGrey,
};

/// Bridges `typed_flavor_config`'s [FlavorConfig] into `fcm_config`'s
/// [FcmFlavorProvider] interface without coupling the core `fcm_config`
/// package to `typed_flavor_config`.
class AppFlavorFcmProvider implements FcmFlavorProvider {
  const AppFlavorFcmProvider({
    required this.flavorConfig,
    required this.tokenSyncAdapterFactory,
    this.useNativeFirebaseConfig = false,
  });

  final FlavorConfig flavorConfig;
  final TokenSyncAdapter Function(String apiBaseUrl) tokenSyncAdapterFactory;

  /// When `true` (e.g. live Firebase mode on Android/iOS), omits Dart
  /// placeholder [FirebaseOptions] so `firebase_core` initializes directly
  /// from the flavor's native `google-services.json` / `GoogleService-Info.plist`.
  final bool useNativeFirebaseConfig;

  @override
  FcmEnvironmentProfile resolveProfile() {
    final env = flavorConfig.flavor.name;
    final firebaseOptions = useNativeFirebaseConfig
        ? null
        : switch (env) {
            'dev' => AppFirebaseOptions.dev,
            'staging' => AppFirebaseOptions.staging,
            'uat' => AppFirebaseOptions.uat,
            _ => AppFirebaseOptions.prod,
          };

    final defaultTopics = <String>[
      'all',
      if (flavorConfig.isFeatureEnabled('promoNotifications'))
        'promotions'
      else
        'announcements',
    ];

    return FcmEnvironmentProfile(
      environment: env,
      firebaseOptions: firebaseOptions,
      tokenSyncAdapter: tokenSyncAdapterFactory(flavorConfig.baseUrl),
      expectedAndroidApplicationId: flavorConfig.applicationId,
      expectedIosBundleId: flavorConfig.applicationId,
      config: NotificationConfig(
        environment: env,
        defaultTopics: defaultTopics,
        topicPrefix: flavorConfig.variable('topicPrefix') ?? 'fcmconfig',
        prefixTopicsWithEnvironment: true,
        enableLogging: flavorConfig.enableLogging,
        minLogLevel: flavorConfig.isProduction
            ? LogLevel.warning
            : (flavorConfig.isFeatureEnabled('debugTools')
                  ? LogLevel.debug
                  : LogLevel.info),
        requestPermission: false,
        channels: AppChannels.all,
        defaultChannelId:
            flavorConfig.variable('defaultChannelId') ?? 'general_channel',
        routeAllowlist: kAppRouteAllowlist,
        metadata: <String, Object?>{
          'appName': flavorConfig.appName,
          'apiBaseUrl': flavorConfig.baseUrl,
          'applicationId': flavorConfig.applicationId,
          'isProduction': flavorConfig.isProduction,
        },
      ),
    );
  }
}
