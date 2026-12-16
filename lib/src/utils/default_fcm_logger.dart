import 'dart:developer' as developer;

import '../enums/log_level.dart';
import '../interfaces/fcm_logger.dart';
import 'log_redactor.dart';

/// Sink callback invoked by [DefaultFcmLogger] when an entry passes level
/// filtering and redaction.
typedef LogOutputSink =
    void Function(
      LogLevel level,
      String formattedMessage, {
      Object? error,
      StackTrace? stackTrace,
    });

/// Default [FcmLogger] implementation that disables verbose logging by default
/// and automatically redacts tokens and sensitive payload fields.
class DefaultFcmLogger implements FcmLogger {
  /// Creates a [DefaultFcmLogger].
  ///
  /// When [enabled] is `false`, all logs are suppressed unless explicitly
  /// enabled.
  DefaultFcmLogger({
    this.enabled = false,
    this.minLevel = LogLevel.info,
    this.tag = 'typed_fcm_config',
    this._redactor = const LogRedactor(),
    LogOutputSink? sink,
  }) : _sink = sink ?? _defaultDeveloperLogSink;

  /// Whether logging is active. Disabled by default to prevent accidental
  /// production noise or information disclosure.
  final bool enabled;

  /// Minimum [LogLevel] required for a message to be emitted when [enabled]
  /// is `true`.
  final LogLevel minLevel;

  /// Prefix tag included in formatted log messages.
  final String tag;

  final LogRedactor _redactor;
  final LogOutputSink _sink;

  @override
  void debug(String message, {Map<String, Object?>? data}) =>
      log(LogLevel.debug, message, data: data);

  @override
  void info(String message, {Map<String, Object?>? data}) =>
      log(LogLevel.info, message, data: data);

  @override
  void warning(
    String message, {
    Map<String, Object?>? data,
    Object? error,
    StackTrace? stackTrace,
  }) => log(
    LogLevel.warning,
    message,
    data: data,
    error: error,
    stackTrace: stackTrace,
  );

  @override
  void error(
    String message, {
    Map<String, Object?>? data,
    Object? error,
    StackTrace? stackTrace,
  }) => log(
    LogLevel.error,
    message,
    data: data,
    error: error,
    stackTrace: stackTrace,
  );

  @override
  void log(
    LogLevel level,
    String message, {
    Map<String, Object?>? data,
    Object? error,
    StackTrace? stackTrace,
  }) {
    if (!enabled || !level.isEnabledFor(minLevel)) {
      return;
    }

    final sanitizedMessage = _redactor.redactText(message);
    final sanitizedData = data != null ? _redactor.redactMap(data) : null;
    final sanitizedError = error != null
        ? _redactor.redactText(error.toString())
        : null;

    final buffer = StringBuffer(
      '[$tag][${level.name.toUpperCase()}] $sanitizedMessage',
    );
    if (sanitizedData != null && sanitizedData.isNotEmpty) {
      buffer.write(' | data=$sanitizedData');
    }

    _sink(
      level,
      buffer.toString(),
      error: sanitizedError,
      stackTrace: stackTrace,
    );
  }

  static void _defaultDeveloperLogSink(
    LogLevel level,
    String formattedMessage, {
    Object? error,
    StackTrace? stackTrace,
  }) {
    final numericLevel = switch (level) {
      LogLevel.debug => 500,
      LogLevel.info => 800,
      LogLevel.warning => 900,
      LogLevel.error => 1000,
      LogLevel.none => 2000,
    };
    developer.log(
      formattedMessage,
      name: 'typed_fcm_config',
      level: numericLevel,
      error: error,
      stackTrace: stackTrace,
    );
  }
}
