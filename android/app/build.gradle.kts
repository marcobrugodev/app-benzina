import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Chiavi personali: file escluso da Git, vedi chiavi.properties.esempio.
val chiavi = Properties().apply {
    val file = rootProject.file("chiavi.properties")
    if (file.exists()) file.inputStream().use { load(it) }
}

// Versione per il Play Store: flutter build appbundle -P firma=store
// Senza quel comando si usa la firma di prova, come negli APK da provare.
val perLoStore = providers.gradleProperty("firma").orNull == "store"
val firma = Properties().apply {
    if (perLoStore) {
        val file = rootProject.file("key.properties")
        if (!file.exists()) throw GradleException("Manca la chiave: usa strumenti/firma/crea-chiave.ps1")
        file.inputStream().use { load(it) }
        if (chiavi.getProperty("ADMOB_APP_ID") == null) throw GradleException("Manca ADMOB_APP_ID in chiavi.properties")
    }
}

android {
    namespace = "com.marcobrugo.carburauto"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.marcobrugo.carburauto"
        // You can update the following values to match your application needs.
        // For more information, see: https://flutter.dev/to/review-gradle-config.
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        // Uses the version code from pubspec.yaml. When using split APKs, 1000 * ABI_VERSION
        // is added automatically by Flutter. (https://developer.android.com/studio/build/configure-apk-splits#configure-APK-versions)
        // You can force using the value of versionCode by specifying the `-P force-version-code-ignoring-abi=true`
        // flag during build.
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        // Senza un ID proprio: app di prova di AdMob.
        manifestPlaceholders["idAdMob"] =
            chiavi.getProperty("ADMOB_APP_ID", "ca-app-pub-3940256099942544~3347511713")
    }

    signingConfigs {
        if (perLoStore) {
            create("store") {
                storeFile = file(firma.getProperty("storeFile"))
                storePassword = firma.getProperty("storePassword")
                keyAlias = firma.getProperty("keyAlias")
                keyPassword = firma.getProperty("storePassword")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.getByName(if (perLoStore) "store" else "debug")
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
