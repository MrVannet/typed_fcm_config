import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:meta/meta.dart';

import '../enums/notification_source.dart';
import '../exceptions/fcm_config_exception.dart';
import 'notification_type.dart';

/// Strongly typed, immutable representation of a push or local notification
/// payload.
///
/// Treats all incoming payload data as untrusted input and safely handles
/// nullable values, unknown types, and malformed fields.
@immutable
class FcmNotificationMessage {
  /// Creates an [FcmNotificationMessage].
  FcmNotificationMessage({
    required this.id,
    this.messageId,
    this.title,
    this.body,
    this.imageUrl,
    this.type = NotificationType.unknown,
    this.route,
    this.action,
    this.channelId,
    Map<String, dynamic> data = const <String, dynamic>{},
    this.sentTime,
    this.source = NotificationSource.unknown,
  }) : data = Map<String, dynamic>.unmodifiable(data);

  /// Creates an [FcmNotificationMessage] from a Firebase [RemoteMessage].
  factory FcmNotificationMessage.fromRemoteMessage(
    RemoteMessage message, {
    NotificationSource source = NotificationSource.unknown,
  }) {
    final rawData = Map<String, dynamic>.from(message.data);
    final notification = message.notification;

    final title = notification?.title ?? _asNonEmptyString(rawData['title']);
    final body = notification?.body ?? _asNonEmptyString(rawData['body']);
    final imageUrl =
        notification?.android?.imageUrl ??
        notification?.apple?.imageUrl ??
        notification?.web?.image ??
        _asNonEmptyString(rawData['imageUrl']) ??
        _asNonEmptyString(rawData['image_url']) ??
        _asNonEmptyString(rawData['image']);

    final channelId =
        notification?.android?.channelId ??
        _asNonEmptyString(rawData['channelId']) ??
        _asNonEmptyString(rawData['channel_id']);

    final route =
        _asNonEmptyString(rawData['route']) ??
        _asNonEmptyString(rawData['deep_link']) ??
        _asNonEmptyString(rawData['deepLink']);

    final action = _asNonEmptyString(rawData['action']);
    final type = NotificationType.parse(
      _asNonEmptyString(rawData['type']) ??
          _asNonEmptyString(rawData['notification_type']),
    );

    final id = _resolveNotificationId(
      explicitId:
          rawData['notificationId'] ??
          rawData['notification_id'] ??
          rawData['id'],
      messageId: message.messageId,
      title: title,
      body: body,
      sentTime: message.sentTime,
    );

    return FcmNotificationMessage(
      id: id,
      messageId: _asNonEmptyString(message.messageId),
      title: title,
      body: body,
      imageUrl: imageUrl,
      type: type,
      route: route,
      action: action,
      channelId: channelId,
      data: rawData,
      sentTime: message.sentTime,
      source: source,
    );
  }

  /// Parses an [FcmNotificationMessage] from a JSON map.
  ///
  /// Throws [FcmPayloadException] if [json] contains fundamentally invalid
  /// field types when [strict] is `true`; otherwise degrades safely with
  /// fallback values.
  factory FcmNotificationMessage.fromJson(
    Map<String, dynamic> json, {
    bool strict = false,
  }) {
    if (strict && json['data'] != null && json['data'] is! Map) {
      throw const FcmPayloadException(
        'Notification payload field "data" must be a JSON object.',
      );
    }

    final rawData = json['data'] is Map
        ? Map<String, dynamic>.from(json['data'] as Map<Object?, Object?>)
        : <String, dynamic>{};

    final messageId =
        _asNonEmptyString(json['messageId']) ??
        _asNonEmptyString(json['message_id']);
    final title = _asNonEmptyString(json['title']);
    final body = _asNonEmptyString(json['body']);
    final imageUrl =
        _asNonEmptyString(json['imageUrl']) ??
        _asNonEmptyString(json['image_url']);
    final route = _asNonEmptyString(json['route']);
    final action = _asNonEmptyString(json['action']);
    final channelId =
        _asNonEmptyString(json['channelId']) ??
        _asNonEmptyString(json['channel_id']);
    final type = NotificationType.parse(_asNonEmptyString(json['type']));
    final sentTime = _parseDateTime(
      json['sentTime'] ?? json['sent_time'],
      strict: strict,
    );
    final source = _parseSource(_asNonEmptyString(json['source']));

    final id = _resolveNotificationId(
      explicitId: json['id'],
      messageId: messageId,
      title: title,
      body: body,
      sentTime: sentTime,
      strict: strict,
    );

    return FcmNotificationMessage(
      id: id,
      messageId: messageId,
      title: title,
      body: body,
      imageUrl: imageUrl,
      type: type,
      route: route,
      action: action,
      channelId: channelId,
      data: rawData,
      sentTime: sentTime,
      source: source,
    );
  }

