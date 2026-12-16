import '../config/retry_policy.dart';
import '../interfaces/fcm_logger.dart';

/// Function signature for delaying between retries (injectable for tests).
typedef DelayFunction = Future<void> Function(Duration duration);

/// Executes asynchronous operations with exponential backoff according to a
/// [RetryPolicy], ensuring permanent errors are never retried.
class RetryExecutor {
  /// Creates a [RetryExecutor].
  RetryExecutor({required this.policy, this.logger, DelayFunction? delay})
    : _delay = delay ?? Future<void>.delayed;

  /// Active retry policy.
  final RetryPolicy policy;

  /// Optional logger notified on retry attempts.
  final FcmLogger? logger;

  final DelayFunction _delay;

  /// Executes [operation], retrying transient errors up to
  /// [RetryPolicy.maxAttempts].
  Future<T> execute<T>(
    Future<T> Function() operation, {
    required String operationName,
  }) async {
    var attempt = 0;
    while (true) {
      attempt++;
      try {
        return await operation();
      } catch (error, stackTrace) {
        final canRetry =
            attempt < policy.maxAttempts &&
            (policy.shouldRetry ?? RetryPolicy.defaultShouldRetry)(error);

        if (!canRetry) {
          Error.throwWithStackTrace(error, stackTrace);
        }

        final delay = policy.delayForAttempt(attempt);
        logger?.warning(
          'Retrying $operationName (attempt ${attempt + 1}/${policy.maxAttempts}) '
          'after ${delay.inMilliseconds}ms.',
          error: error,
        );
        if (delay > Duration.zero) {
          await _delay(delay);
        }
      }
    }
  }
}
