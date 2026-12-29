import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
}

android {
    namespace = "com.namanaryan.screenbee"
    compileSdk = 36

    defaultConfig {
        applicationId = "com.namanaryan.screenbee"
        minSdk = 26
        targetSdk = 36
        // GitHub builds number each APK by its run, so a new one always installs over the old one.
        versionCode = System.getenv("GITHUB_RUN_NUMBER")?.toIntOrNull() ?: 1
        versionName = "1.0"
    }

    // direct: the APK on GitHub. play: the bundle for Google Play (no exact alarms).
    flavorDimensions += "store"
    productFlavors {
        create("direct") { dimension = "store" }
        create("play") { dimension = "store" }
    }

    // Release signing: from ~/.android/screenbee-release.properties on your Mac, or SB_* environment
    // variables on GitHub. Without either, the release build falls back to the debug key.
    val signing = Properties().apply {
        val f = file(System.getProperty("user.home") + "/.android/screenbee-release.properties")
        if (f.exists()) f.inputStream().use { load(it) }
        System.getenv("SB_STORE_FILE")?.let { setProperty("storeFile", it) }
        System.getenv("SB_STORE_PASSWORD")?.let { setProperty("storePassword", it) }
        System.getenv("SB_KEY_ALIAS")?.let { setProperty("keyAlias", it) }
        System.getenv("SB_KEY_PASSWORD")?.let { setProperty("keyPassword", it) }
    }
    signingConfigs {
        if (signing.getProperty("storeFile") != null) create("release") {
            storeFile = file(signing.getProperty("storeFile"))
            storePassword = signing.getProperty("storePassword")
            keyAlias = signing.getProperty("keyAlias")
            keyPassword = signing.getProperty("keyPassword")
        }
    }
    buildTypes {
        release {
            isMinifyEnabled = false
            signingConfig = signingConfigs.findByName("release") ?: signingConfigs.getByName("debug")
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    buildFeatures { compose = true }
    testOptions { unitTests.isIncludeAndroidResources = true }
    // Fonts are shared with the Apple app; copied in by copyFonts below.
    sourceSets["main"].res.directories.add("build/generated/fontRes")
}



// Android resource names must be lowercase letters, digits and underscores.
val copyFonts by tasks.registering(Copy::class) {
    from(rootProject.file("../apple/Shared/Resources/Fonts")) { include("*.ttf") }
    into(layout.buildDirectory.dir("generated/fontRes/font"))
    rename { it.substringBeforeLast('.').lowercase().replace(Regex("[^a-z0-9]"), "_") + ".ttf" }
}
tasks.named("preBuild") { dependsOn(copyFonts) }

dependencies {
    val bom = platform("androidx.compose:compose-bom:2025.10.01")
    implementation(bom)
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.foundation:foundation")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.activity:activity-compose:1.11.0")
    implementation("androidx.core:core-ktx:1.17.0")
    implementation("androidx.glance:glance-appwidget:1.1.1")
    implementation("androidx.health.connect:connect-client:1.1.0")
    implementation("androidx.work:work-runtime-ktx:2.10.5")

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.16")
}
