/// Redacts sensitive values such as FCM tokens, APNs tokens, bearer tokens,
/// and PII fields before emitting logs or formatting exception messages.
class LogRedactor {
  /// Creates a [LogRedactor] with optional additional [sensitiveKeys].
  const LogRedactor({
    this.sensitiveKeys = defaultSensitiveKeys,
    this.replacement = '[REDACTED]',
  });

  /// Default lowercase key names considered sensitive in maps and payloads.
  static const Set<String> defaultSensitiveKeys = <String>{
    'token',
    'fcmtoken',
    'fcm_token',
    'apnstoken',
    'apns_token',
    'devicetoken',
    'device_token',
    'registrationtoken',
    'registration_token',
    'authorization',
    'auth',
    'password',
    'passwd',
    'secret',
    'apikey',
    'api_key',
    'privatekey',
    'private_key',
    'otp',
    'pin',
    'ssn',
    'email',
    'phone',
    'phonenumber',
    'phone_number',
    'creditcard',
    'credit_card',
    'sessionid',
    'session_id',
    'accesstoken',
    'access_token',
    'refreshtoken',
    'refresh_token',
    'vapidkey',
    'vapid_key',
  };

  /// Keys (case-insensitive) whose values will be masked in structured data.
  final Set<String> sensitiveKeys;

  /// Placeholder substituted for redacted values.
  final String replacement;

  // Typical FCM token pattern: "<id>:APA91b..." or long colon-delimited token.
  static final RegExp _fcmTokenPattern = RegExp(
    r'\b[a-zA-Z0-9_-]{10,}:APA91[a-zA-Z0-9_-]{20,}\b',
  );

  // Bearer token in headers or error messages.
  static final RegExp _bearerPattern = RegExp(
    r'\bBearer\s+[a-zA-Z0-9._~+/=-]{12,}\b',
    caseSensitive: false,
  );

  // Hex APNs tokens (typically 64+ hex characters).
  static final RegExp _hexTokenPattern = RegExp(r'\b[a-fA-F0-9]{64,}\b');

  // Inline key=value or "key":"value" pairs for common secrets.
  static final RegExp _inlineSecretPattern = RegExp(
    r'((?:fcm_?token|apns_?token|device_?token|access_?token|refresh_?token|vapid_?key|api_?key|password|secret|authorization|otp)\s*[:=]\s*)(?:"[^"]*"|'
    r"'[^']*'|\S+)",
    caseSensitive: false,
  );

  /// Redacts a raw token string, keeping at most a short non-reversible hint
  /// or replacing completely for short values.
  String redactToken(String? token) {
    if (token == null || token.isEmpty) {
      return '<empty>';
    }
    if (token.length <= 12) {
      return replacement;
    }
    return '${token.substring(0, 4)}...$replacement';
  }

  /// Sanitizes free-form text by replacing detected tokens and secret values.
  String redactText(String input) {
    if (input.isEmpty) {
      return input;
    }
    var output = input.replaceAll(_fcmTokenPattern, replacement);
    output = output.replaceAll(_bearerPattern, 'Bearer $replacement');
    output = output.replaceAll(_hexTokenPattern, replacement);
    output = output.replaceAllMapped(
      _inlineSecretPattern,
      (match) => '${match.group(1)}$replacement',
    );
    return output;
  }

  /// Recursively sanitizes maps and lists by redacting values for keys
  /// matching [sensitiveKeys] and scanning nested strings.
  Map<String, Object?> redactMap(Map<String, Object?> input) {
    final result = <String, Object?>{};
    for (final entry in input.entries) {
      if (_isSensitiveKey(entry.key)) {
        result[entry.key] = replacement;
      } else {
        result[entry.key] = _redactValue(entry.value);
      }
    }
    return result;
  }

  Object? _redactValue(Object? value) {
    if (value == null) {
      return null;
    }
    if (value is String) {
      return redactText(value);
    }
    if (value is Map) {
      final converted = <String, Object?>{};
      for (final entry in value.entries) {
        final key = entry.key.toString();
        converted[key] = _isSensitiveKey(key)
            ? replacement
            : _redactValue(entry.value);
      }
      return converted;
    }
    if (value is Iterable) {
      return value.map(_redactValue).toList(growable: false);
    }
    return value;
  }

  bool _isSensitiveKey(String key) {
    final normalized = key.toLowerCase().trim();
    if (sensitiveKeys.contains(normalized)) {
      return true;
    }
    return normalized.contains('token') ||
        normalized.contains('secret') ||
        normalized.contains('password') ||
        normalized.contains('authorization') ||
        normalized.contains('apikey') ||
        normalized.contains('api_key') ||
        normalized.contains('private_key');
  }
}
