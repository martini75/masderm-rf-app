package com.sharifjano.masdermrf.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.sharifjano.masdermrf.Clock
import com.sharifjano.masdermrf.kit.LaterReminder
import com.sharifjano.masdermrf.kit.LaterTonight
import com.sharifjano.masdermrf.kit.LocalDay
import com.sharifjano.masdermrf.kit.PlanEngine
import com.sharifjano.masdermrf.kit.PostponeUndo
import com.sharifjano.masdermrf.kit.ScheduledSession

fun Windows.postpone(session: ScheduledSession) = sheet("Posponer", "Cancelar") { close -> PostponeForm(session, close) }

/** Más tarde esta noche, a la noche siguiente, al próximo día que toca o a la noche que se elija. */
@Composable
private fun PostponeForm(session: ScheduledSession, close: () -> Unit) {
    val app = LocalApp.current
    val data = LocalData.current
    val at = LocalMoment.current
    val nav = LocalNav.current
    val context = LocalContext.current
    val ask = rememberAskNotifications()
    // Se fija al abrir: así no cambia mientras se cierra.
    val plan = remember { data.plan } ?: return
    val nights = remember { PlanEngine.postponeNights(session.day, plan, data.eligibility) }
    val nextNight = remember { PlanEngine.nextNightAfterSkipping(session.day, plan, data.eligibility) }
    val following = session.day + 1
    val suggested = remember { LaterTonight.suggestion(at.instant, at.zone).atZone(at.zone) }
    var hour by remember { mutableStateOf(suggested.hour) }
    var minute by remember { mutableStateOf(suggested.minute) }
    var denied by remember { mutableStateOf(false) }
    val move = { night: LocalDay ->
        app.store.update { it.postpone(session.day, night, Clock.now()) }
        close()
    }

    Scroll(24.dp) {
        if (session.day == at.tonight) {
            val chosen = LaterTonight.at(hour, minute, at.instant, at.zone)
            val cutoff = "0${LocalDay.NIGHT_CUTOFF_HOUR}:00"
            FormSection(
                "Más tarde hoy",
                if (chosen == null) "Elige una hora que no haya pasado, hasta las $cutoff."
                else "Hasta las $cutoff cuenta como esta noche. El plan no cambia.",
            ) {
                TimeRow("Hora", hour, minute, "postpone.time") { h, m -> hour = h; minute = m }
                if (denied && !app.alarms.allowed) {
                    Txt(
                        "No podemos avisarte: las notificaciones de la app están desactivadas. Puedes hacer la sesión más tarde igualmente.",
                        Type.footnote, color = LocalBrand.current.coralDeep,
                    )
                    LinkButton("Abrir los ajustes") { context.openNotificationSettings() }
                } else {
                    LinkButton("Avisarme a esa hora", "postpone.later", enabled = chosen != null) {
                        ask { allowed ->
                            val now = Clock.now()
                            val fire = LaterTonight.at(hour, minute, now.instant, now.zone)
                            if (!allowed) denied = true else if (fire != null) {
                                app.store.update { it.copy(later = LaterReminder(session.day, fire.toEpochMilli())) }
                                close()
                            }
                        }
                    }
                }
            }
        }
        if (session.recipe.isFullSession) {
            FormSection("Otro día", "Las sesiones completas van en noches alternas. Si otra queda pegada a esta, también se mueve.") {
                DayRow(
                    if (session.day == LocalDay(at.date)) "A mañana" else "A la noche siguiente",
                    following.takeIf { it in nights }, "postpone.tomorrow", move,
                )
                Line()
                DayRow("Al próximo día que toca", nextNight, "postpone.next", move)
                Line()
                LinkButton("Elegir otro día", "postpone.pick", enabled = nights.isNotEmpty()) {
                    nav.push("Elegir otro día") { NightPicker(session.day, nights, move) }
                }
            }
        }
    }
}

@Composable
private fun DayRow(title: String, night: LocalDay?, tag: String, move: (LocalDay) -> Unit) {
    val brand = LocalBrand.current
    Column(
        Modifier.fillMaxWidth().clickable(night != null, role = Role.Button) { night?.let(move) }.testTag(tag)
            .heightIn(min = 52.dp).padding(vertical = 8.dp),
    ) {
        Txt(title, Type.body, color = if (night != null) brand.coral else brand.gray)
        Gray(night?.longText?.capitalized ?: "No cabe en el plan", footnote = true)
    }
}

/** Las próximas semanas enteras: solo se pueden tocar las noches que respetan el descanso. */
@Composable
private fun NightPicker(from: LocalDay, nights: List<LocalDay>, choose: (LocalDay) -> Unit) {
    val brand = LocalBrand.current
    val monday = from + (1 - from.isoWeekday)
    val last = nights.lastOrNull() ?: from
    val weeks = (monday.daysTo(last) + 7) / 7
    Scroll(16.dp) {
        Gray("Toca la noche que prefieras. Las que están en gris no dejan una noche de descanso o son anteriores a esta sesión.")
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            WeekdayHeader()
            for (week in 0 until weeks) Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                for (i in 0..6) {
                    val day = monday + (week * 7 + i)
                    val enabled = day in nights
                    val color = if (enabled) Color.White else brand.gray.copy(alpha = 0.6f)
                    Box(
                        Modifier.weight(1f).background(if (enabled) brand.coral else Color.Transparent)
                            .clickable(enabled, role = Role.Button) { choose(day) }
                            .testTag(if (enabled) "postpone.night" else "postpone.unavailable")
                            .semantics { contentDescription = day.longText }.heightIn(min = 48.dp),
                        Alignment.Center,
                    ) {
                        Column(horizontalAlignment = Alignment.CenterHorizontally) {
                            Txt("${day.date.dayOfMonth}", Type.callout, color = color, weight = if (enabled) FontWeight.SemiBold else null)
                            if (day.date.dayOfMonth == 1 || day == monday) Txt(day.monthShort, Type.caption2, color = color)
                        }
                    }
                }
            }
        }
    }
}

@Composable
fun WeekdayHeader() = Row(Modifier.fillMaxWidth()) {
    for (letter in listOf("L", "M", "X", "J", "V", "S", "D")) {
        Txt(letter, Type.caption, Modifier.weight(1f), LocalBrand.current.gray, align = TextAlign.Center)
    }
}

/** Confirma a qué noche se ha movido la sesión y permite deshacerlo. */
@Composable
fun PostponedNotice(undo: PostponeUndo) {
    val store = LocalApp.current.store
    Column {
        Txt("La sesión del ${undo.day.longText} pasa al ${undo.target.longText}.", Type.callout)
        if (undo.losesSession) Gray("La última sesión del plan ya no cabe antes de que termine.", footnote = true)
        LinkButton("Deshacer", "postpone.undo") { store.update { it.undoPostpone(Clock.now()) } }
    }
}
