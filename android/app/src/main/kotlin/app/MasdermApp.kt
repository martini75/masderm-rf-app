package com.sharifjano.masdermrf

import android.app.Application
import android.graphics.Color
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.SystemBarStyle
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.lifecycle.lifecycleScope
import com.sharifjano.masdermrf.kit.AppData
import com.sharifjano.masdermrf.ui.Root
import kotlinx.coroutines.launch
import android.app.Activity
import android.content.pm.ActivityInfo
import java.io.File

class MasdermApp : Application() {
    lateinit var store: Store
        private set
    lateinit var alarms: Alarms
        private set
    lateinit var content: ContentCenter
        private set

    /** La app está delante. */
    @Volatile var visible = false

    /** Hay una sesión en pantalla: no se puede cerrar sola aunque cambie la noche. */
    @Volatile var playing = false

    override fun onCreate() {
        super.onCreate()
        content = ContentCenter(this)
        alarms = Alarms(this)
        store = Store(File(filesDir, "datos.json"))
        var last: AppData = store.data.value
        store.onChange = { data ->
            // Guardar cada paso de la sesión no toca los recordatorios.
            if (data.copy(openSession = null) == last.copy(openSession = null)) alarms.syncSession(data) else alarms.sync(data)
            if (data.openSession == null) alarms.hideLive()
            last = data
        }
        alarms.sync(last)
    }

    fun deleteEverything() {
        store.update { AppData() }
        alarms.hideReminder()
        alarms.hideAlert()
    }
}

/** El teléfono, siempre en vertical; la tablet, como la tenga cada uno. */
fun Activity.restOrientation() {
    requestedOrientation =
        if (resources.configuration.smallestScreenWidthDp >= 600) ActivityInfo.SCREEN_ORIENTATION_FULL_USER else ActivityInfo.SCREEN_ORIENTATION_PORTRAIT
}

class MainActivity : ComponentActivity() {
    private val app get() = application as MasdermApp

    override fun onCreate(savedInstanceState: Bundle?) {
        // Siempre en claro: la paleta de Masderm es fondo blanco y texto negro.
        enableEdgeToEdge(
            SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT),
            SystemBarStyle.light(Color.TRANSPARENT, Color.TRANSPARENT),
        )
        super.onCreate(savedInstanceState)
        restOrientation()
        setContent { Root(app) }
    }

    override fun onStart() {
        super.onStart()
        app.visible = true
        app.alarms.hideAlert()
        if (!app.playing) {
            app.alarms.hideLive()
            app.store.update { it.closeExpired(Clock.now()) }
        }
        app.alarms.sync(app.store.data.value)
        lifecycleScope.launch { app.content.checkIfDue() }
    }

    override fun onStop() {
        app.visible = false
        super.onStop()
    }
}
