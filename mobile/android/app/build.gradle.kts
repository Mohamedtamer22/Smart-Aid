import java.util.Base64

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.smartaid.mobile"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.smartaid.mobile"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName

        val dartDefines = mutableMapOf<String, String>()
        val rawDartDefines = project.findProperty("dart-defines") as? String
        if (!rawDartDefines.isNullOrBlank()) {
            rawDartDefines.split(",").forEach { encoded ->
                runCatching {
                    val decoded = String(Base64.getDecoder().decode(encoded), Charsets.UTF_8)
                    val eqIdx = decoded.indexOf('=')
                    if (eqIdx > 0) {
                        val key = decoded.substring(0, eqIdx)
                        val value = decoded.substring(eqIdx + 1)
                        dartDefines[key] = value
                    }
                }
            }
        }
        val mapsApiKey = dartDefines["GOOGLE_MAPS_API_KEY"]?.takeIf { it.isNotBlank() }
            ?: (project.findProperty("GOOGLE_MAPS_API_KEY") as? String)?.takeIf { it.isNotBlank() }
            ?: System.getenv("GOOGLE_MAPS_API_KEY")?.takeIf { it.isNotBlank() }
            ?: "SMARTAID_PLACEHOLDER_UNSET_GOOGLE_MAPS_KEY"
        manifestPlaceholders["GOOGLE_MAPS_API_KEY"] = mapsApiKey
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
            // Local demonstrations only. Production signing is documented in
            // android/RELEASE_SIGNING.md and is intentionally never committed.
            signingConfig = signingConfigs.getByName("debug")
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
    implementation("com.google.android.gms:play-services-maps:20.0.0")
}
