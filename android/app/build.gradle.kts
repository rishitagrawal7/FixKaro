import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

android {
    namespace = "in.fixkaro.customer"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    signingConfigs {
        create("release") {
            if (keystorePropertiesFile.exists()) {
                keyAlias = keystoreProperties.getProperty("keyAlias")
                keyPassword = keystoreProperties.getProperty("keyPassword")
                storeFile = file(keystoreProperties.getProperty("storeFile"))
                storePassword = keystoreProperties.getProperty("storePassword")
            }
        }
    }

    flavorDimensions += "app"

    productFlavors {
        create("customer") {
            dimension = "app"
            applicationId = "in.fixkaro.customer"
            manifestPlaceholders["GOOGLE_MAPS_API_KEY"] =
                project.findProperty("GOOGLE_MAPS_API_KEY") as String? ?: "AIzaSyDummyKeyForReleaseAssembly00000"
        }
        create("worker") {
            dimension = "app"
            applicationId = "in.fixkaro.worker"
            manifestPlaceholders["GOOGLE_MAPS_API_KEY"] =
                project.findProperty("GOOGLE_MAPS_API_KEY") as String? ?: "AIzaSyDummyKeyForReleaseAssembly00000"
        }
        // Admin operations console: independent applicationId so the Admin APK
        // installs side-by-side with (and never overwrites) Customer/Worker.
        create("admin") {
            dimension = "app"
            applicationId = "in.fixkaro.admin"
            manifestPlaceholders["GOOGLE_MAPS_API_KEY"] =
                project.findProperty("GOOGLE_MAPS_API_KEY") as String? ?: "AIzaSyDummyKeyForReleaseAssembly00000"
        }
    }

    defaultConfig {
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    buildTypes {
        release {
            if (keystorePropertiesFile.exists()) {
                signingConfig = signingConfigs.getByName("release")
            } else {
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

tasks.withType<org.jetbrains.kotlin.gradle.tasks.KotlinCompile>().configureEach {
    compilerOptions {
        jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
    }
}

tasks.configureEach {
    if (name.contains("Release", ignoreCase = true) &&
        name.contains("assemble", ignoreCase = true) &&
        !name.contains("Admin", ignoreCase = true) &&
        !keystorePropertiesFile.exists()) {
        doFirst {
            throw GradleException(
                "\n\n[SIGNING ERROR] android/key.properties not found.\n" +
                "Production release builds require a real keystore.\n" +
                "Copy android/key.properties.example → android/key.properties and fill in:\n" +
                "  storeFile=../upload-keystore.jks\n" +
                "  storePassword=<your_keystore_password>\n" +
                "  keyAlias=<your_key_alias>\n" +
                "  keyPassword=<your_key_password>\n"
            )
        }
    }
}
