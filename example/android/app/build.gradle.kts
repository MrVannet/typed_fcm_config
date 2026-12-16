plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.fcmconfig.fcm_config_example"
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.fcmconfig.mobile"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["appName"] = "FCM Config"
    }

    flavorDimensions += "environment"
    productFlavors {
        create("dev") {
            dimension = "environment"
            applicationId = "com.fcmconfig.dev"
            manifestPlaceholders["appName"] = "FCM Config Dev"
        }
        create("staging") {
            dimension = "environment"
            applicationId = "com.fcmconfig.staging"
            manifestPlaceholders["appName"] = "FCM Config Staging"
        }
        create("uat") {
            dimension = "environment"
            applicationId = "com.fcmconfig.uat"
            manifestPlaceholders["appName"] = "FCM Config UAT"
        }
        create("prod") {
            dimension = "environment"
            applicationId = "com.fcmconfig.mobile"
            manifestPlaceholders["appName"] = "FCM Config"
        }
    }

    buildTypes {
        release {
            // Signing with the debug keys for now, so `flutter run --release` works.
            signingConfig = signingConfigs.getByName("debug")
        }
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}

// Apply Google Services plugin automatically when local google-services.json
// files are present (kept gitignored so real Firebase configs are never committed).
if (file("google-services.json").exists() ||
    listOf("dev", "staging", "uat", "prod").any { file("src/$it/google-services.json").exists() }
) {
    apply(plugin = "com.google.gms.google-services")
}
