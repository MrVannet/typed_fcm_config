/// Production-ready Flutter package for Firebase Cloud Messaging (FCM),
/// device token management, topic subscriptions, local notifications,
/// permission handling, and secure notification navigation.
library;

// Re-export key Firebase & local notification types needed by consuming
// applications when calling FCMConfig.initialize(), customizing
// NotificationDetails, or registering background handlers.
export 'package:firebase_core/firebase_core.dart' show FirebaseOptions;
export 'package:firebase_messaging/firebase_messaging.dart'
    show BackgroundMessageHandler, RemoteMessage;
export 'package:flutter_local_notifications/flutter_local_notifications.dart'
    show
        AndroidNotificationDetails,
        DarwinNotificationDetails,
        NotificationDetails,
        WebNotificationDetails;

// Config
export 'src/config/flavor_config_adapter.dart';
export 'src/config/foreground_presentation_config.dart';
export 'src/config/notification_channel_config.dart';
export 'src/config/notification_config.dart';
export 'src/config/notification_environment.dart';
export 'src/config/retry_policy.dart';

// Core
export 'src/core/fcm_config.dart';
export 'src/core/firebase_adapters.dart';
export 'src/core/firebase_initializer.dart';
export 'src/core/initialization_state.dart';
export 'src/core/platform_info.dart';

// Enums
export 'src/enums/initialization_status.dart';
export 'src/enums/log_level.dart';
export 'src/enums/notification_importance.dart';
export 'src/enums/notification_permission_status.dart';
export 'src/enums/notification_priority.dart';
export 'src/enums/notification_source.dart';

// Exceptions
export 'src/exceptions/fcm_config_exception.dart';

// Handlers
export 'src/handlers/background_message_handler.dart';
export 'src/handlers/foreground_message_handler.dart';
export 'src/handlers/notification_navigation_coordinator.dart';

// Interfaces
export 'src/interfaces/fcm_logger.dart';
export 'src/interfaces/notification_navigator.dart';
export 'src/interfaces/token_sync_adapter.dart';
export 'src/interfaces/topic_backend_adapter.dart';
export 'src/interfaces/topic_subscription_store.dart';

// Models
export 'src/models/fcm_notification_message.dart';
export 'src/models/notification_permission_result.dart';
export 'src/models/notification_type.dart';
export 'src/models/route_allowlist.dart';
export 'src/models/topic_models.dart';

// Services
export 'src/services/local_notification_service.dart';
export 'src/services/permission_service.dart';
export 'src/services/token_service.dart';
export 'src/services/topic_service.dart';

// Utils
export 'src/utils/deduplication_cache.dart';
export 'src/utils/default_fcm_logger.dart';
export 'src/utils/log_redactor.dart';
export 'src/utils/retry_executor.dart';
export 'src/utils/topic_validator.dart';
