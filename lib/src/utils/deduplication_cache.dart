import 'dart:collection';

/// Bounded FIFO deduplication cache used to prevent duplicate foreground
/// notification presentations and duplicate notification-open events.
class DeduplicationCache {
  /// Creates a [DeduplicationCache] holding at most [maxEntries] keys and
  /// optionally expiring entries after [ttl].
  DeduplicationCache({
    this.maxEntries = 200,
    this.ttl = const Duration(minutes: 10),
    DateTime Function()? clock,
  }) : assert(maxEntries > 0, 'maxEntries must be greater than 0'),
       _clock = clock ?? DateTime.now;

  /// Maximum number of keys retained in memory.
  final int maxEntries;

  /// Duration after which an entry is considered expired.
  final Duration ttl;

  final DateTime Function() _clock;
  final LinkedHashMap<String, DateTime> _entries =
      LinkedHashMap<String, DateTime>();

  /// Records [key] and returns `true` if it was newly added, or `false` if it
  /// was already seen within [ttl].
  bool addIfAbsent(String key) {
    final now = _clock();
    _evictExpired(now);

    if (_entries.containsKey(key)) {
      return false;
    }

    if (_entries.length >= maxEntries) {
      _entries.remove(_entries.keys.first);
    }
    _entries[key] = now;
    return true;
  }

  /// Returns `true` if [key] is currently recorded and unexpired.
  bool contains(String key) {
    _evictExpired(_clock());
    return _entries.containsKey(key);
  }

  /// Clears all cached keys.
  void clear() => _entries.clear();

  /// Number of currently cached entries.
  int get length {
    _evictExpired(_clock());
    return _entries.length;
  }

  void _evictExpired(DateTime now) {
    if (ttl <= Duration.zero) {
      _entries.clear();
      return;
    }
    final expiredKeys = <String>[];
    for (final entry in _entries.entries) {
      if (now.difference(entry.value) >= ttl) {
        expiredKeys.add(entry.key);
      } else {
        break;
      }
    }
    for (final key in expiredKeys) {
      _entries.remove(key);
    }
  }
}
