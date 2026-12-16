import 'package:meta/meta.dart';

import '../exceptions/fcm_config_exception.dart';

/// Represents the failure of an individual topic during a batch operation.
@immutable
class TopicOperationFailure {
  /// Creates a [TopicOperationFailure].
  const TopicOperationFailure({
    required this.topic,
    required this.resolvedTopic,
    required this.error,
  });

  /// Original topic name supplied by the caller.
  final String topic;

  /// Resolved topic name after applying prefix/environment formatting.
  final String resolvedTopic;

  /// Structured exception describing why the topic operation failed.
  final FcmConfigException error;

  @override
  String toString() =>
      'TopicOperationFailure(topic: $topic, resolvedTopic: $resolvedTopic, error: $error)';
}

/// Aggregated result of a batch topic subscribe, unsubscribe, or sync call.
///
/// Batch operations never abort on the first failure; every topic's outcome is
/// reported individually in [succeeded] or [failures].
@immutable
class TopicBatchResult {
  /// Creates a [TopicBatchResult].
  TopicBatchResult({
    required List<String> succeeded,
    required List<TopicOperationFailure> failures,
  }) : succeeded = List<String>.unmodifiable(succeeded),
       failures = List<TopicOperationFailure>.unmodifiable(failures);

  /// Empty successful batch result.
  const TopicBatchResult.empty()
    : succeeded = const <String>[],
      failures = const <TopicOperationFailure>[];

  /// Resolved topic names that succeeded.
  final List<String> succeeded;

  /// Individual topic operations that failed.
  final List<TopicOperationFailure> failures;

  /// Returns `true` if every requested topic succeeded.
  bool get isCompleteSuccess => failures.isEmpty;

  /// Returns `true` if at least one topic failed.
  bool get hasFailures => failures.isNotEmpty;

  /// Returns `true` if some topics succeeded while others failed.
  bool get isPartialSuccess => succeeded.isNotEmpty && failures.isNotEmpty;

  @override
  String toString() =>
      'TopicBatchResult(succeeded: ${succeeded.length}, failures: ${failures.length})';
}

/// Snapshot distinguishing locally tracked **desired** topic subscriptions
/// from **server-confirmed** subscriptions in the current runtime session.
@immutable
class TopicSubscriptionState {
  /// Creates a [TopicSubscriptionState].
  TopicSubscriptionState({
    required Set<String> desiredTopics,
    required Set<String> confirmedTopics,
  }) : desiredTopics = Set<String>.unmodifiable(desiredTopics),
       confirmedTopics = Set<String>.unmodifiable(confirmedTopics);

  /// Topics the application intends to be subscribed to (may be persisted
  /// locally and restored across launches).
  final Set<String> desiredTopics;

  /// Topics confirmed as subscribed with FCM (or the configured backend
  /// adapter) during the active session.
  final Set<String> confirmedTopics;

  /// Desired topics that have not yet been confirmed with the server.
  Set<String> get pendingConfirmation =>
      Set<String>.unmodifiable(desiredTopics.difference(confirmedTopics));

  /// Returns `true` when all desired topics are confirmed.
  bool get isSynchronized => pendingConfirmation.isEmpty;

  @override
  String toString() =>
      'TopicSubscriptionState(desired: ${desiredTopics.length}, '
      'confirmed: ${confirmedTopics.length}, pending: ${pendingConfirmation.length})';
}