  /// Parses an [FcmNotificationMessage] from a serialized JSON string payload
  /// (such as a `flutter_local_notifications` payload).
  ///
  /// Throws [FcmPayloadException] when [payload] is not valid JSON or does not
  /// decode to a JSON object.
  factory FcmNotificationMessage.fromPayloadString(
    String payload, {
    NotificationSource source = NotificationSource.local,
  }) {
    try {
      final decoded = jsonDecode(payload);
      if (decoded is! Map) {
        throw const FcmPayloadException(
          'Notification payload string must decode to a JSON object.',
        );
      }
      final parsed = FcmNotificationMessage.fromJson(
        Map<String, dynamic>.from(decoded),
        strict: true,
      );
      return parsed.copyWith(source: source);
    } on FcmPayloadException {
      rethrow;
    } catch (error, stackTrace) {
      throw FcmPayloadException(
        'Failed to parse notification payload JSON.',
        cause: error,
        stackTrace: stackTrace,
      );
    }
  }

  /// Stable positive 31-bit notification identifier suitable for local
  /// notification display and cancellation.
  final int id;

  /// Firebase Cloud Messaging unique message identifier, if available.
  final String? messageId;

  /// Notification title, if present.
  final String? title;

  /// Notification body text, if present.
  final String? body;

  /// Optional image URL included in the notification payload.
  final String? imageUrl;

  /// Strongly typed notification category (handles unknown values safely).
  final NotificationType type;

  /// Optional target in-app route (must be validated before navigation).
  final String? route;

  /// Optional action identifier associated with the notification.
  final String? action;

  /// Optional Android notification channel ID override.
  final String? channelId;

  /// Unmodifiable map of custom key-value payload data.
  final Map<String, dynamic> data;

  /// Timestamp when the message was sent, if provided by FCM.
  final DateTime? sentTime;

  /// Lifecycle source from which this notification arrived.
  final NotificationSource source;

  /// Returns `true` when either [title] or [body] is non-empty.
  bool get hasDisplayContent =>
      (title != null && title!.isNotEmpty) ||
      (body != null && body!.isNotEmpty);

  /// Deduplication key preferring [messageId] when available, otherwise
  /// falling back to a composite content signature.
  String get deduplicationKey {
    if (messageId != null && messageId!.isNotEmpty) {
      return 'msg:$messageId';
    }
    return 'id:$id:${title ?? ''}:${body ?? ''}:${route ?? ''}:${sentTime?.millisecondsSinceEpoch ?? 0}';
  }

  /// Serializes this message to a JSON-compatible map.
  Map<String, dynamic> toJson() => <String, dynamic>{
    'id': id,
    if (messageId != null) 'messageId': messageId,
    if (title != null) 'title': title,
    if (body != null) 'body': body,
    if (imageUrl != null) 'imageUrl': imageUrl,
    'type': type.value,
    if (route != null) 'route': route,
    if (action != null) 'action': action,
    if (channelId != null) 'channelId': channelId,
    'data': Map<String, dynamic>.from(data),
    if (sentTime != null) 'sentTime': sentTime!.toUtc().toIso8601String(),
    'source': source.name,
  };

  /// Serializes this message to a JSON string for local notification payloads.
  String toPayloadString() => jsonEncode(toJson());

