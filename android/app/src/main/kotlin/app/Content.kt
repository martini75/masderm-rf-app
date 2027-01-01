package com.sharifjano.masdermrf

import android.content.Context
import android.util.AtomicFile
import com.sharifjano.masdermrf.kit.DeviceFunction
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.withContext
import kotlinx.serialization.Serializable
import kotlinx.serialization.json.Json
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.security.MessageDigest

// Los mismos JSON que lee la app de iPhone (App/Resources/Content).

@Serializable
data class TutorialContent(
    val sections: List<Section>,
    val faq: List<Faq>,
    val movements: Map<String, MovementGuide>? = null,
) {
    @Serializable data class Part(val id: String, val name: String, val text: String)

    @Serializable
    data class Section(
        val id: String,
        val title: String,
        val icon: String,
        val body: String? = null,
        val steps: List<String>? = null,
        val videoID: String? = null,
        val parts: List<Part>? = null,
    )

    @Serializable data class Faq(val q: String, val a: String)

    /** Cómo mover el aparato en cada función, a la vista durante la sesión. */
    @Serializable
    data class MovementGuide(val movement: String, val steps: List<String>, val note: String? = null, val image: String? = null)

    fun movementGuide(function: DeviceFunction): MovementGuide? = movements?.get(function.name)
}

@Serializable
data class Product(val id: String, val name: String, val subtitle: String, val url: String? = null, val imageURL: String? = null)

@Serializable
data class BrandConfig(
    val brandName: String,
    val isOfficial: Boolean,
    val palette: Palette,
    val typography: Typography,
    val cornerRadius: Float,
    val supportEmail: String,
    val shopURL: String,
    val videos: List<Video> = emptyList(),
) {
    @Serializable
    data class Palette(
        val brandCoral: String,
        val brandCoralSoft: String,
        val brandCoralDeep: String,
        val surface: String,
        val surfaceMuted: String,
        val ink: String,
        val inkSecondary: String,
    ) {
        /** Un color mal escrito haría fallar todas las pantallas: se comprueba antes de aceptarlo. */
        val isValid: Boolean
            get() = listOf(brandCoral, brandCoralSoft, brandCoralDeep, surface, surfaceMuted, ink, inkSecondary)
                .all { Regex("#[0-9A-Fa-f]{6}").matches(it) }
    }

    @Serializable data class Typography(val sectionTitleTracking: Float, val uppercaseSectionTitles: Boolean)
    @Serializable data class Video(val id: String, val title: String, val url: String, val poster: String, val placement: List<String>)
}

data class Content(
    val tutorial: TutorialContent,
    val products: List<Product>,
    val brand: BrandConfig,
    /** Cuándo llegó el último contenido por aire. null = el que trae la instalación. */
    val updatedAtMillis: Long? = null,
) {
    fun product(function: DeviceFunction): Product? = products.firstOrNull { it.id == function.recommendedProductID }
}

/**
 * El manual, los productos y la marca llegan solos, sin instalar nada: los mismos archivos que usa la app de iPhone.
 *
 * - Nada que no se pueda leer entra: se comprueba su huella y que esta versión sabe leerlo.
 * - Lo descargado es de una instalación: al instalar otra se tira, porque trae dentro el contenido de su momento.
 * - Solo se bajan los nombres conocidos. Los fallos de red se callan: se reintenta al volver a la app.
 */
