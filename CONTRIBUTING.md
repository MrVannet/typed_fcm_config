# Contributing to `fcm_config`

Thank you for contributing to `fcm_config`!

## Development Setup

1. Ensure you have a compatible Flutter and Dart SDK installed (`sdk: ^3.12.0`, `flutter: ">=3.44.0"`).
2. Install package dependencies:
   ```bash
   flutter pub get
   ```
3. Run all verification checks before opening a pull request:
   ```bash
   dart format --output=none --set-exit-if-changed .
   flutter analyze
   flutter test --coverage
   cd example && flutter pub get && flutter analyze && flutter test && cd ..
   dart pub publish --dry-run
   ```

## Engineering Guidelines

- Follow SOLID principles and keep `fcm_config` lightweight (do not add unnecessary runtime dependencies).
- Keep all third-party SDK interactions behind injectable adapters (`FirebaseCoreAdapter`, `FirebaseMessagingAdapter`, `LocalNotificationAdapter`) so unit tests remain fast and deterministic.
- Never commit real Firebase project credentials, `google-services.json`, `GoogleService-Info.plist`, API secrets, or service account private keys.
- Treat notification payloads as untrusted input; preserve route allowlist validation and log/exception redaction.
- Document every public class, method, and property with `///` dartdoc comments.
- Update `README.md`, `CHANGELOG.md`, and unit tests alongside any API or behavior changes.

## Pull Request Checklist

- [ ] Code formatted with `dart format .`
- [ ] `flutter analyze` passes with zero issues
- [ ] Unit tests added/updated and `flutter test` passes
- [ ] Example app builds/analyzes/tests cleanly
- [ ] Documentation and code examples match the actual public API
- [ ] Security boundaries (redaction, allowlists, no credentials) verified
