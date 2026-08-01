import java.util.Properties
import java.util.Base64

plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
    // Google Services plugin for Firebase
    id("com.google.gms.google-services")
}

// Charger key.properties pour la signature release (si le fichier existe)
val keystorePropertiesFile = rootProject.file("key.properties")
val keystoreProperties = Properties()
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(keystorePropertiesFile.inputStream())
}
val hasReleaseSigningConfig = keystorePropertiesFile.exists() &&
    listOf("keyAlias", "keyPassword", "storeFile", "storePassword")
        .all { !keystoreProperties.getProperty(it).isNullOrBlank() }

val isPlayStoreBundleTask = gradle.startParameter.taskNames.any { task ->
    task.contains("bundle", ignoreCase = true)
}

fun decodeDartDefines(): Map<String, String> {
    val encoded = project.findProperty("dart-defines") as? String ?: return emptyMap()
    if (encoded.isBlank()) return emptyMap()

    return encoded
        .split(",")
        .mapNotNull { item ->
            runCatching {
                val decoded = String(Base64.getDecoder().decode(item))
                val separatorIndex = decoded.indexOf('=')
                if (separatorIndex <= 0) return@runCatching null
                val key = decoded.substring(0, separatorIndex)
                val value = decoded.substring(separatorIndex + 1)
                key to value
            }.getOrNull()
        }
        .toMap()
}

val dartDefines = decodeDartDefines()
// Clé Maps = Android key (Firebase) du projet testvtc-3ba2b pour que la carte s'affiche
val mapsApiKey = dartDefines["GOOGLE_MAPS_API_KEY"]
    ?: (project.findProperty("GOOGLE_MAPS_API_KEY") as? String)
    ?: System.getenv("GOOGLE_MAPS_API_KEY")
    ?: "AIzaSyDEtdjGN2Qe9xxVZZjZBTdWdhp_o6-jedU"

android {
    namespace = "com.dreba.taxivtc"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "com.dreba.taxivtc"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        // Navigation SDK (google_navigation_flutter) requiert API 24+
        minSdk = maxOf(flutter.minSdkVersion, 24)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["GOOGLE_MAPS_API_KEY"] = mapsApiKey
    }

    signingConfigs {
        create("release") {
            if (hasReleaseSigningConfig) {
                keyAlias = keystoreProperties["keyAlias"] as String?
                keyPassword = keystoreProperties["keyPassword"] as String?
                storeFile = keystoreProperties["storeFile"]?.let { file(it) }
                storePassword = keystoreProperties["storePassword"] as String?
            }
        }
    }

    buildTypes {
        release {
            if (isPlayStoreBundleTask && !hasReleaseSigningConfig) {
                throw GradleException(
                    "Signature release obligatoire pour Google Play. " +
                        "Lancez scripts\\setup_play_signing.ps1 puis scripts\\build_play_store.ps1"
                )
            }
            // Sans key.properties : APK release signé en debug (tests locaux uniquement).
            signingConfig = if (hasReleaseSigningConfig) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
        }
    }

    // Éviter l'erreur "Le processus ne peut pas accéder au fichier" sur Windows (lint cache verrouillé)
    lint {
        checkReleaseBuilds = false
        abortOnError = false
    }
}

flutter {
    source = "../.."
}

// Navigation SDK embarque Maps SDK : exclure play-services-maps transitif
// pour éviter les « Duplicate class » avec google_maps_flutter.
configurations.all {
    exclude(group = "com.google.android.gms", module = "play-services-maps")
}

dependencies {
    // Navigation SDK 7.7+ : flavor nio + version >= 2.1.5
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs_nio:2.1.5")
}
