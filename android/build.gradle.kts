import com.android.build.api.variant.LibraryAndroidComponentsExtension

plugins {
    // Share the pinned AGP API with Android library subprojects.
    id("com.android.library") apply false
}

// Older Flutter plugins declare their own compileSdk (for example file_picker
// 8.0.7 uses API 34). Their resolved Android dependencies can require API 36.
// Apply a floor after each library's DSL is evaluated, but before AGP creates
// variants/tasks. Do not lower a newer SDK or change minSdk/targetSdk.
// Remove this bridge once the locked Android plugins all meet the SDK floor.
val minimumLibraryCompileSdk = 36

allprojects {
    repositories {
        google()
        mavenCentral()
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
    val libraryProject = this
    pluginManager.withPlugin("com.android.library") {
        libraryProject.extensions
            .getByType(LibraryAndroidComponentsExtension::class.java)
            .finalizeDsl { library ->
                val declared = library.compileSdk
                if (declared == null || declared < minimumLibraryCompileSdk) {
                    library.compileSdk = minimumLibraryCompileSdk
                    libraryProject.logger.lifecycle(
                        "Android compileSdk floor: ${libraryProject.path}: $declared -> $minimumLibraryCompileSdk"
                    )
                }
            }
    }
}
// Register all library callbacks before forcing application evaluation.
subprojects {
    project.evaluationDependsOn(":app")
}

tasks.register<Delete>("clean") {
    delete(rootProject.layout.buildDirectory)
}
