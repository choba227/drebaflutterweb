import java.io.File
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

fun resolvePlayKeystoreFile(): File? {
    val candidates = listOfNotNull(
        System.getenv("PLAY_UPLOAD_KEYSTORE"),
        "/opt/cursor/artifacts/play-store-release/upload-keystore.jks",
        keystoreProperties.getProperty("storeFile"),
        "upload-keystore.jks",
    )
    for (raw in candidates) {
        if (raw.isBlank()) continue
        val asFile = File(raw)
        val resolved = if (asFile.isAbsolute) asFile else rootProject.file(raw)
        if (resolved.isFile) return resolved
    }
    return null
}

val playKeystoreFile = resolvePlayKeystoreFile()
val playStorePassword = System.getenv("PLAY_UPLOAD_KEYSTORE_PASSWORD")
    ?.takeIf { it.isNotBlank() }
    ?: keystoreProperties.getProperty("storePassword")
val playKeyPassword = System.getenv("PLAY_UPLOAD_KEYSTORE_PASSWORD")
    ?.takeIf { it.isNotBlank() }
    ?: keystoreProperties.getProperty("keyPassword")
    ?: playStorePassword
val playKeyAlias = keystoreProperties.getProperty("keyAlias")?.takeIf { it.isNotBlank() }
    ?: "dreba"
val hasReleaseSigningConfig = playKeystoreFile != null &&
    !playStorePassword.isNullOrBlank() &&
    !playKeyPassword.isNullOrBlank()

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
    // NDK r28+ : alignement 16 ko des .so compilés (exigence Play / Android 15).
    ndkVersion = maxOf(flutter.ndkVersion, "28.2.13676358")

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_17.toString()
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
                keyAlias = playKeyAlias
                keyPassword = playKeyPassword
                storeFile = playKeystoreFile
                storePassword = playStorePassword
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

// Unifier Maps SDK : ne PAS exclure play-services-maps (sinon GoogleMap reste vide).
// google_maps_flutter et google_navigation_flutter doivent partager la même version.
configurations.all {
    resolutionStrategy.eachDependency {
        if (requested.group == "com.google.android.gms" &&
            requested.name == "play-services-maps") {
            useVersion("19.2.0")
            because("Une seule version Maps SDK pour google_maps_flutter + Navigation SDK")
        }
        if (requested.group == "androidx.datastore") {
            useVersion("1.1.7")
            because("16 KB page size: datastore 1.2.0 ships a misaligned libdatastore_shared_counter.so")
        }
    }
}

dependencies {
    // Navigation SDK 7.7+ : flavor nio + version >= 2.1.5
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs_nio:2.1.5")
    // enableEdgeToEdge() (Play Console / Android 15, rétrocompatibilité).
    implementation("androidx.activity:activity-ktx:1.13.0")
    implementation("com.google.android.gms:play-services-maps:19.2.0")
}