  /// Creates a copy of this message with selectively overridden fields.
  FcmNotificationMessage copyWith({
    int? id,
    String? messageId,
    String? title,
    String? body,
    String? imageUrl,
    NotificationType? type,
    String? route,
    String? action,
    String? channelId,
    Map<String, dynamic>? data,
    DateTime? sentTime,
    NotificationSource? source,
  }) => FcmNotificationMessage(
    id: id ?? this.id,
    messageId: messageId ?? this.messageId,
    title: title ?? this.title,
    body: body ?? this.body,
    imageUrl: imageUrl ?? this.imageUrl,
    type: type ?? this.type,
    route: route ?? this.route,
    action: action ?? this.action,
    channelId: channelId ?? this.channelId,
    data: data ?? this.data,
    sentTime: sentTime ?? this.sentTime,
    source: source ?? this.source,
  );

  static String? _asNonEmptyString(Object? value) {
    if (value == null) {
      return null;
    }
    final text = value.toString().trim();
    return text.isEmpty ? null : text;
  }

  static DateTime? _parseDateTime(Object? value, {required bool strict}) {
    if (value == null) {
      return null;
    }
    if (value is DateTime) {
      return value;
    }
    if (value is int) {
      return DateTime.fromMillisecondsSinceEpoch(value, isUtc: true);
    }
    if (value is String && value.trim().isNotEmpty) {
      final parsed = DateTime.tryParse(value.trim());
      if (parsed != null) {
        return parsed;
      }
      final millis = int.tryParse(value.trim());
      if (millis != null) {
        return DateTime.fromMillisecondsSinceEpoch(millis, isUtc: true);
      }
    }
    if (strict) {
      throw FcmPayloadException('Invalid sentTime value: "$value".');
    }
    return null;
  }

  static NotificationSource _parseSource(String? raw) {
    if (raw == null) {
      return NotificationSource.unknown;
    }
    for (final value in NotificationSource.values) {
      if (value.name == raw) {
        return value;
      }
    }
    return NotificationSource.unknown;
  }

  static int _resolveNotificationId({
    required Object? explicitId,
    required String? messageId,
    required String? title,
    required String? body,
    required DateTime? sentTime,
    bool strict = false,
  }) {
    if (explicitId is int) {
      return explicitId & 0x7FFFFFFF;
    }
    if (explicitId is String && explicitId.trim().isNotEmpty) {
      final parsed = int.tryParse(explicitId.trim());
      if (parsed != null) {
        return parsed & 0x7FFFFFFF;
      }
      if (strict) {
        throw FcmPayloadException('Invalid notification id: "$explicitId".');
      }
    } else if (explicitId != null && strict) {
      throw FcmPayloadException('Invalid notification id type: $explicitId.');
    }

    final seed =
        messageId ??
        '${title ?? ''}|${body ?? ''}|${sentTime?.millisecondsSinceEpoch ?? 0}';
    return _stablePositiveHash(seed);
  }

  static int _stablePositiveHash(String input) {
    var hash = 2166136261;
    for (final codeUnit in input.codeUnits) {
      hash ^= codeUnit;
      hash = (hash * 16777619) & 0x7FFFFFFF;
    }
    return hash == 0 ? 1 : hash;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) {
      return true;
    }
    if (other is! FcmNotificationMessage) {
      return false;
    }
    return other.id == id &&
        other.messageId == messageId &&
        other.title == title &&
        other.body == body &&
        other.imageUrl == imageUrl &&
        other.type == type &&
        other.route == route &&
        other.action == action &&
        other.channelId == channelId &&
        other.sentTime == sentTime &&
        other.source == source &&
        _mapEquals(other.data, data);
  }

  @override
  int get hashCode => Object.hash(
    id,
    messageId,
    title,
    body,
    imageUrl,
    type,
    route,
    action,
    channelId,
    sentTime,
    source,
    Object.hashAllUnordered(
      data.entries.map((e) => Object.hash(e.key, e.value)),
    ),
  );

  static bool _mapEquals(Map<String, dynamic> a, Map<String, dynamic> b) {
    if (a.length != b.length) {
      return false;
    }
    for (final key in a.keys) {
      if (!b.containsKey(key) || a[key] != b[key]) {
        return false;
      }
    }
    return true;
  }

  @override
  String toString() =>
      'FcmNotificationMessage(id: $id, messageId: $messageId, type: ${type.value}, '
      'route: $route, channelId: $channelId, source: ${source.name})';
}
