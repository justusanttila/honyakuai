import java.io.FileInputStream
import java.util.Properties

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "fi.justusanttila.honyakuai"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
        // flutter_local_notifications uses newer Java APIs on old Androids.
        isCoreLibraryDesugaringEnabled = true
    }

    defaultConfig {
        applicationId = "fi.justusanttila.honyakuai"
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

    // The keystore's format, from its first bytes: a .jks file starts with
    // FE ED FE ED, anything else is taken as PKCS12. Gradle otherwise reads
    // every store as PKCS12 and fails on a JKS one ("DerInputStream.getLength():
    // lengthTag=109, too big").
    fun keystoreType(path: String): String? {
        val f = file(path)
        if (!f.isFile) return null
        val head = ByteArray(4)
        val read = FileInputStream(f).use { it.read(head) }
        val jks = read == 4 && head.contentEquals(
            byteArrayOf(0xFE.toByte(), 0xED.toByte(), 0xFE.toByte(), 0xED.toByte()))
        return if (jks) "JKS" else "PKCS12"
    }

    signingConfigs {
        if (releaseStoreFile != null) {
            create("release") {
                keyAlias = keystoreProperties["keyAlias"]?.toString() ?: System.getenv("ANDROID_KEY_ALIAS")
                keyPassword = keystoreProperties["keyPassword"]?.toString() ?: System.getenv("ANDROID_KEY_PASSWORD")
                storeFile = file(releaseStoreFile)
                storeType = keystoreType(releaseStoreFile)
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
