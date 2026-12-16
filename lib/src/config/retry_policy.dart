import 'package:firebase_core/firebase_core.dart';
import 'package:meta/meta.dart';

import '../exceptions/fcm_config_exception.dart';

/// Predicate deciding whether a thrown [error] should be retried.
typedef RetryPredicate = bool Function(Object error);

/// Configurable exponential backoff policy for transient FCM operations.
@immutable
class RetryPolicy {
  /// Creates a [RetryPolicy].
  const RetryPolicy({
    this.maxAttempts = 3,
    this.initialDelay = const Duration(milliseconds: 300),
    this.backoffMultiplier = 2.0,
    this.maxDelay = const Duration(seconds: 10),
    this.shouldRetry,
  });

  /// Disables retries (executes each operation once).
  static const RetryPolicy none = RetryPolicy(
    maxAttempts: 1,
    initialDelay: Duration.zero,
    backoffMultiplier: 1.0,
    maxDelay: Duration.zero,
  );

  /// Maximum total attempts including the initial execution (must be >= 1).
  final int maxAttempts;

  /// Delay before the first retry attempt.
  final Duration initialDelay;

  /// Multiplier applied to the delay after each failed attempt.
  final double backoffMultiplier;

  /// Upper bound on delay between attempts.
  final Duration maxDelay;

  /// Optional custom retry predicate. When omitted, defaults to
  /// [defaultShouldRetry].
  final RetryPredicate? shouldRetry;

  /// Validates the retry policy values and throws [FcmInitializationException]
  /// when invalid.
  void validate() {
    if (maxAttempts < 1) {
      throw const FcmInitializationException(
        'RetryPolicy.maxAttempts must be at least 1.',
        code: 'invalid_config',
      );
    }
    if (initialDelay.isNegative) {
      throw const FcmInitializationException(
        'RetryPolicy.initialDelay cannot be negative.',
        code: 'invalid_config',
      );
    }
    if (maxDelay.isNegative) {
      throw const FcmInitializationException(
        'RetryPolicy.maxDelay cannot be negative.',
        code: 'invalid_config',
      );
    }
    if (backoffMultiplier < 1.0) {
      throw const FcmInitializationException(
        'RetryPolicy.backoffMultiplier must be at least 1.0.',
        code: 'invalid_config',
      );
    }
  }

  /// Computes the delay for the 1-based [attempt] (1 = first retry).
  Duration delayForAttempt(int attempt) {
    if (initialDelay == Duration.zero || attempt <= 0) {
      return Duration.zero;
    }
    var millis = initialDelay.inMilliseconds.toDouble();
    for (var i = 1; i < attempt; i++) {
      millis *= backoffMultiplier;
    }
    final computed = Duration(milliseconds: millis.round());
    if (maxDelay > Duration.zero && computed > maxDelay) {
      return maxDelay;
    }
    return computed;
  }

  /// Firebase error codes that represent permanent configuration, permission,
  /// or argument failures and should not be retried automatically.
  static const Set<String> permanentFirebaseErrorCodes = <String>{
    'permission-denied',
    'permission-blocked',
    'unauthenticated',
    'unauthorized',
    'invalid-argument',
    'invalid-vapid-key',
    'invalid-app-credential',
    'missing-app-credential',
    'mismatched-credential',
    'sender-id-mismatch',
    'apns-token-not-set',
    'failed-precondition',
    'unimplemented',
    'unsupported',
    'unsupported-browser',
    'messaging/permission-blocked',
    'messaging/unsupported-browser',
    'messaging/invalid-vapid-key',
    'messaging/failed-service-worker-registration',
  };

  /// Classifies whether an underlying [error] cause represents a transient
  /// condition safe to retry.
  static bool isRetryableCause(Object error) {
    if (error is FcmConfigException) {
      return error.isRetryable;
    }
    if (error is ArgumentError ||
        error is StateError ||
        error is FormatException ||
        error is UnsupportedError ||
        error is TypeError) {
      return false;
    }
    if (error is FirebaseException) {
      final normalized = error.code.trim().toLowerCase();
      if (permanentFirebaseErrorCodes.contains(normalized)) {
        return false;
      }
    }
    return true;
  }

  /// Default retry classifier that avoids retrying permanent errors.
  static bool defaultShouldRetry(Object error) {
    if (error is FcmConfigException) {
      return error.isRetryable;
    }
    return isRetryableCause(error);
  }
}
