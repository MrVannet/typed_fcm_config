import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';

import '../core/firebase_adapters.dart';
import '../enums/notification_source.dart';
import '../models/fcm_notification_message.dart';

/// Utilities for registering and running FCM background message handlers in a
/// background Dart isolate.
///
/// Important requirements for Flutter / Firebase Messaging background handlers:
/// 1. The handler MUST be a top-level or static function (never an anonymous
///    closure or instance method).
/// 2. Annotate the handler with `@pragma('vm:entry-point')` so Dart AOT tree
///    shaking preserves it in release builds.
/// 3. Never access Flutter widgets, `BuildContext`, `Navigator`, or router
///    state from a background isolate — UI is not attached.
/// 4. Call [ensureFirebaseInitializedInBackground] before using any Firebase
///    plugin inside the background handler.
class BackgroundMessageSupport {
  const BackgroundMessageSupport._();

  /// Registers a top-level `@pragma('vm:entry-point')` [handler] with Firebase
  /// Messaging.
  ///
  /// Call this early in `main()` before `runApp()`.
  static void registerHandler(
    BackgroundMessageHandler handler, {
    FirebaseMessagingAdapter? messagingAdapter,
  }) {
    final adapter = messagingAdapter ?? DefaultFirebaseMessagingAdapter();
    adapter.registerBackgroundHandler(handler);
  }

  /// Ensures Firebase is initialized inside a background isolate safely,
  /// tolerating already-initialized apps and duplicate-app races.
  static Future<void> ensureFirebaseInitializedInBackground({
    FirebaseOptions? options,
    FirebaseCoreAdapter? coreAdapter,
  }) async {
    final adapter = coreAdapter ?? const DefaultFirebaseCoreAdapter();
    if (adapter.hasDefaultApp) {
      return;
    }
    try {
      await adapter.initializeApp(options: options);
    } on FirebaseException catch (error) {
      if (error.code != 'duplicate-app') {
        rethrow;
      }
    }
  }

  /// Parses a [RemoteMessage] received in a background isolate into a strongly
  /// typed [FcmNotificationMessage] tagged with [NotificationSource.background].
  static FcmNotificationMessage parseBackgroundMessage(RemoteMessage message) =>
      FcmNotificationMessage.fromRemoteMessage(
        message,
        source: NotificationSource.background,
      );
}
