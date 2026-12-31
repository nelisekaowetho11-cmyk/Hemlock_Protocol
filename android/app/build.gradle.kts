
plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after Android and Kotlin plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.primenetvpn.primenet_vpn"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.primenetvpn.primenet_vpn"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            val keystorePath = System.getenv("PRIMENET_KEYSTORE_PATH")
            val keystorePassword = System.getenv("PRIMENET_KEYSTORE_PASSWORD")
            val keyAliasValue = System.getenv("PRIMENET_KEY_ALIAS")
            val keyPasswordValue = System.getenv("PRIMENET_KEY_PASSWORD")

            if (
                !keystorePath.isNullOrBlank() &&
                !keystorePassword.isNullOrBlank() &&
                !keyAliasValue.isNullOrBlank() &&
                !keyPasswordValue.isNullOrBlank()
            ) {
                storeFile = file(keystorePath)
                storePassword = keystorePassword
                keyAlias = keyAliasValue
                keyPassword = keyPasswordValue
            }
        }
    }

    buildTypes {
        release {
            // Uses the permanent release key when configured.
            // Temporary debug fallback is not suitable for reliable public updates.
            signingConfig = if (
                !System.getenv("PRIMENET_KEYSTORE_PATH").isNullOrBlank() &&
                !System.getenv("PRIMENET_KEYSTORE_PASSWORD").isNullOrBlank() &&
                !System.getenv("PRIMENET_KEY_ALIAS").isNullOrBlank() &&
                !System.getenv("PRIMENET_KEY_PASSWORD").isNullOrBlank()
            ) {
                signingConfigs.getByName("release")
            } else {
                signingConfigs.getByName("debug")
            }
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
