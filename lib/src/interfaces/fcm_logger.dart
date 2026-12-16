import '../enums/log_level.dart';

/// Configurable logging interface used across `fcm_config`.
///
/// Implement this interface to route package logs into your application's
/// logging or observability pipeline. Implementations MUST ensure sensitive
/// values (such as FCM tokens and PII) are redacted.
abstract interface class FcmLogger {
  /// Emits a fine-grained diagnostic log entry.
  void debug(String message, {Map<String, Object?>? data});

  /// Emits an informational lifecycle log entry.
  void info(String message, {Map<String, Object?>? data});

  /// Emits a warning for recoverable issues or rejected inputs.
  void warning(
    String message, {
    Map<String, Object?>? data,
    Object? error,
    StackTrace? stackTrace,
  });

  /// Emits an error log entry with optional [error] and [stackTrace].
  void error(
    String message, {
    Map<String, Object?>? data,
    Object? error,
    StackTrace? stackTrace,
  });

  /// Generic structured log entry method.
  void log(
    LogLevel level,
    String message, {
    Map<String, Object?>? data,
    Object? error,
    StackTrace? stackTrace,
  });
}
