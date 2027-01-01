package com.sharifjano.masdermrf

import android.util.AtomicFile
import com.sharifjano.masdermrf.kit.AppData
import com.sharifjano.masdermrf.kit.Moment
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.serialization.json.Json
import java.io.File
import java.time.Instant
import java.time.ZoneId

/** La hora del teléfono. Las pruebas la cambian para probar madrugadas y planes de hace semanas. */
object Clock {
    @Volatile var source: () -> Instant = Instant::now
    fun now(): Moment = Moment(source(), ZoneId.systemDefault())
}

/**
 * Todo lo que guarda la app, en un único archivo del teléfono. Cada cambio se escribe entero en el momento:
 * si Android cierra la app en mitad de una sesión, no se pierde nada.
 */
class Store(private val file: File) {
    private val disk = AtomicFile(file)
    private val state = MutableStateFlow(read())
    val data: StateFlow<AppData> = state.asStateFlow()

    /** Se llama después de cada cambio guardado. */
    var onChange: (AppData) -> Unit = {}

    @Synchronized
    fun update(change: (AppData) -> AppData) {
        val before = state.value
        val after = change(before).withoutStaleLater(Clock.now())
        if (after == before) return
        write(after)
        state.value = after
        onChange(after)
    }

    private fun read(): AppData {
        val text = runCatching { disk.readFully().decodeToString() }.getOrNull() ?: return AppData()
        return runCatching { json.decodeFromString<AppData>(text) }.getOrElse {
            // No debería pasar. Por si acaso, el archivo se aparta en vez de machacarlo.
            file.copyTo(File(file.parentFile, "datos-ilegibles.json"), overwrite = true)
            AppData()
        }
    }

    private fun write(data: AppData) {
        val out = disk.startWrite()
        try {
            out.write(json.encodeToString(AppData.serializer(), data).encodeToByteArray())
            disk.finishWrite(out)
        } catch (e: Exception) {
            disk.failWrite(out)
            throw e
        }
    }

    private companion object {
        /** Una versión futura puede añadir campos: los que no se conocen se ignoran y los que faltan toman su valor inicial. */
        val json = Json { ignoreUnknownKeys = true; encodeDefaults = true }
    }
}
