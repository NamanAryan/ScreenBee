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
        versionCode = 1
        versionName = "0.1"
    }

    buildTypes {
        release {
            isMinifyEnabled = false
            // Signed with the debug key so a release APK installs without extra setup.
            signingConfig = signingConfigs.getByName("debug")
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
