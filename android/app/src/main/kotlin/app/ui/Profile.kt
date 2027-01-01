package com.sharifjano.masdermrf.ui

import androidx.compose.material3.AlertDialog
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import com.sharifjano.masdermrf.BuildConfig
import com.sharifjano.masdermrf.Clock
import com.sharifjano.masdermrf.kit.DeviceSpec
import com.sharifjano.masdermrf.kit.LocalDay
import com.sharifjano.masdermrf.kit.UserProfile
import kotlinx.coroutines.launch
import android.os.Build
import java.time.Instant

@Composable
fun ProfileScreen() {
    val app = LocalApp.current
    val data = LocalData.current
    val at = LocalMoment.current
    val brand = LocalBrand.current
    val content = LocalContent.current
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val profile = data.profile ?: return
    var confirmDelete by remember { mutableStateOf(false) }

    Scroll(28.dp) {
        FormSection("Tú") {
            ValueRow("Nombre", profile.name)
            Line()
            ValueRow("Objetivos", profile.goals.joinToString { it.title })
            Line()
            ValueRow("Hora habitual", clockText(profile.reminderHour, profile.reminderMinute))
            if (profile.needsContraindicationRecheck(at.tonight)) {
                Txt("Han pasado 6 meses: revisa el cuestionario de seguridad.", Type.callout, color = brand.coralDeep)
            }
        }
        Reminders(profile)
        FormSection("Tu aparato") {
            ValueRow("Modelo", DeviceSpec.MODEL)
            Line()
            DateRow("Fecha de compra", data.device.purchaseDate, to = LocalDay(at.date)) { day ->
                app.store.update { it.copy(device = it.device.copy(purchaseDate = day)) }
            }
            Line()
            InputField(data.device.serialNumber, "Número de serie (opcional)", "profile.serial") { text ->
                app.store.update { it.copy(device = it.device.copy(serialNumber = text)) }
            }
            LinkButton("He cargado el aparato") { app.store.update { it.charged(Clock.now()) } }
        }
        FormSection("Ayuda") {
            LinkButton("Escribir a ${brand.config.supportEmail}") { context.openLink("mailto:${brand.config.supportEmail}") }
            Line()
            LinkButton("Tienda ${brand.config.brandName}") { context.openLink(brand.config.shopURL) }
        }
        FormSection("Versión", "El manual, los productos y la marca se actualizan solos. Las mejoras de la app llegan instalando una versión nueva encima.") {
            ValueRow("Versión", "${BuildConfig.VERSION_NAME} (${BuildConfig.VERSION_CODE}) para Android")
            Line()
            ValueRow("Contenido", content.updatedAtMillis?.let {
                val moment = Instant.ofEpochMilli(it)
                "Actualizado el ${LocalDay.of(moment, at.zone).dateText}, ${moment.timeText(at.zone)}"
            } ?: "El de la instalación")
            Line()
            val checking by app.content.isChecking.collectAsState()
            LinkButton(if (checking) "Buscando…" else "Buscar contenido nuevo", enabled = !checking) { scope.launch { app.content.checkNow() } }
        }
        FormSection("Privacidad") {
            Txt("Tus datos se quedan en tu teléfono. Sin analítica de terceros.", Type.callout)
            LinkButton("Borrar todos mis datos", "profile.delete") { confirmDelete = true }
        }
        LegalNotice()
    }
    if (confirmDelete) {
        AlertDialog(
            { confirmDelete = false },
            title = { Txt("¿Borrar todos tus datos?", Type.title2) },
            text = { Gray("Se borran el plan, las sesiones y las valoraciones. No se puede deshacer.") },
            confirmButton = { TextButton({ confirmDelete = false; app.deleteEverything() }) { Txt("Borrar todo", color = brand.coralDeep) } },
            dismissButton = { TextButton({ confirmDelete = false }) { Txt("Cancelar", color = brand.coral) } },
        )
    }
}

/** Activar los recordatorios y elegir la hora. */
@Composable
private fun Reminders(profile: UserProfile) {
    val app = LocalApp.current
    val context = LocalContext.current
    val ask = rememberAskNotifications()
    var denied by remember { mutableStateOf(false) }
    var testing by remember { mutableStateOf(false) }
    // También si se han quitado los avisos desde los ajustes del teléfono.
    val blocked = (denied || profile.remindersEnabled) && !app.alarms.allowed
    fun set(change: (UserProfile) -> UserProfile) = app.store.update { d -> d.copy(profile = d.profile?.let(change)) }

    FormSection(
        "Recordatorios",
        "Te avisamos solo los días que toca sesión según tu plan. Durante la sesión, la cuenta atrás se ve en la pantalla bloqueada " +
            "y te avisamos a los 2 minutos y cuando toca pulsar el botón.",
    ) {
        ToggleRow("Recordarme las sesiones", profile.remindersEnabled, "profile.reminders") { on ->
            if (!on) {
                // Al desactivarlos se quita también el aviso de «Más tarde hoy».
                set { it.copy(remindersEnabled = false) }
                app.store.update { it.copy(later = null) }
            } else ask { allowed ->
                denied = !allowed
                if (allowed) set { it.copy(remindersEnabled = true) }
            }
        }
        if (profile.remindersEnabled) {
            Line()
            TimeRow("Hora", profile.reminderHour, profile.reminderMinute, "profile.time") { h, m -> set { it.copy(reminderHour = h, reminderMinute = m) } }
        }
        if (blocked) {
            Txt("Las notificaciones están desactivadas para la app.", Type.callout, color = LocalBrand.current.coralDeep)
            LinkButton("Abrir Ajustes") { context.openNotificationSettings() }
        }
        if (profile.remindersEnabled && !blocked) {
            Line()
            LinkButton("Probar los avisos", "profile.test") { app.alarms.test(); testing = true }
            if (testing) Txt("Cierra la app y bloquea el teléfono. En un minuto te llegará un aviso.", Type.callout)
        }
    }
    if (isXiaomi && profile.remindersEnabled) XiaomiHelp()
}

/** Xiaomi, Redmi y POCO cierran las apps para ahorrar batería y con ellas los avisos. Solo se puede cambiar a mano. */
private val isXiaomi get() = Build.MANUFACTURER.equals("Xiaomi", ignoreCase = true)

@Composable
private fun XiaomiHelp() {
    val context = LocalContext.current
    FormSection("En tu Xiaomi, Redmi o POCO", "Son dos ajustes del teléfono y se hacen una sola vez. Después, usa «Probar los avisos».") {
        Txt("Para ahorrar batería, tu teléfono puede cortar los avisos. Para que te lleguen siempre:", Type.callout)
        LinkButton("1. Permitir el inicio automático", "profile.autostart") { context.openAutostart() }
        Txt("Busca Masderm RF en la lista y actívala.", Type.callout)
        Line()
        LinkButton("2. Quitar el límite de batería", "profile.battery") { context.openAppSettings() }
        Txt("En «Ahorro de batería», elige «Sin restricciones».", Type.callout)
    }
}
