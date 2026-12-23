plugins {
    id("com.android.library")
    kotlin("android")
    kotlin("plugin.compose")
}

android {
    namespace = "ai.dengui.android"
    compileSdk = 36

    defaultConfig {
        minSdk = 28
        consumerProguardFiles("consumer-rules.pro")
    }

    buildFeatures {
        buildConfig = true
        compose = true
    }

    testOptions {
        unitTests.isReturnDefaultValues = true
        unitTests.all {
            it.inputs.file("../../../demos/reading/__snapshot__/journal.json")
            it.inputs.file("../../../demos/reading/__snapshot__/history.json")
            it.inputs.file("../../../ui/__snapshot__/motion.json")
            it.inputs.file("../../../ui/__snapshot__/grid.json")
            it.inputs.file("../../../ui/__snapshot__/inline.json")
            it.inputs.file("../../../ui/__snapshot__/chart.json")
            it.inputs.file("../../../ui/__snapshot__/composition.json")
            it.inputs.file("../../../ui/__snapshot__/gestures.json")
            it.inputs.file("../../../ui/__snapshot__/containers.json")
            it.inputs.file("../../../ui/__snapshot__/control_content.json")
            it.inputs.file("../../../ui/__snapshot__/navigation_content.json")
            it.inputs.file("../../../ui/__snapshot__/floating_bars.json")
            it.inputs.file("../../../ui/driver/fixtures/graphics/__snapshot__/graphics.json")
            it.inputs.file("../../../ui/__snapshot__/row_motion.json")
            it.inputs.file("../../../ui/__snapshot__/route_page.json")
            it.inputs.file("../../../ui/rows/__snapshot__/inventory.json")
            it.inputs.file("../../../ui/driver/fixtures/__snapshot__/detail.json")
            it.inputs.file("../../../ui/driver/fixtures/__snapshot__/split.json")
            it.inputs.file("../../../ui/driver/fixtures/progress/__snapshot__/progress.json")
            it.inputs.file("../../../testing/conformance/semantic_ui_v1.json")
            it.inputs.file("../../../testing/conformance/wire_binary_v1.json")
            it.inputs.file("../../../testing/conformance/wire_binary_v2.json")
            it.inputs.file("../../../testing/conformance/gesture_bindings_v1.json")
        }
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
}

dependencies {
    implementation("org.jetbrains.kotlinx:kotlinx-coroutines-android:1.9.0")
    implementation("com.squareup.okhttp3:okhttp:4.12.0")
    implementation(platform("androidx.compose:compose-bom:2025.12.01"))
    implementation("androidx.compose.ui:ui")
    implementation("androidx.activity:activity-compose:1.12.4")
    implementation("androidx.lifecycle:lifecycle-runtime-compose:2.9.4")
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended")
    testImplementation("junit:junit:4.13.2")
    testImplementation("org.json:json:20240303")
}
