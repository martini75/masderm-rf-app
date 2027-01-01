package com.sharifjano.masdermrf

import android.content.Context
import android.graphics.BitmapFactory
import androidx.test.core.app.ApplicationProvider
import com.sharifjano.masdermrf.kit.DeviceFunction
import kotlinx.coroutines.runBlocking
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.io.File

/** El contenido que llega por aire: solo entra lo que está entero y esta versión sabe leer. */
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class ContentTest {
    private val context = ApplicationProvider.getApplicationContext<Context>()
    private val bundled = context.assets.open("contenido/brand.json").use { it.readBytes() }.decodeToString()

    private fun center(brand: String, hash: String = ContentCenter.sha256(brand.encodeToByteArray()), build: String = "1") =
        ContentCenter(context, build) { url ->
            when {
                url.endsWith("manifest.json") -> """{"files":{"brand":"$hash","futuro":"00"}}""".encodeToByteArray()
                url.endsWith("brand.json") -> brand.encodeToByteArray()
                else -> null
            }
        }

    private fun ContentCenter.name(): String = runBlocking { checkNow() }.let { content.value.brand.brandName }

    @Test fun lasFotosDeLosMovimientosVanDentro() {
        val guides = ContentCenter(context, "1") { null }.content.value.tutorial.movements!!
        for (guide in guides.values) {
            val photo = context.assets.open("movimientos/${guide.image}.jpg").use(BitmapFactory::decodeStream)
            assertEquals(928, photo.width)
        }
        assertEquals(DeviceFunction.entries.map { it.name }.toSet(), guides.keys)
    }

    @Test fun aceptaLoBuenoYLoConserva() {
        val new = bundled.replace("\"brandName\": \"Masderm\"", "\"brandName\": \"Nueva\"")
        assertEquals("Nueva", center(new).name())
        assertEquals("Nueva", ContentCenter(context, "1") { null }.content.value.brand.brandName)
        // Al instalar otra versión se vuelve al contenido que trae.
        assertEquals("Masderm", ContentCenter(context, "2") { null }.content.value.brand.brandName)
    }

    @Test fun rechazaLoRoto() {
        for (c in listOf(center("{}"), center(bundled.replace("#D6595D", "rojo")), center("$bundled ", hash = "00"))) {
            assertEquals("Masderm", c.name())
            assertNull(c.content.value.updatedAtMillis)
        }
    }

    @Test fun unArchivoIlegibleNoSePierde() {
        val file = File(context.filesDir, "prueba.json").apply { writeText("{roto") }
        assertNull(Store(file).data.value.profile)
        assertEquals("{roto", File(context.filesDir, "datos-ilegibles.json").readText())
    }
}
