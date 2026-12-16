/// Log severity levels supported by [FcmLogger].
enum LogLevel {
  /// Fine-grained diagnostic output. Disabled by default.
  debug(0),

  /// High-level lifecycle events.
  info(1),

  /// Recoverable issues, skipped operations, or security policy rejections.
  warning(2),

  /// Operation failures and unexpected exceptions.
  error(3),

  /// Disables all log output.
  none(4);

  const LogLevel(this.priority);

  /// Numeric priority used for level comparisons.
  final int priority;

  /// Returns `true` when this level should be emitted given [minLevel].
  bool isEnabledFor(LogLevel minLevel) =>
      this != LogLevel.none &&
      minLevel != LogLevel.none &&
      priority >= minLevel.priority;
}
