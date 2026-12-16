import 'package:firebase_core/firebase_core.dart';

import '../exceptions/fcm_config_exception.dart';
import '../interfaces/fcm_logger.dart';
import 'firebase_adapters.dart';
import 'platform_info.dart';

/// Result returned by [FirebaseInitializer.ensureInitialized].
class FirebaseInitializationResult {
  /// Creates a [FirebaseInitializationResult].
  const FirebaseInitializationResult({required this.reusedExistingApp});

  /// `true` when an already-initialized default Firebase app was detected and
  /// reused.
  final bool reusedExistingApp;
}

/// Safely initializes the default Firebase application while tolerating
/// pre-initialized apps and duplicate-app races.
class FirebaseInitializer {
  /// Creates a [FirebaseInitializer].
  const FirebaseInitializer({
    required this._coreAdapter,
    required this._platformInfo,
    this.logger,
  });

  final FirebaseCoreAdapter _coreAdapter;
  final PlatformInfo _platformInfo;

  /// Optional logger.
  final FcmLogger? logger;

  /// Ensures a default Firebase application exists.
  ///
  /// Throws [FcmUnsupportedPlatformException] on unsupported platforms and
  /// [FcmInitializationException] on Firebase initialization failures.
  Future<FirebaseInitializationResult> ensureInitialized({
    FirebaseOptions? options,
  }) async {
    if (!_platformInfo.isFcmSupported) {
      throw FcmUnsupportedPlatformException(
        'Firebase Cloud Messaging is not supported on ${_platformInfo.current.name}.',
        platform: _platformInfo.current.name,
        operation: 'initialize',
      );
    }

    if (_coreAdapter.hasDefaultApp) {
      logger?.info('Reusing already-initialized default Firebase application.');
      return const FirebaseInitializationResult(reusedExistingApp: true);
    }

    if (_platformInfo.isWeb && options == null) {
      throw const FcmInitializationException(
        'FirebaseOptions are required when initializing Firebase on Web.',
        code: 'missing_firebase_options',
      );
    }

    try {
      await _coreAdapter.initializeApp(options: options);
      logger?.info('Initialized default Firebase application.');
      return const FirebaseInitializationResult(reusedExistingApp: false);
    } on FirebaseException catch (error, stackTrace) {
      if (error.code == 'duplicate-app') {
        logger?.info(
          'Detected duplicate default Firebase app during initialization; reusing existing app.',
        );
        return const FirebaseInitializationResult(reusedExistingApp: true);
      }
      throw FcmInitializationException(
        'Firebase initialization failed (${error.code}): ${error.message ?? error.toString()}',
        code: 'firebase_init_failed',
        cause: error,
        stackTrace: stackTrace,
        isRetryable: true,
      );
    } catch (error, stackTrace) {
      if (error is FcmConfigException) {
        rethrow;
      }
      throw FcmInitializationException(
        'Unexpected error during Firebase initialization.',
        code: 'firebase_init_failed',
        cause: error,
        stackTrace: stackTrace,
        isRetryable: true,
      );
    }
  }
}
