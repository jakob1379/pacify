import java.security.MessageDigest
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keyProperties =
    Properties().apply {
        val file = rootProject.file("key.properties")
        if (file.exists()) file.inputStream().use { load(it) }
    }

fun uploadKey(property: String, variable: String): String? =
    listOf(System.getenv(variable), keyProperties.getProperty(property)).firstOrNull { !it.isNullOrBlank() }

val uploadStoreFile = uploadKey("storeFile", "ANDROID_KEYSTORE_PATH")
val uploadStorePassword = uploadKey("storePassword", "ANDROID_KEYSTORE_PASSWORD")
val uploadKeyAlias = uploadKey("keyAlias", "ANDROID_KEY_ALIAS")
val uploadKeyPassword = uploadKey("keyPassword", "ANDROID_KEY_PASSWORD")

android {
    namespace = "com.jgalabs.pacify"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "com.jgalabs.pacify"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("upload") {
            storeFile = uploadStoreFile?.let { file(it) }
            storePassword = uploadStorePassword
            keyAlias = uploadKeyAlias
            keyPassword = uploadKeyPassword
        }
    }

    flavorDimensions += "environment"
    productFlavors {
        create("dev") {
            dimension = "environment"
            applicationIdSuffix = ".dev"
            manifestPlaceholders["appLabel"] = "Pacify Dev"
            signingConfig = signingConfigs.getByName("debug")
        }
        create("prod") {
            dimension = "environment"
            manifestPlaceholders["appLabel"] = "Pacify"
            signingConfig = signingConfigs.getByName("upload")
        }
    }

    buildTypes {
        release {
            // A build type's signing config would override the one set by the flavor.
            signingConfig = null
            // R8 fails on classes Spotify App Remote references but does not ship.
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

flutter {
    source = "../.."
}

dependencies {
    implementation(files("libs/spotify-app-remote-release-0.8.0.aar"))
    implementation("com.google.code.gson:gson:2.13.2")
}

val spotifyAppRemote = file("libs/spotify-app-remote-release-0.8.0.aar")
val verifySpotifyAppRemote by tasks.registering {
    inputs.file(spotifyAppRemote)
    doLast {
        val actual =
            MessageDigest.getInstance("SHA-256")
                .digest(spotifyAppRemote.readBytes())
                .joinToString("") {
                    (it.toInt() and 0xff).toString(16).padStart(2, '0')
                }
        check(actual == "b5a6dd880eaf01f63a871cba9ef7af77c341f8a94ffc8fdf2e9021f9a9d4c198") {
            "Spotify App Remote artifact checksum mismatch."
        }
    }
}

tasks.named("preBuild") {
    dependsOn(verifySpotifyAppRemote)
}

// Not a preProdReleaseBuild dependency: Flutter's shared CMake tasks pull that into dev builds too.
gradle.taskGraph.whenReady {
    if (hasTask(":app:packageProdRelease") || hasTask(":app:packageProdReleaseBundle")) {
        check(listOf(uploadStoreFile, uploadStorePassword, uploadKeyAlias, uploadKeyPassword).all { it != null }) {
            "A prod release needs the upload key. Set storeFile, storePassword, keyAlias and keyPassword in " +
                "android/key.properties, or ANDROID_KEYSTORE_PATH, ANDROID_KEYSTORE_PASSWORD, ANDROID_KEY_ALIAS and " +
                "ANDROID_KEY_PASSWORD in the environment. See Release in DEVELOPMENT.md."
        }
    }
}
