import 'package:meta/meta.dart';

/// Allowlist validator protecting notification-driven navigation against
/// untrusted or malicious routes from push payloads.
///
/// Always rejects empty routes, path traversal (`..`), control characters,
/// and arbitrary external URI schemes (such as `javascript:`, `file:`,
/// `intent:`, or unexpected external hosts).
@immutable
class RouteAllowlist {
  /// Creates a [RouteAllowlist].
  ///
  /// At least one rule ([exactRoutes], [allowedPrefixes], or [allowedPatterns])
  /// must match for a route to be allowed unless [allowAllInternalRoutes] is
  /// explicitly set to `true`.
  const RouteAllowlist({
    this.exactRoutes = const <String>{},
    this.allowedPrefixes = const <String>[],
    this.allowedPatterns = const <RegExp>[],
    this.allowAllInternalRoutes = false,
  });

  /// Permits any safe internal path starting with `/` (while still blocking
  /// external schemes, protocol-relative URLs `//`, control chars, and `..`).
  ///
  /// For high-security production apps, prefer defining explicit [exactRoutes],
  /// [allowedPrefixes], or [allowedPatterns].
  const RouteAllowlist.internalOnly()
    : exactRoutes = const <String>{},
      allowedPrefixes = const <String>[],
      allowedPatterns = const <RegExp>[],
      allowAllInternalRoutes = true;

  /// Exact route paths permitted (e.g. `{'/home', '/notifications'}`).
  final Set<String> exactRoutes;

  /// Route prefixes permitted (e.g. `['/orders/', '/chat/']`).
  final List<String> allowedPrefixes;

  /// Regular expressions matching permitted route paths.
  final List<RegExp> allowedPatterns;

  /// When `true`, allows any syntactically safe internal `/...` path.
  final bool allowAllInternalRoutes;

  static final RegExp _controlCharsPattern = RegExp(r'[\x00-\x1F\x7F]');
  static final RegExp _schemePattern = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*:');

  /// Returns `true` if [route] passes both basic safety checks and allowlist
  /// matching rules.
  bool isAllowed(String? route) {
    if (route == null) {
      return false;
    }
    final trimmed = route.trim();
    if (trimmed.isEmpty) {
      return false;
    }
    if (!isSyntacticallySafeInternalRoute(trimmed)) {
      return false;
    }

    final pathOnly = _extractPath(trimmed);
    if (allowAllInternalRoutes) {
      return true;
    }
    if (exactRoutes.contains(trimmed) || exactRoutes.contains(pathOnly)) {
      return true;
    }
    for (final prefix in allowedPrefixes) {
      if (trimmed.startsWith(prefix) || pathOnly.startsWith(prefix)) {
        return true;
      }
    }
    for (final pattern in allowedPatterns) {
      if (pattern.hasMatch(trimmed) || pattern.hasMatch(pathOnly)) {
        return true;
      }
    }
    return false;
  }

  /// Validates that [route] is a safe internal app path starting with a single
  /// `/` and containing no URI schemes, protocol-relative hosts, control
  /// characters, or path traversal sequences.
  static bool isSyntacticallySafeInternalRoute(String route) {
    if (!route.startsWith('/') || route.startsWith('//')) {
      return false;
    }
    if (_schemePattern.hasMatch(route)) {
      return false;
    }
    if (_controlCharsPattern.hasMatch(route)) {
      return false;
    }
    if (route.contains('\\') ||
        route.contains('..') ||
        route.toLowerCase().contains('%2e%2e')) {
      return false;
    }
    final uri = Uri.tryParse(route);
    if (uri == null || uri.hasScheme || uri.hasAuthority) {
      return false;
    }
    return true;
  }

  static String _extractPath(String route) {
    final uri = Uri.tryParse(route);
    return uri?.path ?? route;
  }
}
