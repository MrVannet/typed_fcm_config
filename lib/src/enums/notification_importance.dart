/// Cross-platform notification importance levels mapped to Android
/// `Importance` values when creating notification channels.
enum NotificationImportance {
  /// No notification is shown.
  none,

  /// Minimum importance; no sound or visual interruption.
  min,

  /// Low importance; appears in shade without sound.
  low,

  /// Default importance; makes sound and appears in status bar.
  defaultImportance,

  /// High importance; makes sound and appears as heads-up notification.
  high,

  /// Maximum importance; urgent heads-up notification.
  max,
}
