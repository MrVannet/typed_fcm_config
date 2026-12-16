# Security Policy — `fcm_config`

## Supported Versions

Security fixes are provided for the latest `1.x` minor release.

## Reporting a Vulnerability

Please **do not** open public GitHub issues for security vulnerabilities.
Report suspected security issues privately to the maintainers via your organization's security contact or GitHub Security Advisories, including:
- Affected version and platform(s)
- Reproduction steps or proof of concept
- Potential security impact

We aim to acknowledge reports within 48 hours and provide remediation guidance promptly.

## Security Architecture & Boundaries

1. **No Embedded Credentials or Client-Side Sending**
   - Never embed Firebase Admin SDK credentials, service account JSON files, or server API keys in Flutter clients.
   - Never send privileged FCM HTTP v1 requests directly from the mobile/web application. Always send notifications from a trusted backend service.

2. **Untrusted Notification Payloads**
   - Treat every incoming push notification field (`title`, `body`, `route`, `action`, `data`) as untrusted input.
   - Always configure an explicit `RouteAllowlist` in production so notification taps can only open permitted internal routes.
   - Never execute arbitrary URLs, deep links, shell commands, or privileged actions directly from push payloads without re-validating authorization on the client and server.

3. **No Sensitive PII in Push Payloads**
   - Push notification payloads traverse third-party push transport infrastructure (FCM, APNs, browser push services) and may appear on locked device screens.
   - Never include passwords, OTPs, financial account numbers, personal health information, or sensitive PII in push notification bodies or `data` maps.

4. **Topics Are Not Authorization**
   - FCM topics are broadcast channels. Any device that knows a topic name can subscribe to it on client platforms.
   - Never send private, user-specific, or authorization-restricted data to an FCM topic. Target specific verified user device tokens from your backend instead.

5. **Token Storage, Redaction & Logout Hygiene**
   - Verbose logging is disabled by default (`enableLogging: false`).
   - Built-in `LogRedactor` masks FCM tokens, APNs tokens, Bearer tokens, and sensitive fields in both logs and `FcmConfigException.toString()`.
   - On user logout, always call `await FCMConfig.instance.onUserLogout(deleteToken: true, clearTopicSubscriptions: true)` to unbind the device token on your backend, delete the local registration token, and clear subscriptions so subsequent users on the device do not receive previous-user notifications.
