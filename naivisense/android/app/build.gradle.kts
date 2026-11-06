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
val lanTestHost = System.getenv("NAIVISENSE_TEST_HTTP_HOST").orEmpty()
val lanTestDirectory = layout.buildDirectory.dir("generated/lan-test").get().asFile
if (lanTestHost.isNotEmpty()) {
    val octets = lanTestHost.split('.').map { it.toIntOrNull() }
    val privateHost = octets.size == 4 && octets.all { it != null && it in 0..255 } &&
        (octets[0] == 10 || (octets[0] == 172 && octets[1]!! in 16..31) ||
            (octets[0] == 192 && octets[1] == 168))
    if (!optimizedTestBuild || !privateHost) throw GradleException("LAN networking requires an explicit optimized test build and private IPv4 host.")
    val xml = lanTestDirectory.resolve("res/xml")
    xml.mkdirs()
    xml.resolve("lan_test_network.xml").writeText("""<network-security-config><base-config cleartextTrafficPermitted="false"/><domain-config cleartextTrafficPermitted="true"><domain includeSubdomains="false">$lanTestHost</domain></domain-config></network-security-config>""")
    lanTestDirectory.resolve("AndroidManifest.xml").writeText("""<manifest xmlns:android="http://schemas.android.com/apk/res/android"><application android:networkSecurityConfig="@xml/lan_test_network"/></manifest>""")
}
if (optimizedTestBuild && System.getenv("NAIVISENSE_DEBUG_KEYSTORE")?.let { file(it).isFile } != true) {
    throw GradleException("Optimized test signing requires the existing local test keystore.")
}
if (releaseRequested && !optimizedTestBuild && !releaseKeyFile.isFile) {
    throw GradleException("Release signing requires android/key.properties and your private upload keystore.")
}

android {
    if (lanTestHost.isNotEmpty()) {
        sourceSets.getByName("release") {
            manifest.srcFile(lanTestDirectory.resolve("AndroidManifest.xml"))
            res.srcDir(lanTestDirectory.resolve("res"))
        }
    }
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
        if (optimizedTestBuild && !project.hasProperty("split-per-abi")) {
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
