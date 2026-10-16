import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val releaseKeys = Properties()
val releaseKeyFile = rootProject.file(System.getenv("NAIVISENSE_KEY_PROPERTIES") ?: "key.properties")
if (releaseKeyFile.isFile) FileInputStream(releaseKeyFile).use { releaseKeys.load(it) }
val releaseRequested = gradle.startParameter.taskNames.any { it.contains("release", ignoreCase = true) }
// Explicit, isolated branch builds use optimized code with the existing test key.
val optimizedTestBuild = System.getenv("NAIVISENSE_OPTIMIZED_TEST_BUILD") == "true"
if (optimizedTestBuild && System.getenv("NAIVISENSE_DEBUG_KEYSTORE")?.let { file(it).isFile } != true) {
    throw GradleException("Optimized test signing requires the existing local test keystore.")
}
if (releaseRequested && !optimizedTestBuild && !releaseKeyFile.isFile) {
    throw GradleException("Release signing requires android/key.properties and your private upload keystore.")
}

android {
    namespace = "com.naivisense.naivisense"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.naivisense.naivisense"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["appLabel"] = "naivisense"
        if (optimizedTestBuild) {
            ndk {
                abiFilters.clear()
                abiFilters.addAll(listOf("armeabi-v7a", "arm64-v8a"))
            }
        }
    }

    signingConfigs {
        // Keep automated test builds' key in their configured local workspace.
        System.getenv("NAIVISENSE_DEBUG_KEYSTORE")?.let {
            getByName("debug").storeFile = file(it)
        }
        if (releaseKeyFile.isFile) {
            create("release") {
                keyAlias = releaseKeys.getProperty("keyAlias") ?: throw GradleException("Missing release keyAlias")
                keyPassword = releaseKeys.getProperty("keyPassword") ?: throw GradleException("Missing release keyPassword")
                storePassword = releaseKeys.getProperty("storePassword") ?: throw GradleException("Missing release storePassword")
                storeFile = rootProject.file(releaseKeys.getProperty("storeFile") ?: throw GradleException("Missing release storeFile"))
            }
        }
    }
    buildTypes {
        debug {
            applicationIdSuffix = ".debug"
            versionNameSuffix = "-test"
        }
        release {
            if (optimizedTestBuild) {
                signingConfig = signingConfigs.getByName("debug")
                applicationIdSuffix = ".debug"
                versionNameSuffix = "-test"
                manifestPlaceholders["appLabel"] = "naivisense"
            } else {
                signingConfig = signingConfigs.findByName("release")
            }
        }
    }
}

flutter {
    source = "../.."
}
