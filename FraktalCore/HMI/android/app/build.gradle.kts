import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "org.fraktal.fraktal_hmi"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "org.fraktal.fraktal_hmi"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // camera_android_camerax (field-note capture) needs API 24. Flutter
        // 3.47 defaults to 24 already; the floor keeps it if that default moves.
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // A release is signed with the site's own key, never the public debug
    // keystore (M41). The key comes from android/key.properties (not
    // committed) or the FRAKTAL_ANDROID_* environment; without one a release
    // build fails rather than ship debug-signed.
    val keyProperties = Properties().apply {
        val file = rootProject.file("key.properties")
        if (file.exists()) file.inputStream().use { load(it) }
    }
    // A blank value is no value: an exported-but-empty variable must fail the
    // guard below, not pass it with an empty password.
    fun signing(name: String, env: String): String? =
        (keyProperties.getProperty(name) ?: System.getenv(env))
            ?.takeIf { it.isNotBlank() }
    val releaseStore = signing("storeFile", "FRAKTAL_ANDROID_STORE_FILE")
    val storePassword = signing("storePassword", "FRAKTAL_ANDROID_STORE_PASSWORD")
    val releaseKeyAlias = signing("keyAlias", "FRAKTAL_ANDROID_KEY_ALIAS")
    val keyPassword = signing("keyPassword", "FRAKTAL_ANDROID_KEY_PASSWORD")

    signingConfigs {
        // All four, or no release config at all (and the guard refuses).
        if (releaseStore != null && storePassword != null &&
            releaseKeyAlias != null && keyPassword != null) {
            create("release") {
                storeFile = file(releaseStore)
                this.storePassword = storePassword
                keyAlias = releaseKeyAlias
                this.keyPassword = keyPassword
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
        }
    }
}

gradle.taskGraph.whenReady {
    if (allTasks.any { it.name.contains("Release") && it.project == project } &&
        android.signingConfigs.findByName("release") == null) {
        throw GradleException(
            "No complete release signing key: provide android/key.properties " +
                "or all four FRAKTAL_ANDROID_STORE_FILE, _STORE_PASSWORD, " +
                "_KEY_ALIAS and _KEY_PASSWORD, none blank.")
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
