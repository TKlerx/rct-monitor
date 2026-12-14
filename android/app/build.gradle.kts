import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Opt-in side-by-side installation when an existing APK uses another key.
val previewInstall = providers.gradleProperty("rctPreviewInstall").orNull == "true"
val uploadProperties = rootProject.file("key.properties")

android {
    namespace = "de.rctmonitor.rct_monitor"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = if (previewInstall) "de.rctmonitor.rct_monitor.preview" else "de.rctmonitor.rct_monitor"
        manifestPlaceholders["applicationLabel"] = if (previewInstall) "Solaranlage Preview" else "Solaranlage"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        // ponytail: This private APK targets 36. Add the Android 17 runtime
        // local-network permission before moving to target 37.
        targetSdk = 36
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName + if (previewInstall) "-preview" else ""
    }

    val uploadSigning = if (!previewInstall && uploadProperties.isFile) {
        val properties = Properties().apply {
            uploadProperties.inputStream().use { load(it) }
        }
        fun uploadProperty(name: String): String =
            requireNotNull(properties.getProperty(name)?.takeIf { it.isNotBlank() }) {
                "Missing $name in android/key.properties"
            }

        signingConfigs.create("playUpload") {
            storeFile = rootProject.file(uploadProperty("storeFile"))
            storePassword = uploadProperty("storePassword")
            keyAlias = uploadProperty("keyAlias")
            keyPassword = uploadProperty("keyPassword")
        }
    } else {
        null
    }

    buildTypes {
        release {
            signingConfig = uploadSigning ?: signingConfigs.getByName("debug")
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

flutter {
    source = "../.."
}
