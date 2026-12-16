/// Standard environment identifiers supported by [NotificationConfig].
///
/// Consuming applications may use these built-in constants or pass any valid
/// custom environment identifier string (matching `[a-zA-Z0-9_-]+`).
abstract final class NotificationEnvironment {
  /// Local or shared development environment.
  static const String development = 'development';

  /// Pre-production / QA staging environment.
  static const String staging = 'staging';

  /// Live production environment.
  static const String production = 'production';

  /// Regular expression for valid environment names.
  static final RegExp validPattern = RegExp(r'^[a-zA-Z0-9_-]{1,64}$');

  /// Returns `true` when [environment] is a valid environment identifier.
  static bool isValid(String environment) => validPattern.hasMatch(environment);
}
