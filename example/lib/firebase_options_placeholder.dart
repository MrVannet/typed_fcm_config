import 'package:typed_fcm_config/typed_fcm_config.dart';

/// Placeholder [FirebaseOptions] for documentation and compilation.
///
/// DO NOT commit real production credentials or service accounts.
/// Run `flutterfire configure` per flavor in `example/` and replace these
/// placeholders with the generated `DefaultFirebaseOptions.currentPlatform`
/// values for `dev`, `staging`, `uat`, and `prod`.
class AppFirebaseOptions {
  const AppFirebaseOptions._();

  /// Development placeholder options (`com.fcmconfig.dev`).
  static const FirebaseOptions dev = FirebaseOptions(
    apiKey: 'REPLACE_WITH_DEV_API_KEY',
    appId: '1:000000000000:android:0000000000000000dev',
    messagingSenderId: '000000000000',
    projectId: 'fcmconfig-dev-project',
    storageBucket: 'fcmconfig-dev-project.appspot.com',
  );

  /// Staging placeholder options (`com.fcmconfig.staging`).
  static const FirebaseOptions staging = FirebaseOptions(
    apiKey: 'REPLACE_WITH_STAGING_API_KEY',
    appId: '1:000000000000:android:0000000000000000stg',
    messagingSenderId: '000000000000',
    projectId: 'fcmconfig-staging-project',
    storageBucket: 'fcmconfig-staging-project.appspot.com',
  );

  /// UAT placeholder options (`com.fcmconfig.uat`).
  static const FirebaseOptions uat = FirebaseOptions(
    apiKey: 'REPLACE_WITH_UAT_API_KEY',
    appId: '1:000000000000:android:0000000000000000uat',
    messagingSenderId: '000000000000',
    projectId: 'fcmconfig-uat-project',
    storageBucket: 'fcmconfig-uat-project.appspot.com',
  );

  /// Production placeholder options (`com.fcmconfig.mobile`).
  static const FirebaseOptions prod = FirebaseOptions(
    apiKey: 'REPLACE_WITH_PROD_API_KEY',
    appId: '1:000000000000:android:0000000000000000prod',
    messagingSenderId: '000000000000',
    projectId: 'fcmconfig-prod-project',
    storageBucket: 'fcmconfig-prod-project.appspot.com',
  );
}