class ContentCenter(
    private val context: Context,
    private val build: String = installedBuild(context),
    private val fetch: (String) -> ByteArray? = ::download,
) {
    @Serializable
    private data class Info(val build: String, val hashes: Map<String, String> = emptyMap(), val updatedAtMillis: Long? = null)

    @Serializable
    private data class Manifest(val files: Map<String, String>)

    private val dir = File(context.filesDir, "contenido")
    private val infoFile = File(dir, "info.json")
    private var info: Info
    private val state: MutableStateFlow<Content>
    val content: StateFlow<Content> get() = state.asStateFlow()
    private val checking = MutableStateFlow(false)
    val isChecking: StateFlow<Boolean> = checking.asStateFlow()
    private var lastCheck = 0L

    init {
        val saved = runCatching { json.decodeFromString<Info>(infoFile.readText()) }.getOrNull()
        if (saved?.build != build) dir.deleteRecursively()
        info = saved?.takeIf { it.build == build } ?: Info(build)
        state = MutableStateFlow(load())
    }

    private fun bundled(name: String): ByteArray = context.assets.open("contenido/$name.json").use { it.readBytes() }

    private fun <T> read(name: String, decode: (String) -> T): T {
        val downloaded = if (name in info.hashes) {
            runCatching { decode(File(dir, "$name.json").readText()) }.getOrNull()
        } else {
            null
        }
        return downloaded ?: decode(bundled(name).decodeToString())
    }

    private fun load() = Content(read("tutorial", ::tutorial), read("products", ::products), read("brand", ::brand), info.updatedAtMillis)

    /** Al abrir y al volver a la app, como mucho cada 5 minutos. */
    suspend fun checkIfDue() {
        if (System.currentTimeMillis() - lastCheck >= 5 * 60_000) checkNow()
    }

    suspend fun checkNow() {
        if (!checking.compareAndSet(expect = false, update = true)) return
        try {
            lastCheck = System.currentTimeMillis()
            withContext(Dispatchers.IO) { refresh() }
        } finally {
            checking.value = false
        }
    }

    private fun refresh() {
        val manifest = fetch("$FEED/manifest.json")
            ?.let { runCatching { json.decodeFromString<Manifest>(it.decodeToString()) }.getOrNull() } ?: return
        var changed = false
        for ((name, validate) in validators) {
            val expected = manifest.files[name]?.lowercase() ?: continue
            if (expected == (info.hashes[name] ?: sha256(bundled(name)))) continue
            val data = fetch("$FEED/$name.json") ?: continue
            if (sha256(data) != expected || runCatching { validate(data.decodeToString()) }.isFailure) continue
            dir.mkdirs()
            save(File(dir, "$name.json"), data)
            info = info.copy(hashes = info.hashes + (name to expected), updatedAtMillis = System.currentTimeMillis())
            save(infoFile, json.encodeToString(Info.serializer(), info).encodeToByteArray())
            changed = true
        }
        if (changed) state.value = load()
    }

    private fun save(file: File, data: ByteArray) {
        val atomic = AtomicFile(file)
        val out = atomic.startWrite()
        out.write(data)
        atomic.finishWrite(out)
    }

    companion object {
        const val FEED = "https://raw.githubusercontent.com/martini75/masderm-rf-app/actualizaciones/contenido"
        private val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }

        private fun tutorial(text: String) = json.decodeFromString<TutorialContent>(text)
        private fun products(text: String) = json.decodeFromString<List<Product>>(text)
        private fun brand(text: String) = json.decodeFromString<BrandConfig>(text).also { require(it.palette.isValid) }
        private val validators: Map<String, (String) -> Any> = mapOf("tutorial" to ::tutorial, "products" to ::products, "brand" to ::brand)

        fun sha256(data: ByteArray): String =
            MessageDigest.getInstance("SHA-256").digest(data).joinToString("") { "%02x".format(it) }

        /** Versión y momento de la instalación: cambia cada vez que se instala encima. */
        private fun installedBuild(context: Context): String =
            context.packageManager.getPackageInfo(context.packageName, 0).let { "${BuildConfig.VERSION_CODE}-${it.lastUpdateTime}" }

        private fun download(url: String): ByteArray? = runCatching {
            val c = URL(url).openConnection() as HttpURLConnection
            c.connectTimeout = 15_000
            c.readTimeout = 15_000
            c.useCaches = false
            try {
                if (c.responseCode == 200) c.inputStream.use { it.readBytes() } else null
            } finally {
                c.disconnect()
            }
        }.getOrNull()
    }
}
