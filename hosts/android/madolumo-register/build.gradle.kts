plugins {
    id("com.android.application")
    kotlin("android")
    kotlin("plugin.compose")
}

android {
    namespace = "ai.dengui.madolumo.register"
    compileSdk = 36

    defaultConfig {
        applicationId = "ai.dengui.madolumo.register"
        minSdk = 28
        targetSdk = 36
        versionCode = 1
        versionName = "0.8.0"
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
        getByName("main") {
            jniLibs.srcDir("../../../_build/android-madolumo-register/" + (System.getenv("ABI") ?: "arm64-v8a") + "/lib")
        }
    }
}

dependencies {
    implementation(project(":dengui-android"))
    implementation("androidx.core:core-ktx:1.15.0")
    implementation(platform("androidx.compose:compose-bom:2025.12.01"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    implementation("androidx.activity:activity-compose:1.12.4")
}
