import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "dev.anttila.honyakuai"
    // flutter_secure_storage 11 and flutter_local_notifications 23 build
    // against API 37; Flutter still defaults to 36.
    compileSdk = 37
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications uses newer Java APIs on old Androids.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "dev.anttila.honyakuai"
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

        // Only the processors the build is for. Flutter leaves out its own
        // code for the others, but not that of libraries such as ONNX
        // Runtime, which made an APK for 64-bit ARM 55 MB larger.
        val abis = mapOf(
            "android-arm" to "armeabi-v7a",
            "android-arm64" to "arm64-v8a",
            "android-x64" to "x86_64",
        )
        val wanted = (project.findProperty("target-platform") as String?)
            ?.split(",")
            ?.mapNotNull { abis[it] }
            .orEmpty()
        if (wanted.isNotEmpty() && project.findProperty("split-per-abi") != "true") {
            ndk {
                abiFilters.clear()
                abiFilters.addAll(wanted)
            }
        }
    }

    // The release key: android/key.properties (written from the repository's
    // secrets by the build workflow), or the ANDROID_* variables. The same key
    // on every build, so a new APK installs over the last one. Without it, the
    // machine's debug key.
    val keystoreProperties = Properties()
    val keystorePropertiesFile = rootProject.file("key.properties")
    if (keystorePropertiesFile.exists()) {
        keystoreProperties.load(FileInputStream(keystorePropertiesFile))
    }
    val releaseStoreFile = keystoreProperties["storeFile"]?.toString()
        ?: System.getenv("ANDROID_STORE_FILE")

    signingConfigs {
        if (releaseStoreFile != null) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"]?.toString() ?: System.getenv("ANDROID_KEY_ALIAS")
                keyPassword = keystoreProperties["keyPassword"]?.toString() ?: System.getenv("ANDROID_KEY_PASSWORD")
                storeFile = file(releaseStoreFile)
                storePassword = keystoreProperties["storePassword"]?.toString() ?: System.getenv("ANDROID_STORE_PASSWORD")
            }
        }
    }

    buildTypes {
        release {
            signingConfig = signingConfigs.findByName("release")
                ?: signingConfigs.getByName("debug")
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
}
