/// Normalized notification permission status across Android, iOS, macOS,
/// and Web.
enum NotificationPermissionStatus {
  /// Notifications are explicitly authorized by the user.
  authorized,

  /// Notifications were denied or blocked by the user.
  denied,

  /// Apple provisional authorization (quiet notifications without prompt).
  provisional,

  /// Permission has not yet been requested from the user.
  undetermined,

  /// Notifications or permission checks are not supported on this platform.
  unsupported,
}
