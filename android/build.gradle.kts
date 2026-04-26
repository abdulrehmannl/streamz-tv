allprojects {
    repositories {
        google()
        mavenCentral()
    }

    // THIS is where the ruthless override block needs to live!
    // It replaces the old 1.12.0 logic entirely.
    configurations.all {
        resolutionStrategy.force(
            "androidx.core:core:1.13.1",
            "androidx.core:core-ktx:1.13.1",
            "androidx.window:window:1.3.0",
            "androidx.window:window-java:1.3.0"
        )
    }
}

val newBuildDir: Directory =
    rootProject.layout.buildDirectory
        .dir("../../build")
        .get()
rootProject.layout.buildDirectory.value(newBuildDir)

subprojects {
    val newSubprojectBuildDir: Directory = newBuildDir.dir(project.name)
    project.layout.buildDirectory.value(newSubprojectBuildDir)
}

subprojects {
    afterEvaluate {
        tasks.matching { it.name.contains("lintVital") }.configureEach {
            enabled = false
        }
    }
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}