import 'package:meta/meta.dart';

/// Strongly typed notification category value object that supports standard
/// types while gracefully representing unknown/custom notification types.
@immutable
class NotificationType {
  /// Creates a [NotificationType] with the normalized [value].
  const NotificationType._(this.value);

  /// Creates a [NotificationType] from a raw string, returning [unknown] when
  /// null or empty.
  factory NotificationType.parse(String? raw) {
    final trimmed = raw?.trim().toLowerCase();
    if (trimmed == null || trimmed.isEmpty) {
      return unknown;
    }
    return switch (trimmed) {
      'general' => general,
      'announcement' || 'announcements' => announcement,
      'news' => news,
      'promotion' || 'promotions' => promotion,
      'chat' || 'message' => chat,
      'order' => order,
      'alert' || 'security' => alert,
      'maintenance' => maintenance,
      'system' => system,
      _ => NotificationType.custom(trimmed),
    };
  }

  /// Creates a custom [NotificationType] preserving unknown backend categories.
  factory NotificationType.custom(String name) {
    final normalized = name.trim().toLowerCase();
    if (normalized.isEmpty) {
      return unknown;
    }
    return NotificationType._(normalized);
  }

  /// General informational notification.
  static const NotificationType general = NotificationType._('general');

  /// Broadcast announcement.
  static const NotificationType announcement = NotificationType._(
    'announcement',
  );

  /// News update.
  static const NotificationType news = NotificationType._('news');

  /// Promotional or marketing notification.
  static const NotificationType promotion = NotificationType._('promotion');

  /// Chat or direct message notification.
  static const NotificationType chat = NotificationType._('chat');

  /// Order or transaction status update.
  static const NotificationType order = NotificationType._('order');

  /// High-priority alert or security notice.
  static const NotificationType alert = NotificationType._('alert');

  /// Scheduled maintenance notice.
  static const NotificationType maintenance = NotificationType._('maintenance');

  /// System or account lifecycle notice.
  static const NotificationType system = NotificationType._('system');

  /// Fallback when no type is present or unrecognized empty value is supplied.
  static const NotificationType unknown = NotificationType._('unknown');

  /// Built-in standard notification types.
  static final Set<NotificationType> knownTypes =
      Set<NotificationType>.unmodifiable(<NotificationType>{
        general,
        announcement,
        news,
        promotion,
        chat,
        order,
        alert,
        maintenance,
        system,
      });

  /// Raw lowercase string representation of this notification type.
  final String value;

  /// Whether this notification type is not one of the built-in [knownTypes].
  bool get isUnknownOrCustom => !knownTypes.contains(this);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is NotificationType && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => 'NotificationType($value)';
}
