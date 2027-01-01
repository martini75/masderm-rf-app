import org.gradle.api.DefaultTask
import org.gradle.api.file.DirectoryProperty
import org.gradle.api.file.FileSystemOperations
import org.gradle.api.file.ConfigurableFileCollection
import org.gradle.api.tasks.InputFiles
import org.gradle.api.tasks.OutputDirectory
import org.gradle.api.tasks.PathSensitive
import org.gradle.api.tasks.PathSensitivity
import org.gradle.api.tasks.TaskAction
import javax.inject.Inject

plugins {
    id("com.android.application")
    id("org.jetbrains.kotlin.plugin.compose")
    id("org.jetbrains.kotlin.plugin.serialization")
}

/** El manual, los productos, la marca y las fotos salen de la carpeta de la app de iPhone: una sola copia para las dos. */
abstract class SharedAssets : DefaultTask() {
    @get:InputFiles @get:PathSensitive(PathSensitivity.NAME_ONLY) abstract val content: ConfigurableFileCollection
    @get:InputFiles @get:PathSensitive(PathSensitivity.NAME_ONLY) abstract val photos: ConfigurableFileCollection
    @get:OutputDirectory abstract val out: DirectoryProperty
    @get:Inject abstract val files: FileSystemOperations

    @TaskAction fun run() {
        files.sync {
            into(out)
            from(content) { into("contenido") }
            from(photos) {
                into("movimientos")
                eachFile { path = "movimientos/$name" }
                includeEmptyDirs = false
            }
        }
    }
}

val ios = rootDir.resolve("../App/Resources")
val sharedAssets = tasks.register<SharedAssets>("sharedAssets") {
    content.from(fileTree(ios.resolve("Content")) { include("*.json") })
    photos.from(fileTree(ios.resolve("Assets.xcassets")) { include("movimiento-*.imageset/*.jpg") })
}

fun secret(name: String): String? = providers.gradleProperty(name).orElse(providers.environmentVariable(name)).orNull

android {
    namespace = "com.sharifjano.masdermrf"
    compileSdk { version = release(37) { minorApiLevel = 1 } }

    defaultConfig {
        applicationId = "com.sharifjano.masdermrf"
        minSdk = 26
        targetSdk = 36
        // Sube de uno en uno con cada instalador que se reparte: Android no deja instalar uno más antiguo encima.
        versionCode = 1
        versionName = "1.0.1"
    }

    // La clave de firma vive fuera del repositorio, que es público (ver docs/ANDROID.md).
    val keystore = secret("MASDERM_KEYSTORE")
    if (keystore != null) {
        signingConfigs.create("reparto") {
            storeFile = file(keystore)
            storePassword = secret("MASDERM_KEYSTORE_PASSWORD")
            keyAlias = "masderm-rf"
            keyPassword = secret("MASDERM_KEYSTORE_PASSWORD")
        }
    }

    buildTypes {
        release {
            isMinifyEnabled = true
            isShrinkResources = true
            proguardFiles(getDefaultProguardFile("proguard-android-optimize.txt"))
            signingConfig = signingConfigs.findByName("reparto")
        }
    }
    compileOptions {
        sourceCompatibility = JavaVersion.VERSION_17
        targetCompatibility = JavaVersion.VERSION_17
    }
    buildFeatures {
        compose = true
        buildConfig = true
    }
    testOptions.unitTests {
        isIncludeAndroidResources = true
        all {
            it.systemProperty("capturas", providers.gradleProperty("capturas").getOrElse(""))
            it.systemProperty("robolectric.dependency.repo.url", "https://maven-central.storage-download.googleapis.com/maven2")
            it.maxHeapSize = "3g"
        }
    }
}

androidComponents.onVariants { variant ->
    variant.sources.assets?.addGeneratedSourceDirectory(sharedAssets, SharedAssets::out)
}

dependencies {
    implementation(project(":kit"))
    implementation(platform("androidx.compose:compose-bom:2026.12.00"))
    implementation("androidx.compose.material3:material3")
    implementation("androidx.compose.material:material-icons-extended:1.7.8")
    implementation("androidx.activity:activity-compose:1.13.1")
    implementation("androidx.core:core-ktx:1.20.0")
    implementation("androidx.media3:media3-exoplayer:1.11.2")
    implementation("androidx.media3:media3-ui:1.11.2")
    implementation("io.coil-kt.coil3:coil-compose:3.7.0")
    implementation("io.coil-kt.coil3:coil-network-okhttp:3.7.0")
    debugImplementation("androidx.compose.ui:ui-test-manifest")

    testImplementation("junit:junit:4.13.2")
    testImplementation("org.robolectric:robolectric:4.18.1")
    testImplementation(platform("androidx.compose:compose-bom:2026.12.00"))
    testImplementation("androidx.compose.ui:ui-test-junit4")

}
