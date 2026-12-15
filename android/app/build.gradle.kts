import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
val hasReleaseKeystore = keystorePropertiesFile.exists()
if (hasReleaseKeystore) {
    FileInputStream(keystorePropertiesFile).use { keystoreProperties.load(it) }
}
val requireReleaseSigning =
    project.findProperty("requireReleaseSigning")?.toString()?.toBooleanStrictOrNull() == true

android {
    namespace = "com.artha.app"
    compileSdk = 36
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.artha.app"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = maxOf(flutter.minSdkVersion, 21)
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        if (hasReleaseKeystore) {
            create("release") {
                val rawAlias = keystoreProperties.getProperty("keyAlias")?.trim().orEmpty()
                val rawKeyPassword = keystoreProperties.getProperty("keyPassword").orEmpty()
                val rawStorePassword = keystoreProperties.getProperty("storePassword").orEmpty()
                val rawStoreFile = keystoreProperties.getProperty("storeFile")?.trim().orEmpty()
                require(
                    rawAlias.isNotEmpty() &&
                        rawKeyPassword.isNotEmpty() &&
                        rawStorePassword.isNotEmpty() &&
                        rawStoreFile.isNotEmpty()
                ) {
                    "android/key.properties must define keyAlias, keyPassword, storePassword, and storeFile."
                }
                val appRelativeFile = file(rawStoreFile)
                val resolvedStoreFile =
                    if (appRelativeFile.exists()) appRelativeFile else rootProject.file(rawStoreFile)
                if (!resolvedStoreFile.exists()) {
                    throw GradleException(
                        "Android release keystore not found at: ${resolvedStoreFile.absolutePath}"
                    )
                }
                keyAlias = rawAlias
                keyPassword = rawKeyPassword
                storeFile = resolvedStoreFile
                storePassword = rawStorePassword
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")

            if (hasReleaseKeystore) {
                signingConfig = signingConfigs.getByName("release")
            } else if (requireReleaseSigning) {
                throw GradleException(
                    "Release signing is required (-PrequireReleaseSigning=true), but android/key.properties was not found."
                )
            } else {
                // Developer fallback when local android/key.properties is not configured yet.
                signingConfig = signingConfigs.getByName("debug")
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

dependencies {
    coreLibraryDesugaring("com.android.tools:desugar_jdk_libs:2.0.4")
}
