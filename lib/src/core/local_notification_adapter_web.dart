import 'dart:js_interop';
import 'dart:js_interop_unsafe';

import '../config/notification_channel_config.dart';
import '../models/fcm_notification_message.dart';
import '../models/local_notification_options.dart';
import 'firebase_adapters.dart';

@JS('Notification')
extension type _JsNotification._(JSObject _) implements JSObject {
  external factory _JsNotification(String title, [JSObject? options]);

  @JS('permission')
  external static String get permission;

  external void close();

  external set onclick(JSFunction? handler);
}

/// WASM-compatible [LocalNotificationAdapter] for Flutter Web backed directly
/// by the Browser Notifications API via `dart:js_interop` (zero `dart:io`
/// imports).
class DefaultLocalNotificationAdapter implements LocalNotificationAdapter {
  /// Creates a Web [DefaultLocalNotificationAdapter].
  DefaultLocalNotificationAdapter({Object? plugin, this.optionsBuilder});

  /// Optional global builder customizing [LocalNotificationOptions] before
  /// display.
  final LocalNotificationOptionsBuilder? optionsBuilder;

  final Map<int, _JsNotification> _activeNotifications =
      <int, _JsNotification>{};
  void Function(LocalNotificationTapEvent event)? _onNotificationTap;

  bool get _isBrowserNotificationSupported =>
      globalContext.hasProperty('Notification'.toJS).toDart;

  @override
  Future<bool> initialize({
    required String defaultAndroidIcon,
    required List<NotificationChannelConfig> channels,
    required void Function(LocalNotificationTapEvent event) onNotificationTap,
    BackgroundLocalNotificationCallback? onBackgroundNotificationTap,
  }) async {
    _onNotificationTap = onNotificationTap;
    return _isBrowserNotificationSupported;
  }

  @override
  Future<LocalNotificationTapEvent?> getLaunchNotification() async => null;

  @override
  Future<bool?> requestAndroidPermission() async => null;

  @override
  Future<void> show({
    required FcmNotificationMessage message,
    required NotificationChannelConfig channel,
    required String defaultAndroidIcon,
    String? payload,
    LocalNotificationOptions? options,
  }) async {
    if (!_isBrowserNotificationSupported ||
        _JsNotification.permission != 'granted') {
      return;
    }

    final builder = optionsBuilder;
    final resolvedOptions =
        options ?? (builder != null ? await builder(message, channel) : null);

    final jsOptions = JSObject();
    if (message.body != null && message.body!.isNotEmpty) {
      jsOptions.setProperty('body'.toJS, message.body!.toJS);
    }
    if (message.imageUrl != null && message.imageUrl!.isNotEmpty) {
      jsOptions.setProperty('icon'.toJS, message.imageUrl!.toJS);
    }
    final tag = resolvedOptions?.tag;
    if (tag != null && tag.isNotEmpty) {
      jsOptions.setProperty('tag'.toJS, tag.toJS);
    }
    if (resolvedOptions?.silent ?? false) {
      jsOptions.setProperty('silent'.toJS, true.toJS);
    }

    final notification = _JsNotification(message.title ?? '', jsOptions);
    final effectivePayload = payload ?? message.toPayloadString();

    notification.onclick = (() {
      _onNotificationTap?.call(
        LocalNotificationTapEvent(id: message.id, payload: effectivePayload),
      );
      notification.close();
      _activeNotifications.remove(message.id);
    }).toJS;

    _activeNotifications[message.id]?.close();
    _activeNotifications[message.id] = notification;
  }

  @override
  Future<void> cancel(int id) async {
    _activeNotifications.remove(id)?.close();
  }

  @override
  Future<void> cancelAll() async {
    for (final notification in _activeNotifications.values) {
      notification.close();
    }
    _activeNotifications.clear();
  }
}
