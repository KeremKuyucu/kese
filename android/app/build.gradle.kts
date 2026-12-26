import java.util.Properties
import org.gradle.api.GradleException

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "dev.kuyucu.kese"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // Zamanlanmış bildirimler eski Android sürümlerinde java.time kullanır.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "dev.kuyucu.kese"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    // Keystore configuration:
    // In CI/CD (GitHub Actions), android/key.properties is created from GitHub Secrets.
    // In local development, if key.properties does not exist or is invalid, builds produce an unsigned release.
    val keystorePropertiesFile = rootProject.file("key.properties")
    val keystoreProperties = Properties()
    val resolvedStoreFile = if (keystorePropertiesFile.exists()) {
        keystorePropertiesFile.inputStream().use { keystoreProperties.load(it) }
        val configuredStore = keystoreProperties.getProperty("storeFile")
        if (!configuredStore.isNullOrEmpty()) {
            listOf(
                file(configuredStore),
                keystorePropertiesFile.parentFile.resolve(configuredStore),
                rootProject.file(configuredStore),
            ).firstOrNull { it.exists() }
        } else {
            null
        }
    } else {
        null
    }
    val hasValidKeystore = resolvedStoreFile != null && resolvedStoreFile.exists() && resolvedStoreFile.length() > 0

    signingConfigs {
        if (hasValidKeystore) {
            create("release") {
                storeFile = resolvedStoreFile
                storePassword = keystoreProperties.getProperty("storePassword")
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            if (hasValidKeystore) {
                signingConfig = signingConfigs.getByName("release")
            } else {
                if (System.getenv("CI") == "true") {
                    throw GradleException(
                        "Release keystore is missing or invalid in CI environment. Check key.properties and GitHub Secrets."
                    )
                }
                signingConfig = null
                println("WARNING: No valid keystore found. Building unsigned release.")
            }
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro",
            )
        }
    }
}

kotlin {
    compilerOptions {
        jvmTarget = org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17
    }
}

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.1.4")
}

flutter {
    source = "../.."
}
