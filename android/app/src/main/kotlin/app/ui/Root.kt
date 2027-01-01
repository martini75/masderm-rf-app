package com.sharifjano.masdermrf.ui

import android.Manifest
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.MenuBook
import androidx.compose.material.icons.automirrored.outlined.ShowChart
import androidx.compose.material.icons.outlined.CalendarMonth
import androidx.compose.material.icons.outlined.Person
import androidx.compose.material.icons.outlined.WbSunny
import androidx.compose.material3.Icon
import androidx.compose.material3.NavigationBar
import androidx.compose.material3.NavigationBarItem
import androidx.compose.material3.NavigationBarItemDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.focus.focusTarget
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.semantics.testTagsAsResourceId
import androidx.compose.ui.text.font.FontWeight
import androidx.activity.compose.BackHandler
import androidx.lifecycle.compose.LifecycleResumeEffect
import com.sharifjano.masdermrf.Clock
import com.sharifjano.masdermrf.MasdermApp
import kotlinx.coroutines.delay

/** La bienvenida hasta que se completa; después, las pestañas. Por encima, las ventanas abiertas. */
@Composable
fun Root(app: MasdermApp) {
    val data by app.store.data.collectAsState()
    val content by app.content.content.collectAsState()
    var tick by remember { mutableIntStateOf(0) }
    // Al volver a la app y cada medio minuto se recalcula qué hora y qué noche es.
    LifecycleResumeEffect(Unit) { tick++; onPauseOrDispose {} }
    LaunchedEffect(Unit) { while (true) { delay(30_000); tick++ } }
    val moment = remember(tick, data) { Clock.now() }
    val windows = remember { Windows() }

    BrandTheme(content.brand) {
        CompositionLocalProvider(
            LocalApp provides app, LocalContent provides content, LocalData provides data,
            LocalMoment provides moment, LocalWindows provides windows,
        ) {
            // focusTarget: al volver a la app, Android 8 pone el cursor en el primer sitio que lo acepta. Así es el fondo y no un
            // campo de texto, que abriría el teclado. testTagsAsResourceId: las pruebas en el emulador encuentran los botones por su nombre.
            Box(Modifier.fillMaxSize().background(LocalBrand.current.surface).focusTarget().semantics { testTagsAsResourceId = true }) {
                Box(Modifier.fillMaxSize().hiddenWhen(windows.open.isNotEmpty())) { if (data.profile == null) Onboarding() else Tabs() }
                WindowHost(windows)
            }
        }
    }
}

private enum class Tab { TODAY, CALENDAR, PROGRESS, LEARN, PROFILE }

@Composable
private fun Tabs() {
    val brand = LocalBrand.current
    var tab by rememberSaveable { mutableStateOf(Tab.TODAY) }
    val stacks = remember {
        mapOf(
            Tab.TODAY to Nav(Page(brand.config.brandName) { TodayScreen() }),
            Tab.CALENDAR to Nav(Page("Calendario") { CalendarScreen() }),
            Tab.PROGRESS to Nav(Page("Progreso") { ProgressScreen() }),
            Tab.LEARN to Nav(Page("Aprende") { LearnScreen() }),
            Tab.PROFILE to Nav(Page("Perfil") { ProfileScreen() }),
        )
    }
    val saved = rememberSaveableStateHolder()
    BackHandler(enabled = tab != Tab.TODAY) { tab = Tab.TODAY }
    Column(Modifier.fillMaxSize()) {
        Box(Modifier.weight(1f)) { saved.SaveableStateProvider(tab.name) { NavHost(stacks.getValue(tab)) } }
        NavigationBar(containerColor = brand.surface) {
            for (t in Tab.entries) {
                val (name, icon) = when (t) {
                    Tab.TODAY -> "Hoy" to Icons.Outlined.WbSunny
                    Tab.CALENDAR -> "Calendario" to Icons.Outlined.CalendarMonth
                    Tab.PROGRESS -> "Progreso" to Icons.AutoMirrored.Outlined.ShowChart
                    Tab.LEARN -> "Aprende" to Icons.AutoMirrored.Outlined.MenuBook
                    Tab.PROFILE -> "Perfil" to Icons.Outlined.Person
                }
                NavigationBarItem(
                    tab == t,
                    // Tocar otra vez la pestaña en la que se está vuelve a su principio.
                    { if (tab == t) stacks.getValue(t).run { while (pages.size > 1) pop() } else tab = t },
                    { Icon(icon, null) },
                    Modifier.testTag("tab.${t.name.lowercase()}"),
                    label = { Txt(name, Type.caption2, color = if (tab == t) brand.coral else brand.gray, weight = FontWeight.Medium, maxLines = 1) },
                    colors = NavigationBarItemDefaults.colors(
                        selectedIconColor = brand.coral, unselectedIconColor = brand.gray, indicatorColor = brand.coral.copy(alpha = 0.1f)),
                )
            }
        }
    }
}

// Avisos

/** Pide permiso para avisar si aún no lo hay y dice si se puede. Si ya se negó, Android no vuelve a preguntar. */
@Composable
fun rememberAskNotifications(): (onResult: (Boolean) -> Unit) -> Unit {
    val app = LocalApp.current
    var pending by remember { mutableStateOf<((Boolean) -> Unit)?>(null) }
    val launcher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
        pending?.invoke(app.alarms.allowed)
        pending = null
    }
    return { onResult ->
        if (app.alarms.allowed || Build.VERSION.SDK_INT < 33) {
            onResult(app.alarms.allowed)
        } else {
            pending = onResult
            launcher.launch(Manifest.permission.POST_NOTIFICATIONS)
        }
    }
}

fun Context.openNotificationSettings() =
    startActivity(Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS).putExtra(Settings.EXTRA_APP_PACKAGE, packageName))

/** La ficha de la app en los ajustes del teléfono. */
fun Context.openAppSettings() {
    runCatching { startActivity(Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.fromParts("package", packageName, null))) }
}

/** La lista de «Inicio automático» de Xiaomi. No es pública: si cambia de sitio, se abre la ficha de la app, que también lo tiene. */
fun Context.openAutostart() {
    val list = Intent().setClassName("com.miui.securitycenter", "com.miui.permcenter.autostart.AutoStartManagementActivity")
    runCatching { startActivity(list) }.onFailure { openAppSettings() }
}

/** Abre una dirección o el correo. Si el teléfono no tiene con qué abrirla, no pasa nada. */
fun Context.openLink(url: String) {
    runCatching { startActivity(Intent(if (url.startsWith("mailto:")) Intent.ACTION_SENDTO else Intent.ACTION_VIEW, Uri.parse(url))) }
}
