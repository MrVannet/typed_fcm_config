/// Optional backend adapter for managing FCM topic subscriptions on platforms
/// that do not support client-side topic subscription (such as Flutter Web),
/// or when an application prefers server-side topic management via Firebase
/// Admin SDK.
abstract interface class TopicBackendAdapter {
  /// Requests the backend to subscribe [token] to [topic].
  Future<void> subscribe({required String token, required String topic});

  /// Requests the backend to unsubscribe [token] from [topic].
  Future<void> unsubscribe({required String token, required String topic});
}

/// Callback-based convenience implementation of [TopicBackendAdapter].
class CallbackTopicBackendAdapter implements TopicBackendAdapter {
  /// Creates a [CallbackTopicBackendAdapter].
  const CallbackTopicBackendAdapter({
    required this.onSubscribe,
    required this.onUnsubscribe,
  });

  /// Callback invoked to subscribe [token] to [topic] via backend API.
  final Future<void> Function({required String token, required String topic})
  onSubscribe;

  /// Callback invoked to unsubscribe [token] from [topic] via backend API.
  final Future<void> Function({required String token, required String topic})
  onUnsubscribe;

  @override
  Future<void> subscribe({required String token, required String topic}) =>
      onSubscribe(token: token, topic: topic);

  @override
  Future<void> unsubscribe({required String token, required String topic}) =>
      onUnsubscribe(token: token, topic: topic);
}
