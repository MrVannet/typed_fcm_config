import 'package:meta/meta.dart';

import '../enums/log_level.dart';
import '../exceptions/fcm_config_exception.dart';
import '../models/notification_permission_result.dart';
import '../models/route_allowlist.dart';
import '../utils/topic_validator.dart';
import 'foreground_presentation_config.dart';
import 'notification_channel_config.dart';
import 'notification_environment.dart';
import 'retry_policy.dart';

/// Strongly typed, extensible configuration for `FCMConfig.initialize()`.
@immutable
class NotificationConfig {
  /// Creates a [NotificationConfig].
  const NotificationConfig({
    this.environment = NotificationEnvironment.production,
    this.defaultTopics = const <String>[],
    this.topicPrefix,
    this.prefixTopicsWithEnvironment = false,
    this.topicSeparator = '_',
    this.enableLogging = false,
    this.minLogLevel = LogLevel.info,
    this.requestPermission = false,
    this.permissionRequestOptions =
        const NotificationPermissionRequestOptions(),
    this.webVapidKey,
    this.webServiceWorkerScriptPath,
    this.defaultAndroidIcon = '@mipmap/ic_launcher',
    this.channels = const <NotificationChannelConfig>[
      NotificationChannelConfig.defaultChannel,
    ],
    this.defaultChannelId,
    this.foregroundPresentation = const ForegroundPresentationConfig(),
    this.retryPolicy = const RetryPolicy(),
    this.apnsTokenTimeout = const Duration(seconds: 5),
    this.apnsTokenPollInterval = const Duration(milliseconds: 250),
    this.autoSyncTopicsOnTokenRefresh = true,
    this.subscribeDefaultTopicsOnInit = true,
    this.awaitDefaultTopicsOnInit = false,
    this.routeAllowlist,
    this.deduplicationCacheSize = 200,
    this.deduplicationTtl = const Duration(minutes: 10),
    this.enableLocalNotifications = true,
    this.metadata = const <String, Object?>{},
  });

  /// Environment identifier (e.g. `'development'`, `'staging'`, `'production'`,
  /// or a custom environment name).
  final String environment;

  /// Default topics to register and subscribe to during initialization.
  ///
  /// Example: `['all', 'announcements']`.
  final List<String> defaultTopics;

  /// Optional custom prefix prepended to topic names (e.g. `'myapp'`).
  final String? topicPrefix;

  /// When `true`, prepends [environment] to resolved topic names (e.g.
  /// `staging_news`).
  final bool prefixTopicsWithEnvironment;

  /// Separator joining prefix segments and topic names (must be a valid FCM
  /// topic character, default `'_'`).
  final String topicSeparator;

  /// Enables internal diagnostic logging. Disabled (`false`) by default to
  /// prevent accidental production log noise.
  final bool enableLogging;

  /// Minimum severity emitted when [enableLogging] is `true`.
  final LogLevel minLogLevel;

  /// Whether to request OS notification permissions during `initialize()`.
  ///
  /// Defaults to `false` so consuming apps control when to prompt the user.
  final bool requestPermission;

  /// Options forwarded when requesting notification permissions.
  final NotificationPermissionRequestOptions permissionRequestOptions;

  /// Optional Web Push VAPID public key required by FCM on Flutter Web.
  final String? webVapidKey;

  /// Optional custom service worker path on Flutter Web (must be relative to
  /// the root of `web/`).
  final String? webServiceWorkerScriptPath;

  /// Android drawable resource name used as the default small notification
  /// icon (e.g. `'@mipmap/ic_launcher'` or `'@drawable/ic_stat_notify'`).
  final String defaultAndroidIcon;

  /// Notification channels registered on Android during initialization.
  final List<NotificationChannelConfig> channels;

  /// Default channel ID used when a notification payload does not specify one.
  /// Falls back to the first channel in [channels] or
  /// [NotificationChannelConfig.defaultChannel].
  final String? defaultChannelId;

  /// Controls foreground presentation behavior and duplicate alert prevention.
  final ForegroundPresentationConfig foregroundPresentation;

  /// Retry policy applied to transient token and topic failures.
  final RetryPolicy retryPolicy;

  /// Maximum duration to wait for an APNs token on iOS/macOS before failing
  /// or proceeding with diagnostics.
  final Duration apnsTokenTimeout;

  /// Polling interval while waiting for APNs token availability on Apple
  /// platforms.
  final Duration apnsTokenPollInterval;

