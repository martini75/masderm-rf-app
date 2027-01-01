package com.sharifjano.masdermrf.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.selection.selectable
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.outlined.RadioButtonUnchecked
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.sharifjano.masdermrf.Clock
import com.sharifjano.masdermrf.kit.LocalDay
import com.sharifjano.masdermrf.kit.PlanClosing
import com.sharifjano.masdermrf.kit.PlanProgress
import com.sharifjano.masdermrf.kit.PlanTemplate
import com.sharifjano.masdermrf.kit.PlanTemplateID

private fun weeksText(n: Int) = if (n == 1) "1 semana" else "$n semanas"

fun Windows.planCompleted() = sheet("Tu plan") { close -> PlanCompleted(close) }
private fun Windows.nextStep() = sheet("Siguiente paso") { close -> NextStep(close) }

/** «Tu plan» en Hoy cuando el plan ha acabado: completado, con sesiones sin hacer o en pausa. */
@Composable
fun PlanClosingCard(closing: PlanClosing, progress: PlanProgress) {
    val store = LocalApp.current.store
    val windows = LocalWindows.current
    val pauseEnd = LocalData.current.current?.pauseEnd(LocalMoment.current.tonight)
    val count = "${PlanTemplate.of(progress.templateID).name}: ${progress.done} de ${progress.target} hechas."
    val title = when {
        pauseEnd != null -> "En pausa hasta el ${pauseEnd.dayMonthText}"
        closing is PlanClosing.Unfinished -> if (closing.sessions == 1) "Te falta 1 sesión" else "Te faltan ${closing.sessions} sesiones"
        else -> "¡Plan completado!"
    }
    val weeks = (closing as? PlanClosing.Unfinished)?.weeks
    val detail = when {
        pauseEnd != null -> "Puedes volver antes si quieres."
        closing == PlanClosing.Completed -> count
        weeks != null -> "$count Con ${weeksText(weeks)} más puedes completarlo."
        else -> "$count Han acabado sus semanas, pero puedes empezarlo otra vez."
    }
    Card(spacing = 14.dp) {
        Row(
            Modifier.semantics(mergeDescendants = true) {}.testTag("today.closing"),
            Arrangement.spacedBy(16.dp), Alignment.CenterVertically,
        ) {
            PlanRing(progress, 76.dp)
            Column(Modifier.weight(1f), Arrangement.spacedBy(4.dp)) {
                Txt(title, Type.headline)
                Gray(detail)
            }
        }
        when {
            pauseEnd != null -> SecondaryButton("Volver ahora", "closing.resume") { windows.nextStep() }
            closing == PlanClosing.Completed -> {
                PrimaryButton("Elegir el siguiente paso", "closing.next") { windows.nextStep() }
                SecondaryButton("Ver mi resultado", "closing.result") { windows.planCompleted() }
            }
            else -> {
                PrimaryButton(if (weeks != null) "Seguir ${weeksText(weeks)} más" else "Empezar de nuevo", "closing.continue") {
                    store.update { it.startPlan(progress.templateID, null, Clock.now()) }
                }
                SecondaryButton("Elegir otro paso", "closing.next") { windows.nextStep() }
            }
        }
    }
}

/** Pantalla de plan completado. Desde aquí se elige el siguiente paso. */
@Composable
private fun PlanCompleted(close: () -> Unit) {
    val data = LocalData.current
    val at = LocalMoment.current
    val nav = LocalNav.current
    val windows = LocalWindows.current
    // Se fija al abrir: al elegir otro plan, la pantalla no cambia mientras se cierra.
    val storedPlans = remember { data.storedPlans }
    val fixed = data.copy(storedPlans = storedPlans)
    val journey = fixed.skinJourney(at) ?: return
    val progress = PlanProgress.of(journey.template.id, fixed.plans)
    Scroll {
        Column(Modifier.fillMaxWidth(), Arrangement.spacedBy(14.dp), Alignment.CenterHorizontally) {
            Box(Modifier.size(132.dp), Alignment.Center) {
                CoralRing(1f, Modifier.size(118.dp))
                RingCheck(44.dp)
            }
            Txt("¡Plan completado!", Type.large, Modifier.testTag("closing.completed"), align = TextAlign.Center)
            Gray("${journey.template.name} · ${progress.done} de ${progress.target} sesiones")
        }
        if (journey.template.skinReviewWeeks.isNotEmpty()) {
            SectionTitle("Antes y ahora")
            if (journey.needsFinalRecord) {
                Gray(
                    if (journey.baseline == null) "Valora cómo ves hoy tu piel. Te servirá de punto de partida."
                    else "Valora cómo ves hoy tu piel y compárala con la de antes.",
                )
                SecondaryButton("Valorar mi piel", "closing.skin") {
                    windows.sheet("Tu piel", "Ahora no") { done -> SkinCheckForm(journey, done) }
                }
            } else {
                SkinComparison(journey, showsText = false)
            }
        }
        PrimaryButton("Elegir el siguiente paso", "closing.next") { nav.push("Siguiente paso") { NextStep(close) } }
    }
}

