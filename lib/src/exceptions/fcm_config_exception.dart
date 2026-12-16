import '../utils/log_redactor.dart';

/// Base exception type for all errors raised by `fcm_config`.
///
/// Preserves the original [cause] and [stackTrace] where available while
/// redacting sensitive token values in [toString].
sealed class FcmConfigException implements Exception {
  /// Creates an [FcmConfigException].
  const FcmConfigException({
    required this.code,
    required this.message,
    this.cause,
    this.stackTrace,
    this.isRetryable = false,
  });

  /// Machine-readable error code (e.g. `not_initialized`, `invalid_topic`).
  final String code;

  /// Human-readable description of the error.
  final String message;

  /// Underlying exception or error, if any.
  final Object? cause;

  /// Stack trace associated with [cause], if captured.
  final StackTrace? stackTrace;

  /// Whether this error represents a transient condition safe to retry.
  final bool isRetryable;

  static const LogRedactor _redactor = LogRedactor();

  @override
  String toString() {
    final sanitizedMessage = _redactor.redactText(message);
    final sanitizedCause = cause != null
        ? _redactor.redactText(cause.toString())
        : null;
    final buffer = StringBuffer('$runtimeType($code): $sanitizedMessage');
    if (sanitizedCause != null && sanitizedCause.isNotEmpty) {
      buffer.write(' [cause: $sanitizedCause]');
    }
    return buffer.toString();
  }
}

/// Thrown when Firebase or `fcm_config` initialization fails.
final class FcmInitializationException extends FcmConfigException {
  /// Creates an [FcmInitializationException].
  const FcmInitializationException(
    String message, {
    super.code = 'initialization_failed',
    super.cause,
    super.stackTrace,
    super.isRetryable = false,
  }) : super(message: message);
}

/// Thrown when a package operation is invoked before `FCMConfig.initialize()`
/// has succeeded.
final class FcmNotInitializedException extends FcmConfigException {
  /// Creates an [FcmNotInitializedException].
  const FcmNotInitializedException([
    String message =
        'FCMConfig has not been initialized. Call FCMConfig.instance.initialize() first.',
  ]) : super(code: 'not_initialized', message: message, isRetryable: false);
}

/// Thrown when FCM or APNs token retrieval, deletion, or sync fails.
final class FcmTokenException extends FcmConfigException {
  /// Creates an [FcmTokenException].
  const FcmTokenException(
    String message, {
    super.code = 'token_error',
    super.cause,
    super.stackTrace,
    super.isRetryable = true,
  }) : super(message: message);
}

/// Thrown when subscribing to or unsubscribing from a topic fails.
final class FcmTopicException extends FcmConfigException {
  /// Creates an [FcmTopicException].
  const FcmTopicException(
    String message, {
    this.topic,
    super.code = 'topic_error',
    super.cause,
    super.stackTrace,
    super.isRetryable = true,
  }) : super(message: message);

  /// The resolved topic name involved in the failure, if known.
  final String? topic;
}

/// Thrown when a topic name fails Firebase FCM topic validation rules.
final class FcmInvalidTopicException extends FcmConfigException {
  /// Creates an [FcmInvalidTopicException].
  const FcmInvalidTopicException(this.topic, {String? reason})
    : super(
        code: 'invalid_topic',
        message:
            reason ??
            'Invalid FCM topic name "$topic". Topics must be 1..900 characters matching ^[a-zA-Z0-9-_.~%]+\$.',
        isRetryable: false,
      );

  /// The invalid topic name supplied by the caller.
  final String topic;
}

/// Thrown when requesting or querying notification permissions fails.
final class FcmPermissionException extends FcmConfigException {
  /// Creates an [FcmPermissionException].
  const FcmPermissionException(
    String message, {
    super.code = 'permission_error',
    super.cause,
    super.stackTrace,
    super.isRetryable = false,
  }) : super(message: message);
}

/// Thrown when local notification initialization, channel creation, display,
/// or cancellation fails.
final class FcmLocalNotificationException extends FcmConfigException {
  /// Creates an [FcmLocalNotificationException].
  const FcmLocalNotificationException(
    String message, {
    super.code = 'local_notification_error',
    super.cause,
    super.stackTrace,
    super.isRetryable = false,
  }) : super(message: message);
}

/// Thrown when an operation is not supported on the current platform.
final class FcmUnsupportedPlatformException extends FcmConfigException {
  /// Creates an [FcmUnsupportedPlatformException].
  const FcmUnsupportedPlatformException(
    String message, {
    this.platform,
    this.operation,
  }) : super(
         code: 'unsupported_platform',
         message: message,
         isRetryable: false,
       );

  /// Name of the current platform where the call was attempted.
  final String? platform;

  /// Operation that is unsupported on [platform].
  final String? operation;
}

/// Thrown when notification payload parsing fails on malformed data.
final class FcmPayloadException extends FcmConfigException {
  /// Creates an [FcmPayloadException].
  const FcmPayloadException(
    String message, {
    super.code = 'invalid_payload',
    super.cause,
    super.stackTrace,
  }) : super(message: message, isRetryable: false);
}

/// Thrown when notification navigation fails or a route is rejected.
final class FcmNavigationException extends FcmConfigException {
  /// Creates an [FcmNavigationException].
  const FcmNavigationException(
    String message, {
    this.route,
    super.code = 'navigation_error',
    super.cause,
    super.stackTrace,
  }) : super(message: message, isRetryable: false);

  /// The route associated with the error, if any.
  final String? route;
}