  /// Whether desired topic subscriptions should be automatically re-synced
  /// when the FCM token refreshes.
  final bool autoSyncTopicsOnTokenRefresh;

  /// Whether [defaultTopics] should be subscribed automatically at the end of
  /// `initialize()`.
  final bool subscribeDefaultTopicsOnInit;

  /// Whether `initialize()` should await [defaultTopics] server confirmation
  /// before completing.
  ///
  /// Defaults to `false` so cold-start `main()` is never blocked by slow APNs
  /// registration or offline topic retries. Default topics are still recorded
  /// in `topics.desiredTopics` synchronously and subscribed in the background.
  /// Set to `true` only when you explicitly want `initialize()` to block until
  /// default topic subscriptions complete.
  final bool awaitDefaultTopicsOnInit;

  /// Route allowlist enforcing which in-app routes may be opened from
  /// untrusted notification payloads.
  ///
  /// When omitted, defaults to [RouteAllowlist.internalOnly] for safe internal
  /// paths while blocking external schemes and path traversal.
  final RouteAllowlist? routeAllowlist;

  /// Maximum number of message IDs tracked for deduplication.
  final int deduplicationCacheSize;

  /// Time-to-live for deduplication entries.
  final Duration deduplicationTtl;

  /// Whether to initialize `flutter_local_notifications`.
  final bool enableLocalNotifications;

  /// Optional extensible metadata attached to this configuration (e.g. flavor
  /// info, app version, backend tags).
  final Map<String, Object?> metadata;

  /// Resolved default channel ID.
  String get effectiveDefaultChannelId =>
      defaultChannelId ??
      (channels.isNotEmpty
          ? channels.first.id
          : NotificationChannelConfig.defaultChannel.id);

  /// Validates all configuration parameters and throws
  /// [FcmInitializationException] with code `invalid_config` on failure.
  void validate() {
    if (!NotificationEnvironment.isValid(environment)) {
      throw FcmInitializationException(
        'Invalid environment "$environment". Must match ^[a-zA-Z0-9_-]{1,64}\$.',
        code: 'invalid_config',
      );
    }

    if (topicSeparator.isNotEmpty && !TopicValidator.isValid(topicSeparator)) {
      throw FcmInitializationException(
        'Invalid topicSeparator "$topicSeparator". Must contain valid FCM topic characters.',
        code: 'invalid_config',
      );
    }

    if (topicPrefix != null && topicPrefix!.isNotEmpty) {
      try {
        TopicValidator.validatePrefix(topicPrefix!);
      } on FcmInvalidTopicException catch (error, stackTrace) {
        throw FcmInitializationException(
          error.message,
          code: 'invalid_config',
          cause: error,
          stackTrace: stackTrace,
        );
      }
    }

    for (final topic in defaultTopics) {
      final resolved = resolveTopicName(topic);
      try {
        TopicValidator.validate(resolved);
      } on FcmInvalidTopicException catch (error, stackTrace) {
        throw FcmInitializationException(
          'Invalid default topic "$topic" (resolved: "$resolved"): ${error.message}',
          code: 'invalid_config',
          cause: error,
          stackTrace: stackTrace,
        );
      }
    }

    if (defaultAndroidIcon.trim().isEmpty) {
      throw const FcmInitializationException(
        'defaultAndroidIcon must not be empty.',
        code: 'invalid_config',
      );
    }

    final seenChannelIds = <String>{};
    for (final channel in channels) {
      channel.validate();
      if (!seenChannelIds.add(channel.id)) {
        throw FcmInitializationException(
          'Duplicate notification channel ID "${channel.id}".',
          code: 'invalid_config',
        );
      }
    }

    if (defaultChannelId != null &&
        channels.isNotEmpty &&
        !seenChannelIds.contains(defaultChannelId)) {
      throw FcmInitializationException(
        'defaultChannelId "$defaultChannelId" does not match any configured channel.',
        code: 'invalid_config',
      );
    }

    retryPolicy.validate();

    if (apnsTokenTimeout.isNegative) {
      throw const FcmInitializationException(
        'apnsTokenTimeout cannot be negative.',
        code: 'invalid_config',
      );
    }
    if (apnsTokenPollInterval <= Duration.zero) {
      throw const FcmInitializationException(
        'apnsTokenPollInterval must be greater than zero.',
        code: 'invalid_config',
      );
    }
    if (deduplicationCacheSize < 1) {
      throw const FcmInitializationException(
        'deduplicationCacheSize must be at least 1.',
        code: 'invalid_config',
      );
    }
    if (deduplicationTtl.isNegative) {
      throw const FcmInitializationException(
        'deduplicationTtl cannot be negative.',
        code: 'invalid_config',
      );
    }
  }

