import '../exceptions/fcm_config_exception.dart';

/// Validates Firebase Cloud Messaging topic names and prefixes.
///
/// Firebase requires topic names to be non-empty, at most 900 characters,
/// and match `^[a-zA-Z0-9-_.~%]{1,900}$`.
class TopicValidator {
  const TopicValidator._();

  /// Maximum topic length allowed by FCM.
  static const int maxLength = 900;

  /// Regular expression matching valid FCM topic characters.
  static final RegExp validTopicPattern = RegExp(r'^[a-zA-Z0-9\-_.~%]{1,900}$');

  /// Returns `true` if [topic] is a valid FCM topic name.
  static bool isValid(String topic) {
    if (topic.isEmpty || topic.length > maxLength) {
      return false;
    }
    return validTopicPattern.hasMatch(topic);
  }

  /// Validates [topic] and throws [FcmInvalidTopicException] if invalid.
  static void validate(String topic) {
    if (topic.isEmpty) {
      throw FcmInvalidTopicException(
        topic,
        reason: 'FCM topic name must not be empty.',
      );
    }
    if (topic.length > maxLength) {
      throw FcmInvalidTopicException(
        topic,
        reason:
            'FCM topic name exceeds maximum length of $maxLength characters.',
      );
    }
    if (!validTopicPattern.hasMatch(topic)) {
      throw FcmInvalidTopicException(topic);
    }
  }

  /// Validates an optional topic prefix segment (excluding trailing separator).
  static void validatePrefix(String prefix) {
    if (prefix.isEmpty) {
      return;
    }
    if (!validTopicPattern.hasMatch(prefix)) {
      throw FcmInvalidTopicException(
        prefix,
        reason:
            'Invalid FCM topic prefix "$prefix". Prefixes must only contain characters matching [a-zA-Z0-9-_.~%].',
      );
    }
  }
}
