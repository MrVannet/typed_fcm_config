/// Lifecycle status of [FCMConfig] initialization.
enum InitializationStatus {
  /// The package has not been initialized yet.
  uninitialized,

  /// Initialization is currently in progress.
  initializing,

  /// Initialization completed successfully and services are ready.
  initialized,

  /// The last initialization attempt failed; calling `initialize()` again
  /// will attempt recovery.
  failed,

  /// The instance was explicitly disposed and can be initialized again.
  disposed,
}
