import java.util.Properties

plugins {
    id("com.android.application")
    id("com.google.gms.google-services")
    id("com.google.firebase.crashlytics")
    id("kotlin-android")
    id("dev.flutter.flutter-gradle-plugin")
}

val signingProps = Properties().apply {
    val localPropsFile = rootProject.file("local.properties")
    if (localPropsFile.exists()) {
        localPropsFile.inputStream().use { load(it) }
    }
}

val keyAliasValue = signingProps.getProperty("KEY_ALIAS", System.getenv("KEY_ALIAS") ?: "streamztv")
val keyPasswordValue = signingProps.getProperty("KEY_PASS", System.getenv("KEY_PASS") ?: "")
val keystorePathValue = signingProps.getProperty("KEYSTORE_PATH", System.getenv("KEYSTORE_PATH") ?: "").trim()
val keystoreFileValue = if (keystorePathValue.isNotEmpty()) rootProject.file(keystorePathValue) else null
val keystorePasswordValue = signingProps.getProperty("KEYSTORE_PASS", System.getenv("KEYSTORE_PASS") ?: "")
val hasReleaseSigning = keystoreFileValue != null && keystoreFileValue.exists()

android {
    namespace = "com.streamztv.app"
    compileSdk = flutter.compileSdkVersion
    ndkVersion = flutter.ndkVersion

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlinOptions {
        jvmTarget = "17"
    }
    lint {
        disable += "NullSafeMutableLiveData"
    }

    defaultConfig {
        applicationId = "com.streamztv.app"
        minSdk = flutter.minSdkVersion
        targetSdk = flutter.targetSdkVersion
        versionCode = flutter.versionCode
        versionName = flutter.versionName
    }

    signingConfigs {
        create("release") {
            if (hasReleaseSigning) {
                keyAlias = keyAliasValue
                keyPassword = keyPasswordValue
                storeFile = keystoreFileValue
                storePassword = keystorePasswordValue
            }
        }
    }

    buildTypes {
        release {
            signingConfig = if (hasReleaseSigning) {
                signingConfigs.getByName("release")
            } else {
                // Keep release packaging unblocked for QA/client builds when a
                // private release keystore is not present on this machine.
                signingConfigs.getByName("debug")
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

dependencies {
    // FIX #1 — strictly force a newest androidx.core so EditorInfoCompat has
    // setStylusHandwritingEnabled() and the app no longer crashes on API 34.
    implementation("androidx.core:core-ktx:1.13.1")

    // AppCompat (required for AppCompatActivity in native pages)
    implementation("androidx.appcompat:appcompat:1.6.1")
    // RecyclerView (required for MediaCardAdapter, CategoryAdapter)
    implementation("androidx.recyclerview:recyclerview:1.3.2")
    // CardView (required for MediaCard items)
    implementation("androidx.cardview:cardview:1.0.0")
    // ConstraintLayout (required for activity_vod.xml, activity_series.xml)
    implementation("androidx.constraintlayout:constraintlayout:2.1.4")
    // Glide — images for media cards, detail posters
    implementation("com.github.bumptech.glide:glide:4.16.0")
    // OkHttp — used by ApiService for VOD/Series info detail fetches
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    // Kotlin Coroutines
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.7.3")

    // Media3 (ExoPlayer)
    implementation("androidx.media3:media3-exoplayer:1.2.1")
    implementation("androidx.media3:media3-ui:1.2.1")
    implementation("androidx.media3:media3-exoplayer-hls:1.2.1")

    // EncryptedSharedPreferences for secure credential storage
    implementation("androidx.security:security-crypto:1.1.0-alpha06")
}

configurations.all {
    resolutionStrategy.force(
        "androidx.core:core:1.13.1",
        "androidx.core:core-ktx:1.13.1",
        "androidx.window:window:1.3.0",
        "androidx.window:window-java:1.3.0"
    )
}
