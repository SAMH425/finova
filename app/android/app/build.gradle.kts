import java.util.Base64

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

android {
    namespace = "com.finova.finova"
    compileSdk = maxOf(flutter.compileSdkVersion, 37) // requerido por flutter_local_notifications
    ndkVersion = flutter.ndkVersion

    compileOptions {
        isCoreLibraryDesugaringEnabled = true
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        applicationId = "com.finova.finova"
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

    // Firma estable: todas las versiones deben firmarse con la MISMA clave o Android
    // rechaza instalar una actualización encima. La clave llega por el secreto de GitHub
    // FINOVA_KEYSTORE_BASE64 (nunca se sube al repositorio). Sin ella se usa la de depuración.
    val keystoreB64 = System.getenv("FINOVA_KEYSTORE_BASE64")
    val releaseKeystore = if (!keystoreB64.isNullOrBlank()) {
        val f = layout.buildDirectory.file("finova-release.p12").get().asFile
        f.parentFile.mkdirs()
        f.writeBytes(Base64.getMimeDecoder().decode(keystoreB64))
        f
    } else null

    signingConfigs {
        if (releaseKeystore != null) {
            create("release") {
                storeFile = releaseKeystore
                storeType = "PKCS12"
                storePassword = System.getenv("FINOVA_KEYSTORE_PASSWORD") ?: "finova-release"
                keyAlias = "finova"
                keyPassword = System.getenv("FINOVA_KEYSTORE_PASSWORD") ?: "finova-release"
            }
        }
    }

    buildTypes {
        release {
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfig = if (releaseKeystore != null) signingConfigs.getByName("release")
                            else signingConfigs.getByName("debug")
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
    implementation("androidx.window:window:1.0.0")
    implementation("androidx.window:window-java:1.0.0")
}
