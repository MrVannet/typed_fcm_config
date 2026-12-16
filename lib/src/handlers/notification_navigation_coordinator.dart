import 'dart:async';

import '../config/notification_config.dart';
import '../exceptions/fcm_config_exception.dart';
import '../interfaces/fcm_logger.dart';
import '../interfaces/notification_navigator.dart';
import '../models/fcm_notification_message.dart';
import '../models/route_allowlist.dart';
import '../utils/deduplication_cache.dart';

/// Callback invoked whenever a notification tap event is accepted (after
/// deduplication), regardless of whether a route is configured.
typedef NotificationOpenedCallback =
    FutureOr<void> Function(FcmNotificationMessage message);

/// Framework-independent coordinator for notification-driven navigation.
///
/// Responsibilities:
/// - Deduplicates notification-open events across terminated launch,
///   background tap, and local notification tap paths.
/// - Extracts target routes using either a custom [NotificationRouteResolver]
///   or `message.route`.
/// - Enforces [RouteAllowlist] validation to reject untrusted/malicious routes.
/// - Buffers pending navigation events until the consuming app signals router
///   readiness via [markReady].
class NotificationNavigationCoordinator {
  /// Creates a [NotificationNavigationCoordinator].
  NotificationNavigationCoordinator({
    required this._getConfig,
    required this._getLogger,
    required this._emitOpened,
    this._navigator,
    this._routeResolver,
    DeduplicationCache? openEventCache,
  }) : _openEventCache = openEventCache ?? DeduplicationCache();

  final NotificationConfig Function() _getConfig;
  final FcmLogger Function() _getLogger;
  final void Function(FcmNotificationMessage message) _emitOpened;

  NotificationNavigator? _navigator;
  NotificationRouteResolver? _routeResolver;
  DeduplicationCache _openEventCache;

  final List<NotificationOpenedCallback> _openedCallbacks =
      <NotificationOpenedCallback>[];
  final List<_PendingNavigation> _pendingQueue = <_PendingNavigation>[];

  bool _isReady = false;

  /// Whether the consuming application's router is currently ready to accept
  /// navigation events.
  bool get isReady => _isReady;

  /// Number of deferred navigation intents queued while waiting for [markReady].
  int get pendingCount => _pendingQueue.length;

  /// Configures the [NotificationNavigator] adapter.
  void setNavigator(NotificationNavigator? navigator) {
    _navigator = navigator;
  }

  /// Configures an optional custom [NotificationRouteResolver].
  void setRouteResolver(NotificationRouteResolver? resolver) {
    _routeResolver = resolver;
  }

  /// Configures deduplication cache parameters (called during initialize).
  void configureCache({required int maxEntries, required Duration ttl}) {
    _openEventCache = DeduplicationCache(maxEntries: maxEntries, ttl: ttl);
  }

  /// Registers a callback invoked when a notification is tapped/opened.
  void addOpenedListener(NotificationOpenedCallback callback) {
    if (!_openedCallbacks.contains(callback)) {
      _openedCallbacks.add(callback);
    }
  }

  /// Unregisters a previously registered opened callback.
  void removeOpenedListener(NotificationOpenedCallback callback) {
    _openedCallbacks.remove(callback);
  }

  /// Marks the consuming application's router as ready and flushes any
  /// buffered terminated-state or pre-ready navigation events.
  Future<void> markReady() async {
    _isReady = true;
    if (_pendingQueue.isEmpty) {
      return;
    }
    final pending = List<_PendingNavigation>.of(_pendingQueue);
    _pendingQueue.clear();
    for (final item in pending) {
      await _executeNavigation(item.route, item.message);
    }
  }

  /// Marks the router as not ready (for example during logout or router
  /// teardown) so subsequent taps are buffered until [markReady] is called.
  void markNotReady() {
    _isReady = false;
  }

  /// Extracts a candidate route from [message] without mutating state.
  String? resolveRoute(FcmNotificationMessage message) {
    final resolver = _routeResolver;
    if (resolver != null) {
      return resolver(message);
    }
    return message.route;
  }

  /// Validates [route] against the active [RouteAllowlist] (defaulting to
  /// [RouteAllowlist.internalOnly]).
  bool isRouteAllowed(String? route) {
    final allowlist =
        _getConfig().routeAllowlist ?? const RouteAllowlist.internalOnly();
    return allowlist.isAllowed(route);
  }

  /// Processes a notification-open event from terminated, background, or local
  /// notification tap sources.
  ///
  /// Returns `true` if the event was accepted (not a duplicate), or `false` if
  /// suppressed as a duplicate open event.
  Future<bool> handleNotificationOpened(FcmNotificationMessage message) async {
    final logger = _getLogger();
    final isNew = _openEventCache.addIfAbsent(message.deduplicationKey);
    if (!isNew) {
      logger.debug(
        'Suppressed duplicate notification-open event.',
        data: <String, Object?>{
          'id': message.id,
          'messageId': message.messageId,
        },
      );
      return false;
    }

    _emitOpened(message);

    for (final callback in List<NotificationOpenedCallback>.of(
      _openedCallbacks,
    )) {
      try {
        await callback(message);
      } catch (error, stackTrace) {
        logger.error(
          'Notification opened callback threw an error.',
          error: error,
          stackTrace: stackTrace,
        );
      }
    }

    final candidateRoute = resolveRoute(message);
    if (candidateRoute == null || candidateRoute.trim().isEmpty) {
      return true;
    }

    if (!isRouteAllowed(candidateRoute)) {
      logger.warning(
        'Blocked navigation to disallowed or unsafe notification route.',
        data: <String, Object?>{
          'route': candidateRoute,
          'messageId': message.messageId,
        },
      );
      return true;
    }

    final normalizedRoute = candidateRoute.trim();
    if (!_isReady || _navigator == null) {
      _pendingQueue.add(_PendingNavigation(normalizedRoute, message));
      logger.debug(
        'Queued notification navigation until router is ready.',
        data: <String, Object?>{'route': normalizedRoute},
      );
      return true;
    }

    await _executeNavigation(normalizedRoute, message);
    return true;
  }

  /// Resets listeners, pending navigation intents, and deduplication cache.
  void reset() {
    _isReady = false;
    _pendingQueue.clear();
    _openedCallbacks.clear();
    _openEventCache.clear();
    _navigator = null;
    _routeResolver = null;
  }

  Future<void> _executeNavigation(
    String route,
    FcmNotificationMessage message,
  ) async {
    final navigator = _navigator;
    if (navigator == null) {
      _pendingQueue.add(_PendingNavigation(route, message));
      return;
    }

    try {
      await navigator.navigate(route, message);
      _getLogger().info(
        'Navigated from notification tap.',
        data: <String, Object?>{'route': route},
      );
    } catch (error, stackTrace) {
      _getLogger().error(
        'NotificationNavigator.navigate failed.',
        data: <String, Object?>{'route': route},
        error: FcmNavigationException(
          'Navigation failed for route "$route".',
          route: route,
          cause: error,
          stackTrace: stackTrace,
        ),
        stackTrace: stackTrace,
      );
    }
  }
}

class _PendingNavigation {
  const _PendingNavigation(this.route, this.message);

  final String route;
  final FcmNotificationMessage message;
}