  /// Resolves a raw [topic] by applying configured [topicPrefix] and/or
  /// [environment] prefixing.
  String resolveTopicName(String topic) {
    final trimmed = topic.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    final segments = <String>[];
    if (topicPrefix != null && topicPrefix!.trim().isNotEmpty) {
      segments.add(topicPrefix!.trim());
    }
    if (prefixTopicsWithEnvironment) {
      segments.add(environment.trim());
    }
    if (segments.isEmpty) {
      return trimmed;
    }
    final prefix = '${segments.join(topicSeparator)}$topicSeparator';
    if (trimmed.startsWith(prefix)) {
      return trimmed;
    }
    return '$prefix$trimmed';
  }

  /// Returns a copy of this configuration with selected fields replaced.
  NotificationConfig copyWith({
    String? environment,
    List<String>? defaultTopics,
    String? topicPrefix,
    bool? prefixTopicsWithEnvironment,
    String? topicSeparator,
    bool? enableLogging,
    LogLevel? minLogLevel,
    bool? requestPermission,
    NotificationPermissionRequestOptions? permissionRequestOptions,
    String? webVapidKey,
    String? webServiceWorkerScriptPath,
    String? defaultAndroidIcon,
    List<NotificationChannelConfig>? channels,
    String? defaultChannelId,
    ForegroundPresentationConfig? foregroundPresentation,
    RetryPolicy? retryPolicy,
    Duration? apnsTokenTimeout,
    Duration? apnsTokenPollInterval,
    bool? autoSyncTopicsOnTokenRefresh,
    bool? subscribeDefaultTopicsOnInit,
    bool? awaitDefaultTopicsOnInit,
    RouteAllowlist? routeAllowlist,
    int? deduplicationCacheSize,
    Duration? deduplicationTtl,
    bool? enableLocalNotifications,
    Map<String, Object?>? metadata,
  }) => NotificationConfig(
    environment: environment ?? this.environment,
    defaultTopics: defaultTopics ?? this.defaultTopics,
    topicPrefix: topicPrefix ?? this.topicPrefix,
    prefixTopicsWithEnvironment:
        prefixTopicsWithEnvironment ?? this.prefixTopicsWithEnvironment,
    topicSeparator: topicSeparator ?? this.topicSeparator,
    enableLogging: enableLogging ?? this.enableLogging,
    minLogLevel: minLogLevel ?? this.minLogLevel,
    requestPermission: requestPermission ?? this.requestPermission,
    permissionRequestOptions:
        permissionRequestOptions ?? this.permissionRequestOptions,
    webVapidKey: webVapidKey ?? this.webVapidKey,
    webServiceWorkerScriptPath:
        webServiceWorkerScriptPath ?? this.webServiceWorkerScriptPath,
    defaultAndroidIcon: defaultAndroidIcon ?? this.defaultAndroidIcon,
    channels: channels ?? this.channels,
    defaultChannelId: defaultChannelId ?? this.defaultChannelId,
    foregroundPresentation:
        foregroundPresentation ?? this.foregroundPresentation,
    retryPolicy: retryPolicy ?? this.retryPolicy,
    apnsTokenTimeout: apnsTokenTimeout ?? this.apnsTokenTimeout,
    apnsTokenPollInterval: apnsTokenPollInterval ?? this.apnsTokenPollInterval,
    autoSyncTopicsOnTokenRefresh:
        autoSyncTopicsOnTokenRefresh ?? this.autoSyncTopicsOnTokenRefresh,
    subscribeDefaultTopicsOnInit:
        subscribeDefaultTopicsOnInit ?? this.subscribeDefaultTopicsOnInit,
    awaitDefaultTopicsOnInit:
        awaitDefaultTopicsOnInit ?? this.awaitDefaultTopicsOnInit,
    routeAllowlist: routeAllowlist ?? this.routeAllowlist,
    deduplicationCacheSize:
        deduplicationCacheSize ?? this.deduplicationCacheSize,
    deduplicationTtl: deduplicationTtl ?? this.deduplicationTtl,
    enableLocalNotifications:
        enableLocalNotifications ?? this.enableLocalNotifications,
    metadata: metadata ?? this.metadata,
  );
}
