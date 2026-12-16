/// Optional local persistence interface for desired FCM topic subscriptions.
///
/// Implement this interface using your preferred storage backend (e.g.
/// `shared_preferences`, `flutter_secure_storage`, `hive`, or SQLite) without
/// forcing storage dependencies into `fcm_config`.
///
/// Note: Persisted topics represent **locally desired** subscriptions, not
/// guaranteed server-side state. Use `TopicService.syncDesiredTopics()` to
/// reconcile desired topics with FCM.
abstract interface class TopicSubscriptionStore {
  /// Loads the set of locally desired resolved topic names.
  Future<Set<String>> loadDesiredTopics();

  /// Persists the complete set of locally desired resolved topic names.
  Future<void> saveDesiredTopics(Set<String> topics);

  /// Clears all persisted desired topic subscriptions.
  Future<void> clear();
}

/// Default in-memory [TopicSubscriptionStore] implementation used when no
/// persistent storage adapter is configured.
class InMemoryTopicSubscriptionStore implements TopicSubscriptionStore {
  /// Creates an [InMemoryTopicSubscriptionStore] with optional [initialTopics].
  InMemoryTopicSubscriptionStore({Set<String>? initialTopics})
    : _topics = Set<String>.from(initialTopics ?? const <String>{});

  Set<String> _topics;

  @override
  Future<Set<String>> loadDesiredTopics() async => Set<String>.from(_topics);

  @override
  Future<void> saveDesiredTopics(Set<String> topics) async {
    _topics = Set<String>.from(topics);
  }

  @override
  Future<void> clear() async {
    _topics = <String>{};
  }
}