private enum class Choice { RECOMMENDED, OTHER, PAUSE }

/** Qué hacer al acabar un plan: el que se recomienda, otro objetivo o una pausa. */
@Composable
private fun NextStep(close: () -> Unit) {
    val app = LocalApp.current
    val data = LocalData.current
    val nav = LocalNav.current
    val tomorrow = LocalDay(LocalMoment.current.date) + 1
    val ask = rememberAskNotifications()
    val plans = remember { data.plans }
    var choice by remember { mutableStateOf(Choice.RECOMMENDED) }
    var pauseEnd by remember { mutableStateOf(tomorrow + 13) }

    val current = PlanTemplate.of(plans.firstOrNull()?.templateID ?: PlanTemplateID.OFFICIAL)
    val recommended = PlanTemplate.of(current.nextStep(data.profile?.goals?.firstOrNull()?.suggestedTemplate))
    val title = if (recommended.id == current.id) "Seguir con ${recommended.name}" else recommended.name
    val weeks = PlanProgress.of(recommended.id, plans).remainingWeeks ?: recommended.defaultWeeks
    val routine = if (recommended.id == PlanTemplateID.COOL_ONLY) "4 minutos de COOL al día" else "${recommended.sessionsPerWeek} sesiones por semana"

    Scroll {
        Txt("¿Qué quieres hacer ahora?", Type.large)
        Option(choice == Choice.RECOMMENDED, title, "$routine durante ${weeksText(weeks)}.", "next.recommended", "Recomendado") { choice = Choice.RECOMMENDED }
        Option(choice == Choice.OTHER, "Trabajar otro objetivo", "Antiarrugas, Firmeza, Óvalo facial, Contorno de ojos…", "next.other") { choice = Choice.OTHER }
        Option(
            choice == Choice.PAUSE, "Hacer una pausa",
            "Masderm contempla una pausa opcional cada 3 meses, en vacaciones. Tú eliges cuándo volver.", "next.pause",
        ) { choice = Choice.PAUSE }
        if (choice == Choice.PAUSE) {
            DateRow("Volver el", pauseEnd, from = tomorrow, tag = "next.date") { pauseEnd = it }
            Gray("Si permites los avisos, te lo recordaremos ese día.", footnote = true)
        }
        PrimaryButton(
            when (choice) {
                Choice.RECOMMENDED -> if (recommended.id == current.id) title else "Empezar ${recommended.name}"
                Choice.OTHER -> "Ver los planes"
                Choice.PAUSE -> "Hacer la pausa"
            },
            "next.confirm",
        ) {
            when (choice) {
                Choice.RECOMMENDED -> {
                    app.store.update { it.startPlan(recommended.id, null, Clock.now()) }
                    close()
                }
                Choice.OTHER -> nav.push("Planes") { PlanPicker(close) }
                Choice.PAUSE -> {
                    app.store.update { it.pausedUntil(pauseEnd) }
                    ask { close() }
                }
            }
        }
        SecondaryButton("Decidirlo más tarde", "next.later") { close() }
        Gray("Si lo dejas para más tarde, te esperará en la pantalla Hoy.", footnote = true)
    }
}

/** Opción grande que se marca al tocarla. */
@Composable
fun Option(selected: Boolean, title: String, detail: String, tag: String, badge: String? = null, onClick: () -> Unit) {
    val brand = LocalBrand.current
    Row(
        Modifier.fillMaxWidth().background(if (selected) brand.coral.copy(alpha = 0.08f) else brand.muted)
            .selectable(selected, role = Role.RadioButton, onClick = onClick).testTag(tag).padding(16.dp),
        Arrangement.spacedBy(12.dp),
    ) {
        Column(Modifier.weight(1f), Arrangement.spacedBy(5.dp)) {
            FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(4.dp), itemVerticalAlignment = Alignment.CenterVertically) {
                Txt(title, Type.headline)
                if (badge != null) BrandTag(badge)
            }
            Gray(detail)
        }
        Icon(if (selected) Icons.Filled.CheckCircle else Icons.Outlined.RadioButtonUnchecked, null, tint = brand.coral)
    }
}
