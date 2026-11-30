import com.android.build.api.dsl.ApplicationExtension
import org.jetbrains.kotlin.gradle.dsl.JvmTarget
import java.util.Base64
import java.util.Properties

plugins {
    id("com.android.application")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

val signingProperties = Properties()
val signingFile = rootProject.file("key.properties")
if (signingFile.exists()) signingFile.inputStream().use { signingProperties.load(it) }
val releaseRequested = gradle.startParameter.taskNames.any { it.contains("Release", ignoreCase = true) }
if (releaseRequested && !signingFile.exists()) error("Release signing is required. No debug-signing fallback is allowed.")

fun resolveGoogleMapsAndroidKey(): String {
    val dartDefines = (project.findProperty("dart-defines") as? String).orEmpty()
    for (entry in dartDefines.split(",").filter { it.isNotBlank() }) {
        val decoded = runCatching { String(Base64.getDecoder().decode(entry), Charsets.UTF_8) }.getOrDefault("")
        if (decoded.startsWith("GOOGLE_MAPS_ANDROID_KEY=")) {
            val value = decoded.substringAfter("=").trim()
            if (value.isNotEmpty()) return value
        }
    }
    val prop = (project.findProperty("GOOGLE_MAPS_ANDROID_KEY") as? String)?.trim().orEmpty()
    if (prop.isNotEmpty()) return prop
    return System.getenv("GOOGLE_MAPS_ANDROID_KEY")?.trim().orEmpty()
}

val googleMapsAndroidKey = resolveGoogleMapsAndroidKey()

extensions.configure<ApplicationExtension> {
    namespace = "pk.parkncharge.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    defaultConfig {
        applicationId = "pk.parkncharge.app"
        minSdk = 29
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
        manifestPlaceholders["GOOGLE_MAPS_ANDROID_KEY"] = googleMapsAndroidKey
    }
    signingConfigs {
        if (signingFile.exists()) create("release") {
            keyAlias = signingProperties.getProperty("keyAlias")
            keyPassword = signingProperties.getProperty("keyPassword")
            storeFile = file(signingProperties.getProperty("storeFile"))
            storePassword = signingProperties.getProperty("storePassword")
        }
    }
    buildTypes {
        getByName("release") {
            if (signingFile.exists()) signingConfig = signingConfigs.getByName("release")
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
}
kotlin {
    compilerOptions { jvmTarget.set(JvmTarget.JVM_17) }
}
flutter { source = "../.." }
