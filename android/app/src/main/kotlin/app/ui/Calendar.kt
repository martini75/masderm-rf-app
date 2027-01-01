package com.sharifjano.masdermrf.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowLeft
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowRight
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.sharifjano.masdermrf.Clock
import com.sharifjano.masdermrf.kit.LocalDay
import com.sharifjano.masdermrf.kit.Plan
import com.sharifjano.masdermrf.kit.PlanTemplate
import com.sharifjano.masdermrf.kit.PlanTemplateID
import com.sharifjano.masdermrf.kit.ScheduledSession
import com.sharifjano.masdermrf.kit.SessionStatus

/** Vista mensual con código de color por tipo de día, racha y cumplimiento sin culpabilizar. */
@Composable
fun CalendarScreen() {
    val store = LocalApp.current.store
    val data = LocalData.current
    val at = LocalMoment.current
    val nav = LocalNav.current
    val windows = LocalWindows.current
    var monthOffset by rememberSaveable { mutableStateOf(0) }
    var selected by rememberSaveable { mutableStateOf<Int?>(null) }
    val plan = data.plan

    Scroll(20.dp) {
        if (plan != null) {
            val template = PlanTemplate.of(plan.templateID)
            Row(verticalAlignment = Alignment.CenterVertically) {
                SectionTitle(template.name, Modifier.weight(1f))
                LinkButton("Ver plan", "calendar.plan") { nav.push(template.name) { PlanDetail(template, data.weekdays) } }
            }
            Stats(plan, at.tonight)
        }

        val month = at.date.withDayOfMonth(1).plusMonths(monthOffset.toLong())
        val first = LocalDay(month)
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.SpaceBetween, modifier = Modifier.fillMaxWidth()) {
            IconButton({ monthOffset-- }) { Icon(Icons.AutoMirrored.Outlined.KeyboardArrowLeft, "Mes anterior") }
            Txt(first.monthYear, Type.headline)
            IconButton({ monthOffset++ }, Modifier.testTag("calendar.nextMonth")) { Icon(Icons.AutoMirrored.Outlined.KeyboardArrowRight, "Mes siguiente") }
        }
        Column(verticalArrangement = Arrangement.spacedBy(4.dp)) {
            WeekdayHeader()
            val monday = first - (first.isoWeekday - 1)
            val days = month.lengthOfMonth()
            val weeks = (first.isoWeekday - 1 + days + 6) / 7
            for (week in 0 until weeks) Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                for (i in 0..6) {
                    val day = monday + (week * 7 + i)
                    if (day in first..first + (days - 1)) DayCell(day, plan?.session(day), at.tonight, Modifier.weight(1f)) { selected = day.ordinal }
                    else Spacer(Modifier.weight(1f))
                }
            }
        }
        DayKindLegend()
        selected?.let { if (plan != null) DayDetail(LocalDay(it), plan) }
        data.current?.availableUndo(at.tonight)?.let { Card { PostponedNotice(it) } }
        if (plan != null && plan.templateID != PlanTemplateID.COOL_ONLY) {
            SectionTitle("Días de tratamiento")
            SessionDaysPicker(data.weekdays) { days -> store.update { it.changeDays(days, Clock.now()) } }
        }
        SecondaryButton("Cambiar de plan", "calendar.changePlan") { windows.sheet("Planes") { close -> PlanPicker(close) } }
    }
}

@Composable
private fun Stats(plan: Plan, today: LocalDay) {
    // El cumplimiento empieza el día 1: lo que hubiera antes de empezar el plan no es un fallo.
    val first = plan.startedOn ?: today
    // Una sesión pospuesta no cuenta como fallo: cuenta la noche a la que se ha movido.
    val full = plan.sessions.filter { it.recipe.isFullSession && it.day < today && it.status != SessionStatus.SKIPPED }
    val past = full.filter { it.day >= first }
    val percent = if (past.isEmpty()) 100 else past.count { it.isDone } * 100 / past.size
    StatRow {
        StatBox("${full.takeLastWhile { it.isDone }.size}", "racha de sesiones")
        StatBox("$percent %", "del plan cumplido")
    }
}

@Composable
private fun DayCell(day: LocalDay, s: ScheduledSession?, today: LocalDay, modifier: Modifier, onClick: () -> Unit) {
    val brand = LocalBrand.current
    val full = s?.recipe?.isFullSession == true
    val (back, front) = when (s?.status) {
        null -> Color.Transparent to brand.ink
        SessionStatus.DONE -> brand.ink to Color.White
        SessionStatus.SKIPPED -> brand.gray.copy(alpha = 0.3f) to brand.ink
        SessionStatus.PLANNED -> if (full) brand.coral to Color.White else brand.coralSoft.copy(alpha = 0.35f) to brand.ink
    }
    Box(
        modifier.background(back).then(if (day == today) Modifier.border(1.5.dp, brand.ink) else Modifier)
            .clickable(role = Role.Button, onClick = onClick).testTag(if (day > today && s?.isPendingFull == true) "calendar.session" else "calendar.day")
            .semantics { contentDescription = "${day.longText}: ${s?.recipe?.name ?: "descanso"}" }.heightIn(min = 42.dp),
        Alignment.Center,
    ) { Txt("${day.date.dayOfMonth}", Type.callout, color = front, weight = if (day == today) FontWeight.Bold else null) }
}

@Composable
private fun DayDetail(day: LocalDay, plan: Plan) {
    val data = LocalData.current
    val today = LocalMoment.current.tonight
    val windows = LocalWindows.current
    val s = plan.session(day)
    Card(Modifier.testTag("calendar.detail"), 8.dp) {
        Txt(day.longText.capitalized, Type.headline)
        if (s == null) Txt("Descanso", Type.callout) else {
            Txt(s.recipe.name, Type.body, weight = FontWeight.SemiBold)
            Gray(s.recipe.functionsSummary)
            if (s.status == SessionStatus.SKIPPED) Gray("Aplazada", footnote = true)
            if (s.isPlanned) {
                if (day == today) LaterNotice()
                if ((day == today || (day > today && s.recipe.isFullSession)) && data.openSession?.planDay != day) {
                    SecondaryButton("Posponer", "calendar.postpone") { windows.postpone(s) }
                }
                if (day < today && s.recipe.isFullSession) CatchUp(s)
            }
        }
    }
}

/** Recuperar una sesión que se quedó sin hacer, si las reglas del manual lo permiten esta noche. */
@Composable
private fun CatchUp(s: ScheduledSession) {
    val data = LocalData.current
    val windows = LocalWindows.current
    if (data.openSession?.planDay == s.day) {
        Gray("La tienes a medias. Puedes retomarla o registrarla en la pestaña Hoy.", footnote = true)
        return
    }
    val rule = data.violation(s.recipe, LocalMoment.current)
    if (rule != null) Gray("Ahora no puedes recuperarla. ${rule.description}", footnote = true)
    else PrimaryButton("Hacer esta sesión ahora", "calendar.do") { windows.play(Playable(s)) }
    SecondaryButton("Ya la hice", "calendar.log") { windows.logPast(s) }
}
