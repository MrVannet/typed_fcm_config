import 'package:meta/meta.dart';

import '../enums/initialization_status.dart';
import '../exceptions/fcm_config_exception.dart';

/// Immutable snapshot of [FCMConfig] initialization state.
@immutable
class InitializationState {
  /// Creates an [InitializationState].
  const InitializationState({
    required this.status,
    this.initializedAt,
    this.lastError,
    this.reusedExistingFirebaseApp = false,
  });

  /// Initial uninitialized state.
  static const InitializationState uninitialized = InitializationState(
    status: InitializationStatus.uninitialized,
  );

  /// Current initialization lifecycle status.
  final InitializationStatus status;

  /// Timestamp when initialization last succeeded.
  final DateTime? initializedAt;

  /// Last initialization error if [status] is [InitializationStatus.failed].
  final FcmConfigException? lastError;

  /// Whether initialization reused an already-initialized default Firebase app.
  final bool reusedExistingFirebaseApp;

  /// Convenience flag indicating whether initialization completed successfully.
  bool get isInitialized => status == InitializationStatus.initialized;

  /// Convenience flag indicating whether initialization is currently running.
  bool get isInitializing => status == InitializationStatus.initializing;

  /// Convenience flag indicating whether the last initialization attempt failed.
  bool get hasFailed => status == InitializationStatus.failed;

  @override
  String toString() =>
      'InitializationState(status: ${status.name}, '
      'reusedExistingFirebaseApp: $reusedExistingFirebaseApp, '
      'initializedAt: $initializedAt)';
}
