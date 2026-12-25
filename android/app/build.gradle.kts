plugins {
    id("com.android.application")
    id("kotlin-android")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val signingDir = System.getenv("KLEINTJE_SIGNING_DIR")

android {
    ndkVersion = "27.0.12077973"
    namespace = "nl.reintje.babydagboek"
    compileSdk = flutter.compileSdkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_11
        targetCompatibility = JavaVersion.VERSION_11
    }

    kotlinOptions {
        jvmTarget = JavaVersion.VERSION_11.toString()
    }

    defaultConfig {
        applicationId = "nl.reintje.babydagboek"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (signingDir != null) {
            create("kleintje") {
                storeFile = file("$signingDir/kleintje.jks")
                storePassword = file("$signingDir/pass").readText().trim()
                keyAlias = "kleintje"
                keyPassword = storePassword
            }
        }
    }
    buildTypes {
        release {
            if (signingDir != null) signingConfig = signingConfigs.getByName("kleintje")
            if (System.getenv("KLEINTJE_TEST_APK") == "true") {
                applicationIdSuffix = ".test"
                versionNameSuffix = "-test"
                signingConfig = signingConfigs.getByName("debug")
            }
            isMinifyEnabled = false
            isShrinkResources = false
        }
    }
}

flutter {
    source = "../.."
}
dependencies { coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.5") }
