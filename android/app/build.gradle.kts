import java.util.Properties
import java.io.FileInputStream

plugins {
    id("com.android.application")
    // START: FlutterFire Configuration
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
    // END: FlutterFire Configuration
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

val keystoreProperties = Properties()
val keystorePropertiesFile = rootProject.file("key.properties")
if (keystorePropertiesFile.exists()) {
    keystoreProperties.load(FileInputStream(keystorePropertiesFile))
}

val localProperties = Properties()
val localPropertiesFile = rootProject.file("local.properties")
if (localPropertiesFile.exists()) {
    localProperties.load(FileInputStream(localPropertiesFile))
}

val mapsApiKey = (project.findProperty("GOOGLE_MAPS_API_KEY") as String?)
    ?: localProperties.getProperty("MAPS_API_KEY")
    ?: localProperties.getProperty("GOOGLE_MAPS_API_KEY")
    ?: System.getenv("GOOGLE_MAPS_API_KEY")
    ?: ""

// Truecaller client IDs are public identifiers, one per app; empty until the app is registered with Truecaller
fun truecallerClientId(app: String): String =
    (project.findProperty("TRUECALLER_CLIENT_ID_" + app.uppercase()) as String?)
        ?: localProperties.getProperty("TRUECALLER_CLIENT_ID_" + app.uppercase())
        ?: ""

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
            manifestPlaceholders["GOOGLE_MAPS_API_KEY"] = mapsApiKey
            manifestPlaceholders["TRUECALLER_CLIENT_ID"] = truecallerClientId("customer")
        }
        create("worker") {
            dimension = "app"
            applicationId = "in.fixkaro.worker"
            manifestPlaceholders["GOOGLE_MAPS_API_KEY"] = mapsApiKey
            manifestPlaceholders["TRUECALLER_CLIENT_ID"] = truecallerClientId("worker")
        }
        // Admin operations console: independent applicationId so the Admin APK
        // installs side-by-side with (and never overwrites) Customer/Worker.
        create("admin") {
            dimension = "app"
            applicationId = "in.fixkaro.admin"
            manifestPlaceholders["GOOGLE_MAPS_API_KEY"] = mapsApiKey
            manifestPlaceholders["TRUECALLER_CLIENT_ID"] = ""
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
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(
                getDefaultProguardFile("proguard-android-optimize.txt"),
                "proguard-rules.pro"
            )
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

tasks.withType<com.flutter.gradle.tasks.FlutterTask>().configureEach {
    if (!project.hasProperty("target")) {
        if (name.contains("Worker", ignoreCase = true)) {
            targetPath = "lib/worker_main.dart"
        } else if (name.contains("Admin", ignoreCase = true)) {
            targetPath = "lib/admin_main.dart"
        }
    }
}

tasks.configureEach {
    if (name.contains("Release", ignoreCase = true) &&
        (name.contains("assemble", ignoreCase = true) || name.contains("bundle", ignoreCase = true)) &&
        !name.contains("Admin", ignoreCase = true)) {
        if (!keystorePropertiesFile.exists()) {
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
        if (mapsApiKey.isEmpty() || mapsApiKey.contains("Dummy", ignoreCase = true)) {
            doFirst {
                throw GradleException(
                    "\n\n[CONFIGURATION ERROR] Valid GOOGLE_MAPS_API_KEY required for production release.\n" +
                    "Provide it via -PGOOGLE_MAPS_API_KEY=<your_api_key> or set environment variable GOOGLE_MAPS_API_KEY.\n" +
                    "Do NOT use dummy keys in release builds.\n"
                )
            }
        }
    }
}

