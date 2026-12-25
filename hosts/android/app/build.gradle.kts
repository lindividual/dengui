plugins {
    id("com.android.application")
    kotlin("android")
    kotlin("plugin.compose")
}

val example = providers.environmentVariable("DENGUI_ANDROID_EXAMPLE").orNull
val music = example == "music"
val reading = example == "reading"
val inventory = example == "inventory"
val semantic = example == "semantic"
val coreAbi = providers.environmentVariable("ABI").orElse("arm64-v8a").get()
if (semantic) {
    layout.buildDirectory.set(file(providers.environmentVariable("DENGUI_APP_BUILD").get()))
}
android {
    namespace = "ai.dengui.compose"
    compileSdk = 36

    defaultConfig {
        applicationId = when (example) {
            "semantic" -> providers.environmentVariable("DENGUI_APP_ID").get()
            "music" -> "ai.dengui.music"
            "inventory" -> "ai.dengui.inventory"
            "reading" -> "ai.dengui.reading"
            else -> "ai.dengui.compose"
        }
        manifestPlaceholders["appLabel"] = when (example) {
            "semantic" -> providers.environmentVariable("DENGUI_APP_NAME").get()
            "music" -> "DengUI Music"
            "inventory" -> "Inventory Test"
            "reading" -> "Reading Journal"
            else -> "dengui Todos"
        }
        manifestPlaceholders["launcher"] = "ai.dengui.compose.MainActivity"
        val slice = if (semantic) providers.environmentVariable("DENGUI_APP_SLICE").get() else "journal"
        buildConfigField("String", "DENGUI_SLICE", "\"$slice\"")
        ndk { abiFilters += coreAbi.split(",") }
        minSdk = 28
        targetSdk = 36
        versionCode = 1
        versionName = "0.7.0"
    }

    if (semantic) {
        buildTypes.create("capture") {
            initWith(buildTypes.getByName("debug"))
            matchingFallbacks += listOf("debug")
            manifestPlaceholders["launcher"] = "ai.dengui.compose.CaptureActivity"
        }
        // Apply the same shrinking to store builds and local measurements.
        // In particular Compose's extended icon set should cost only the
        // glyphs the host actually uses.
        buildTypes.getByName("release") {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
        }
    }
    if (reading) {
        buildTypes.create("frames") {
            initWith(buildTypes.getByName("debug"))
            matchingFallbacks += listOf("debug")
            applicationIdSuffix = ".frames"
            manifestPlaceholders["launcher"] = "ai.dengui.compose.ReadingFrames"
        }
    }
    if (reading || semantic) {
        // Exercise the release library and Android runtime with debugging
        // disabled. The local key only installs this distinct test app.
        buildTypes.create("benchmark") {
            initWith(buildTypes.getByName("release"))
            isDebuggable = false
            matchingFallbacks += listOf("release")
            signingConfig = signingConfigs.getByName("debug")
            applicationIdSuffix = ".benchmark"
            if (reading) manifestPlaceholders["launcher"] = "ai.dengui.compose.ReadingFrames"
        }
    }

    buildFeatures {
        compose = true
        buildConfig = true
    }

    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }

    kotlin {
        compilerOptions {
            jvmTarget.set(org.jetbrains.kotlin.gradle.dsl.JvmTarget.JVM_17)
        }
    }

    sourceSets {
        if (reading) getByName("benchmark").java.setSrcDirs(listOf("src/frames/java"))
        getByName("main") {
            if (music) {
                java.setSrcDirs(listOf("src/music/java"))
            } else if (reading || semantic) {
                java.setSrcDirs(listOf("src/semantic/java"))
            }
            if (semantic) {
                jniLibs.srcDir(providers.environmentVariable("DENGUI_APP_JNI").get())
            } else if (inventory) {
                java.setSrcDirs(listOf("src/inventory/java"))
                assets.srcDir("../../../ui/rows/__snapshot__")
            } else {
                val nativeDir = when {
                    music -> "android-music"
                    reading -> "android-reading"
                    else -> "android-deng"
                }
                jniLibs.srcDir("../../../_build/$nativeDir/$coreAbi/lib")
            }
        }
    }
}

dependencies {
    implementation(project(":dengui-android"))
    implementation(platform("androidx.compose:compose-bom:2025.12.01"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.activity:activity-compose:1.12.4")
}
