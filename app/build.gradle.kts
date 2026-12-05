import java.util.Properties

plugins {
    alias(libs.plugins.android.application)
    alias(libs.plugins.kotlin.android)
    alias(libs.plugins.kotlin.compose)
    alias(libs.plugins.ksp)
}

// Optional: Google Sign-In web client ID (OAuth "Web application" client from Google Cloud).
// Pass via -PGOOGLE_WEB_CLIENT_ID=... or env GOOGLE_WEB_CLIENT_ID. App works fully without it.
val googleWebClientId: String =
    (project.findProperty("GOOGLE_WEB_CLIENT_ID") as String?)
        ?: System.getenv("GOOGLE_WEB_CLIENT_ID") ?: ""

// Optional: Hosted Privacy Policy URL (shown in Settings -> Privacy Policy alongside the offline summary).
val privacyPolicyUrl: String =
    (project.findProperty("PRIVACY_POLICY_URL") as String?)
        ?: System.getenv("PRIVACY_POLICY_URL") ?: ""

// Release keystore: loaded from root keystore.properties (local) or RELEASE_KEYSTORE_* env vars (CI).
val keystorePropsFile = rootProject.file("keystore.properties")
val keystoreProps = Properties().apply {
    if (keystorePropsFile.exists()) keystorePropsFile.inputStream().use(::load)
}
val releaseKeystorePath: String? =
    System.getenv("RELEASE_KEYSTORE_PATH") ?: keystoreProps.getProperty("storeFile")
val releaseKeystoreFile = releaseKeystorePath?.let { path ->
    val f = file(path)
    if (f.exists()) f else rootProject.file(path)
}
val hasReleaseKeystore = releaseKeystoreFile != null && releaseKeystoreFile.exists()

val ciVersionCode = (project.findProperty("VERSION_CODE") as String?)?.toIntOrNull()
    ?: System.getenv("VERSION_CODE")?.toIntOrNull() ?: 1
val ciVersionName = (project.findProperty("VERSION_NAME") as String?)
    ?: System.getenv("VERSION_NAME") ?: "1.0.0"

android {
    namespace = "com.hikmahlab.olet"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.hikmahlab.olet"
        minSdk = 26
        targetSdk = 36
        versionCode = ciVersionCode
        versionName = ciVersionName
        buildConfigField("String", "GOOGLE_WEB_CLIENT_ID", "\"$googleWebClientId\"")
        buildConfigField("String", "PRIVACY_POLICY_URL", "\"$privacyPolicyUrl\"")
        vectorDrawables { useSupportLibrary = true }
    }

    signingConfigs {
        // Committed debug keystore keeps the signature stable across machines and CI runs,
        // so debug/sideload APKs install as updates over old ones.
        getByName("debug") {
            storeFile = file("debug.keystore")
            storePassword = "android"
            keyAlias = "androiddebugkey"
            keyPassword = "android"
        }
        if (hasReleaseKeystore) {
            create("release") {
                storeFile = releaseKeystoreFile
                storePassword = System.getenv("RELEASE_KEYSTORE_PASSWORD")
                    ?: keystoreProps.getProperty("storePassword")
                keyAlias = System.getenv("RELEASE_KEY_ALIAS")
                    ?: keystoreProps.getProperty("keyAlias")
                keyPassword = System.getenv("RELEASE_KEY_PASSWORD")
                    ?: keystoreProps.getProperty("keyPassword")
            }
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            isDebuggable = false
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
            signingConfig = if (hasReleaseKeystore) signingConfigs.getByName("release")
            else signingConfigs.getByName("debug")
            ndk {
                debugSymbolLevel = "FULL"
            }
        }
    }
    lint {
        abortOnError = true
        checkReleaseBuilds = true
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    kotlinOptions {
        jvmTarget = "17"
    }
    buildFeatures {
        compose = true
        buildConfig = true
    }
    testOptions {
        unitTests {
            isIncludeAndroidResources = true
            all {
                it.systemProperty("robolectric.graphicsMode", "NATIVE")
                it.systemProperty("roborazzi.test.record", "true")
            }
        }
    }
    packaging {
        resources { excludes += "/META-INF/{AL2.0,LGPL2.1}" }
    }
}

ksp {
    arg("room.schemaLocation", "$projectDir/schemas")
}

// Guard against accidentally building a debug-signed Play Store App Bundle.
val allowDebugBundle = (project.findProperty("ALLOW_DEBUG_SIGNING") as String?)?.toBoolean() ?: false
gradle.taskGraph.whenReady {
    if (hasTask(":app:bundleRelease") && !hasReleaseKeystore && !allowDebugBundle) {
        throw GradleException(
            "Release keystore is required for :app:bundleRelease (Google Play rejects debug-signed AABs). " +
                "Configure keystore.properties (see keystore.properties.example) or RELEASE_KEYSTORE_* env vars. " +
                "For a local dry-run bundle without a release key, pass -PALLOW_DEBUG_SIGNING=true."
        )
    }
}

// Package merged native .so files into a Play Console–compatible native-debug-symbols.zip.
// AndroidX dependencies (graphics-path, datastore) ship pre-stripped .so files that AGP's
// extractReleaseNativeDebugMetadata skips, so this zip lets you upload symbols to Play Console
// to clear the "native code without debug symbols" warning.
val packageReleaseNativeDebugSymbols by tasks.registering(Zip::class) {
    dependsOn("mergeReleaseNativeLibs")
    from(layout.buildDirectory.dir("intermediates/merged_native_libs/release/mergeReleaseNativeLibs/out/lib"))
    destinationDirectory.set(layout.buildDirectory.dir("outputs/native-debug-symbols/release"))
    archiveFileName.set("native-debug-symbols.zip")
    includeEmptyDirs = false
}

tasks.configureEach {
    if (name == "bundleRelease") {
        finalizedBy(packageReleaseNativeDebugSymbols)
    }
}

dependencies {
    implementation(libs.androidx.core.ktx)
    implementation(libs.androidx.lifecycle.runtime.ktx)
    implementation(libs.androidx.lifecycle.runtime.compose)
    implementation(libs.androidx.lifecycle.viewmodel.compose)
    implementation(libs.androidx.activity.compose)
    implementation(platform(libs.androidx.compose.bom))
    implementation(libs.androidx.ui)
    implementation(libs.androidx.ui.graphics)
    implementation(libs.androidx.ui.tooling.preview)
    implementation(libs.androidx.material3)
    implementation(libs.androidx.material.icons.extended)
    implementation(libs.androidx.navigation.compose)
    implementation(libs.androidx.room.runtime)
    implementation(libs.androidx.room.ktx)
    ksp(libs.androidx.room.compiler)
    implementation(libs.androidx.datastore.preferences)
    implementation(libs.androidx.credentials)
    implementation(libs.androidx.credentials.play.services)
    implementation(libs.googleid)
    debugImplementation(libs.androidx.ui.tooling)
    debugImplementation(libs.androidx.ui.test.manifest)

    testImplementation(libs.junit)
    testImplementation(libs.robolectric)
    testImplementation(platform(libs.androidx.compose.bom))
    testImplementation(libs.androidx.ui.test.junit4)
    testImplementation(libs.roborazzi)
    testImplementation(libs.roborazzi.compose)
    testImplementation(libs.roborazzi.junit)
}
