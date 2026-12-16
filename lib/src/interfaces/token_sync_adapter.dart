/// Interface for synchronizing FCM device tokens with a consuming app's
/// backend API without coupling `fcm_config` to any specific HTTP client or
/// backend provider.
abstract interface class TokenSyncAdapter {
  /// Registers or updates [token] on the backend, optionally associated with
  /// [userId] and custom [metadata] (such as platform, app version, locale).
  Future<void> syncToken(
    String token, {
    String? userId,
    Map<String, Object?>? metadata,
  });

  /// Called when Firebase rotates the device registration token.
  ///
  /// Defaults to calling [syncToken] in implementations that don't distinguish
  /// initial sync from rotation.
  Future<void> onTokenRefresh(
    String newToken, {
    String? previousToken,
    String? userId,
  });

  /// Removes or unbinds [token] on the backend (typically during user logout
  /// or explicit token deletion).
  Future<void> removeToken(String token, {String? userId});
}

/// Callback-based convenience implementation of [TokenSyncAdapter].
class CallbackTokenSyncAdapter implements TokenSyncAdapter {
  /// Creates a [CallbackTokenSyncAdapter].
  const CallbackTokenSyncAdapter({
    required this.onSync,
    this.onRefresh,
    this.onRemove,
  });

  /// Callback invoked when syncing a token to the backend.
  final Future<void> Function(
    String token, {
    String? userId,
    Map<String, Object?>? metadata,
  })
  onSync;

  /// Optional callback invoked when a token refreshes. Falls back to [onSync]
  /// when omitted.
  final Future<void> Function(
    String newToken, {
    String? previousToken,
    String? userId,
  })?
  onRefresh;

  /// Optional callback invoked when a token is removed/deleted.
  final Future<void> Function(String token, {String? userId})? onRemove;

  @override
  Future<void> syncToken(
    String token, {
    String? userId,
    Map<String, Object?>? metadata,
  }) => onSync(token, userId: userId, metadata: metadata);

  @override
  Future<void> onTokenRefresh(
    String newToken, {
    String? previousToken,
    String? userId,
  }) {
    final handler = onRefresh;
    if (handler != null) {
      return handler(newToken, previousToken: previousToken, userId: userId);
    }
    return onSync(newToken, userId: userId);
  }

  @override
  Future<void> removeToken(String token, {String? userId}) async {
    final handler = onRemove;
    if (handler != null) {
      await handler(token, userId: userId);
    }
  }
}
