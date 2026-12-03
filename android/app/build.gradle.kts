import java.util.Properties

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
    id("com.google.devtools.ksp")
}

// Play upload signing comes only from a private properties file outside the repository (storeFile, storePassword,
// keyAlias, keyPassword), named by an absolute MENULET_ANDROID_SIGNING_PROPERTIES. Problems with it fail only release
// work (via preReleaseBuild), so debug builds and unit tests ignore a stale variable. MENULET_ANDROID_STORE_BUILD=1
// refuses to build a release without it; the unsigned inspection build (menuletUnsignedRelease) never reads a key.
val unsignedRelease = providers.gradleProperty("menuletUnsignedRelease").orNull == "true"
val storeBuild = providers.environmentVariable("MENULET_ANDROID_STORE_BUILD").orNull == "1"
val signingPath = providers.environmentVariable("MENULET_ANDROID_SIGNING_PROPERTIES").orNull?.takeUnless { unsignedRelease }
val (uploadSigning: Properties?, signingProblem: String?) = signingPath?.let { path ->
    val file = File(path)
    val properties = Properties()
    when {
        !file.isAbsolute -> null to "MENULET_ANDROID_SIGNING_PROPERTIES must be an absolute path"
        !file.isFile || runCatching { file.inputStream().use(properties::load) }.isFailure -> null to "MENULET_ANDROID_SIGNING_PROPERTIES does not point to a readable file"
        else -> {
            val missing = listOf("storeFile", "storePassword", "keyAlias", "keyPassword").filter { properties.getProperty(it).isNullOrBlank() }
            val store = File(properties.getProperty("storeFile").orEmpty()).let { if (it.isAbsolute) it else File(file.parentFile, it.path) }
            when {
                missing.isNotEmpty() -> null to "Upload signing properties are missing: ${missing.joinToString()}"
                !store.isFile -> null to "The upload keystore named in the signing properties does not exist"
                else -> properties.apply { setProperty("storeFile", store.absolutePath) } to null
            }
        }
    }
} ?: (null to null)
val releaseSigningProblem = signingProblem ?: when {
    storeBuild && unsignedRelease -> "MENULET_ANDROID_STORE_BUILD=1 cannot be combined with menuletUnsignedRelease"
    storeBuild && uploadSigning == null -> "MENULET_ANDROID_STORE_BUILD=1 needs MENULET_ANDROID_SIGNING_PROPERTIES"
    else -> null
}
val checkUploadSigning = tasks.register("checkUploadSigning") {
    val problem = releaseSigningProblem
    doLast { if (problem != null) throw GradleException(problem) }
}
tasks.matching { it.name == "preReleaseBuild" }.configureEach { dependsOn(checkUploadSigning) }

val publicSettings = Properties().apply {
    val file = rootProject.file("../Config/Local.xcconfig")
    if (file.isFile) file.inputStream().use { load(it) }
}
val analyticsToken = publicSettings.getProperty("MENULET_POSTHOG_TOKEN", "").trim()
require(analyticsToken.isEmpty() || analyticsToken.matches(Regex("phc_[A-Za-z0-9]+")))

android {
    namespace = "com.ziweiliu.xiaojiudan"
    compileSdk = 36
    defaultConfig {
        applicationId = "com.ziweiliu.xiaojiudan"
        buildConfigField("String", "POSTHOG_TOKEN", "\"$analyticsToken\"")
        minSdk = 26
        targetSdk = 36
        versionCode = 3
        versionName = "1.0.0"
        testInstrumentationRunner = "androidx.test.runner.AndroidJUnitRunner"
    }
    buildFeatures { compose = true; buildConfig = true }
    signingConfigs {
        if (uploadSigning != null) create("upload") {
            storeFile = file(uploadSigning.getProperty("storeFile"))
            storePassword = uploadSigning.getProperty("storePassword")
            keyAlias = uploadSigning.getProperty("keyAlias")
            keyPassword = uploadSigning.getProperty("keyPassword")
        }
    }
    compileOptions { sourceCompatibility = JavaVersion.VERSION_17; targetCompatibility = JavaVersion.VERSION_17 }
    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            // The reproducible inspection build must never use a developer or upload key.
            signingConfig = if (unsignedRelease) null else signingConfigs.findByName("upload")
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"), "proguard-rules.pro")
        }
    }
    sourceSets.getByName("main").assets.srcDirs("../../Kit/Sources/Catalog/Resources", "../../Kit/Sources/Ink/Resources")
    packaging { resources.excludes += "/META-INF/{AL2.0,LGPL2.1}" }
    testOptions { unitTests.isIncludeAndroidResources = true }
}

ksp { arg("room.schemaLocation", "$projectDir/schemas") }

dependencies {
    implementation(project(":core"))
    val composeBom = platform("androidx.compose:compose-bom:2025.08.01")
    implementation(composeBom)
    androidTestImplementation(composeBom)
    implementation("androidx.activity:activity-compose:1.10.1")
    implementation("androidx.appcompat:appcompat:1.7.1")
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.ui:ui-tooling-preview")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.lifecycle:lifecycle-viewmodel-compose:2.9.3")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.9.3")
    implementation("androidx.core:core-ktx:1.17.0")
    implementation("androidx.core:core-splashscreen:1.0.1")
    implementation("androidx.room:room-runtime:2.8.4")
    implementation("androidx.room:room-ktx:2.8.4")
    ksp("androidx.room:room-compiler:2.8.4")
    implementation("org.jetbrains.kotlinx:kotlinx-serialization-json:1.9.0")
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.10.2")
    implementation("com.google.mlkit:text-recognition:16.0.1")
    implementation("com.google.mlkit:text-recognition-chinese:16.0.1")
    implementation("androidx.exifinterface:exifinterface:1.4.2")
    implementation("com.android.billingclient:billing-ktx:9.1.0")
    testImplementation("junit:junit:4.13.2")
    androidTestImplementation("androidx.test.ext:junit:1.2.1")
    androidTestImplementation("androidx.test.espresso:espresso-core:3.6.1")
    androidTestImplementation("androidx.compose.ui:ui-test-junit4")
    debugImplementation("androidx.compose.ui:ui-tooling")
    debugImplementation("androidx.compose.ui:ui-test-manifest")
}
