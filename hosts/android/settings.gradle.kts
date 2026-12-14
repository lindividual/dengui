pluginManagement {
    repositories {
        google()
        if (System.getenv("DENGUI_CI_CENTRAL_MIRROR") == "1") {
            maven("https://maven-central.storage-download.googleapis.com/maven2/")
        }
        mavenCentral()
        gradlePluginPortal()
    }
}
dependencyResolutionManagement {
    repositoriesMode.set(RepositoriesMode.FAIL_ON_PROJECT_REPOS)
    repositories {
        google()
        if (System.getenv("DENGUI_CI_CENTRAL_MIRROR") == "1") {
            maven("https://maven-central.storage-download.googleapis.com/maven2/")
        }
        mavenCentral()
    }
}
rootProject.name = "dengui-android"
include(":dengui-android", ":app", ":madolumo-register")
