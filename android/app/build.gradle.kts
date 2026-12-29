import java.net.URI
import java.security.MessageDigest

plugins {
    id("com.android.application")
    // The Flutter Gradle Plugin must be applied after the Android and Kotlin Gradle plugins.
    id("dev.flutter.flutter-gradle-plugin")
}

// Override the wrapper's 2025 extractor at build time. Never fetch code on the phone.
val extractorVersion = "2026.12.12"
val extractorDigest = "64dc23fcd1838b1c085d20b4e60c63add7d8847f93348f58f28dc91ddf9a07cf"
val extractorRes = layout.buildDirectory.dir("generated/pixieExtractor/res")
val bundleExtractor by tasks.registering {
    inputs.property("version", extractorVersion)
    inputs.property("digest", extractorDigest)
    val binary = extractorRes.map { it.file("raw/ytdlp") }
    outputs.file(binary)
    doLast {
        val target = binary.get().asFile
        target.parentFile.mkdirs()
        val url = "https://github.com/yt-dlp/yt-dlp/releases/download/$extractorVersion/yt-dlp"
        val bytes = URI(url).toURL().openStream().use { it.readBytes() }
        val hash = MessageDigest.getInstance("SHA-256").digest(bytes).joinToString("") { "%02x".format(it) }
        check(hash == extractorDigest) { "yt-dlp checksum mismatch" }
        target.writeBytes(bytes)
    }
}
tasks.named("preBuild") { dependsOn(bundleExtractor) }

android {
    sourceSets["main"].res.srcDir(extractorRes.get().asFile)
    packaging.jniLibs.useLegacyPackaging = true
    packaging.jniLibs.keepDebugSymbols += "**/libpython.zip.so"
    packaging.jniLibs.excludes += "lib/x86/**"
    namespace = "com.example.prototype"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    // Let Android map Flutter's debug kernel directly from the APK.
    androidResources {
        noCompress += "kernel_blob.bin"
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    defaultConfig {
        // TODO: Specify your own unique Application ID (https://developer.android.com/studio/build/application-id.html).
        applicationId = "com.example.prototype"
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

    val releaseDir = rootProject.file(
        providers.environmentVariable("PIXIE_SIGNING_DIR")
            .orElse(System.getProperty("user.home") + "/.android/pixie-signing").get()
    )
    val releaseKey = signingConfigs.create("pixieRelease") {
        storeFile = releaseDir.resolve("pixie-release.p12")
        storeType = "PKCS12"
        keyAlias = "pixie-release"
        val passwordFile = releaseDir.resolve("keystore.password")
        if (passwordFile.isFile) {
            storePassword = passwordFile.readText().trim()
            keyPassword = storePassword
        }
    }

    buildTypes {
        release {
            proguardFiles("proguard-rules.pro")
            signingConfig = releaseKey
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
    implementation("io.github.junkfood02.youtubedl-android:library:0.18.1")
}
