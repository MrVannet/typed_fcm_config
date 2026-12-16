import 'package:firebase_core/firebase_core.dart';
import 'package:meta/meta.dart';

import '../enums/log_level.dart';
import '../interfaces/token_sync_adapter.dart';
import '../interfaces/topic_backend_adapter.dart';
import 'notification_channel_config.dart';
import 'notification_config.dart';
import 'notification_environment.dart';

/// Environment-specific bundle combining [FirebaseOptions],
/// [NotificationConfig], and optional backend adapters for a single flavor
/// (such as `development`, `staging`, or `production`).
///
/// Native Android `applicationId` and iOS/macOS bundle identifiers MUST be
/// configured in your consuming application's native build flavors. They are
/// never mutated dynamically by `fcm_config`.
@immutable
class FcmEnvironmentProfile {
  /// Creates an [FcmEnvironmentProfile].
  const FcmEnvironmentProfile({
    required this.environment,
    required this.config,
    this.firebaseOptions,
    this.tokenSyncAdapter,
    this.topicBackendAdapter,
    this.expectedAndroidApplicationId,
    this.expectedIosBundleId,
  });

  /// Creates a development-friendly profile with debug logging enabled and
  /// environment-prefixed topics.
  factory FcmEnvironmentProfile.development({
    FirebaseOptions? firebaseOptions,
    List<String> defaultTopics = const <String>['all'],
    String? topicPrefix,
    String? webVapidKey,
    List<NotificationChannelConfig> channels =
        const <NotificationChannelConfig>[
          NotificationChannelConfig.defaultChannel,
        ],
    TokenSyncAdapter? tokenSyncAdapter,
    TopicBackendAdapter? topicBackendAdapter,
    String? expectedAndroidApplicationId,
    String? expectedIosBundleId,
  }) => FcmEnvironmentProfile(
    environment: NotificationEnvironment.development,
    firebaseOptions: firebaseOptions,
    tokenSyncAdapter: tokenSyncAdapter,
    topicBackendAdapter: topicBackendAdapter,
    expectedAndroidApplicationId: expectedAndroidApplicationId,
    expectedIosBundleId: expectedIosBundleId,
    config: NotificationConfig(
      environment: NotificationEnvironment.development,
      defaultTopics: defaultTopics,
      topicPrefix: topicPrefix,
      prefixTopicsWithEnvironment: true,
      enableLogging: true,
      minLogLevel: LogLevel.debug,
      webVapidKey: webVapidKey,
      channels: channels,
    ),
  );

  /// Creates a staging profile with info logging and environment-prefixed
  /// topics.
  factory FcmEnvironmentProfile.staging({
    FirebaseOptions? firebaseOptions,
    List<String> defaultTopics = const <String>['all'],
    String? topicPrefix,
    String? webVapidKey,
    List<NotificationChannelConfig> channels =
        const <NotificationChannelConfig>[
          NotificationChannelConfig.defaultChannel,
        ],
    TokenSyncAdapter? tokenSyncAdapter,
    TopicBackendAdapter? topicBackendAdapter,
    String? expectedAndroidApplicationId,
    String? expectedIosBundleId,
  }) => FcmEnvironmentProfile(
    environment: NotificationEnvironment.staging,
    firebaseOptions: firebaseOptions,
    tokenSyncAdapter: tokenSyncAdapter,
    topicBackendAdapter: topicBackendAdapter,
    expectedAndroidApplicationId: expectedAndroidApplicationId,
    expectedIosBundleId: expectedIosBundleId,
    config: NotificationConfig(
      environment: NotificationEnvironment.staging,
      defaultTopics: defaultTopics,
      topicPrefix: topicPrefix,
      prefixTopicsWithEnvironment: true,
      enableLogging: true,
      webVapidKey: webVapidKey,
      channels: channels,
    ),
  );

  /// Creates a hardened production profile with verbose logging disabled.
  factory FcmEnvironmentProfile.production({
    FirebaseOptions? firebaseOptions,
    List<String> defaultTopics = const <String>['all', 'announcements'],
    String? topicPrefix,
    bool prefixTopicsWithEnvironment = false,
    String? webVapidKey,
    List<NotificationChannelConfig> channels =
        const <NotificationChannelConfig>[
          NotificationChannelConfig.defaultChannel,
        ],
    TokenSyncAdapter? tokenSyncAdapter,
    TopicBackendAdapter? topicBackendAdapter,
    String? expectedAndroidApplicationId,
    String? expectedIosBundleId,
  }) => FcmEnvironmentProfile(
    environment: NotificationEnvironment.production,
    firebaseOptions: firebaseOptions,
    tokenSyncAdapter: tokenSyncAdapter,
    topicBackendAdapter: topicBackendAdapter,
    expectedAndroidApplicationId: expectedAndroidApplicationId,
    expectedIosBundleId: expectedIosBundleId,
    config: NotificationConfig(
      defaultTopics: defaultTopics,
      topicPrefix: topicPrefix,
      prefixTopicsWithEnvironment: prefixTopicsWithEnvironment,
      minLogLevel: LogLevel.warning,
      webVapidKey: webVapidKey,
      channels: channels,
    ),
  );

  /// Environment identifier (e.g. `development`, `staging`, `production`, or custom).
  final String environment;

  /// Firebase project options for this environment.
  final FirebaseOptions? firebaseOptions;

  /// Notification configuration for this environment.
  final NotificationConfig config;

  /// Optional backend token sync adapter targeting this environment's API.
  final TokenSyncAdapter? tokenSyncAdapter;

  /// Optional backend topic adapter targeting this environment's API.
  final TopicBackendAdapter? topicBackendAdapter;

  /// Informational Android `applicationId` configured in Gradle for this
  /// flavor (for diagnostics/documentation only; never mutated at runtime).
  final String? expectedAndroidApplicationId;

  /// Informational iOS/macOS bundle identifier configured in Xcode for this
  /// flavor (for diagnostics/documentation only; never mutated at runtime).
  final String? expectedIosBundleId;
}

/// Optional adapter interface allowing consuming applications using an external
/// flavor package (such as `flavor_config`) to supply the active
/// [FcmEnvironmentProfile] cleanly without coupling `fcm_config` to that
/// package.
abstract interface class FcmFlavorProvider {
  /// Resolves the active [FcmEnvironmentProfile] for the current app flavor.
  FcmEnvironmentProfile resolveProfile();
}

/// Map-backed [FcmFlavorProvider] that resolves profiles by flavor name.
class MapFcmFlavorProvider implements FcmFlavorProvider {
  /// Creates a [MapFcmFlavorProvider].
  MapFcmFlavorProvider({
    required this.activeFlavor,
    required Map<String, FcmEnvironmentProfile> profiles,
    this.fallbackFlavor,
  }) : profiles = Map<String, FcmEnvironmentProfile>.unmodifiable(profiles);

  /// Currently active flavor name (e.g. from `--dart-define=FLAVOR=staging`
  /// or `FlavorConfig.instance.name`).
  final String activeFlavor;

  /// Registered environment profiles keyed by flavor name.
  final Map<String, FcmEnvironmentProfile> profiles;

  /// Optional fallback flavor name if [activeFlavor] is not registered.
  final String? fallbackFlavor;

  @override
  FcmEnvironmentProfile resolveProfile() {
    final profile =
        profiles[activeFlavor] ??
        (fallbackFlavor != null ? profiles[fallbackFlavor!] : null);
    if (profile == null) {
      throw StateError(
        'No FcmEnvironmentProfile registered for flavor "$activeFlavor". '
        'Available flavors: ${profiles.keys.join(', ')}.',
      );
    }
    return profile;
  }
}
