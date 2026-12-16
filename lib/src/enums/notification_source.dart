/// Application lifecycle source from which a notification was received.
enum NotificationSource {
  /// Received via FCM while the application was in the foreground.
  foreground,

  /// Received or tapped while the application was in the background.
  background,

  /// Launched the application from a terminated state.
  terminated,

  /// Created or tapped via the local notification subsystem.
  local,

  /// Constructed manually or deserialized without an explicit source.
  unknown,
}
