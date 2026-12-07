import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// The release key (#268). android/key.properties, git-ignored, names the
// keystore and its passwords; docs/release.md says how to set it up. When it
// exists, every build type is signed with that key, profile and debug too, so
// a check build installs over a released APK without an uninstall, which
// would delete the app's data. Without it (CI, a fresh clone), builds keep the
// debug key, and a release build warns that it can't update a released app.
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties().apply {
    if (keystorePropertiesFile.exists()) {
        keystorePropertiesFile.inputStream().use { load(it) }
    }
}
val hasReleaseKey = keystorePropertiesFile.exists()

fun releaseKeyProperty(name: String): String =
    keystoreProperties.getProperty(name)?.takeIf { it.isNotBlank() }
        ?: throw GradleException("android/key.properties has no $name (docs/release.md).")

android {
    namespace = "cc.polv.lingua.srs"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "cc.polv.lingua.srs"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKey) {
            create("release") {
                // A relative storeFile is read from android/app/, as in
                // Flutter's docs; an absolute path works anywhere.
                storeFile = file(releaseKeyProperty("storeFile")).also {
                    if (!it.exists()) {
                        throw GradleException("Keystore not found: $it (android/key.properties).")
                    }
                }
                storePassword = releaseKeyProperty("storePassword")
                keyAlias = releaseKeyProperty("keyAlias")
                // A PKCS12 keystore, keytool's default, has one password for
                // the store and its keys, so keyPassword may be left out.
                keyPassword = keystoreProperties.getProperty("keyPassword")
                    ?.takeIf { it.isNotBlank() } ?: storePassword
            }
        }
    }

    buildTypes {
        // configureEach also reaches profile, which the Flutter plugin made
        // earlier as a copy of debug, debug key included.
        configureEach {
            signingConfig = signingConfigs.getByName(if (hasReleaseKey) "release" else "debug")
        }
    }
}

if (!hasReleaseKey) {
    gradle.taskGraph.whenReady {
        if (allTasks.any { it.project == project && it.name.contains("Release") }) {
            logger.warn(
                "WARNING: android/key.properties is missing, so this release build is " +
                    "signed with the debug key. It can't update an APK signed with the " +
                    "release key (docs/release.md).",
            )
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
