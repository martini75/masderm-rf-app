package com.sharifjano.masdermrf.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.DateRange
import androidx.compose.material.icons.outlined.Info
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
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.onClick
import androidx.compose.ui.semantics.role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import com.sharifjano.masdermrf.Clock
import com.sharifjano.masdermrf.kit.Plan
import com.sharifjano.masdermrf.kit.PlanDay
import com.sharifjano.masdermrf.kit.PlanProgress
import com.sharifjano.masdermrf.kit.PlanTemplate
import com.sharifjano.masdermrf.kit.PlanTemplateID
import com.sharifjano.masdermrf.kit.SessionRecipe
import com.sharifjano.masdermrf.kit.SessionWeekdays
import com.sharifjano.masdermrf.kit.spanishList

private val weekdayNames = listOf("Lunes", "Martes", "Miércoles", "Jueves", "Viernes", "Sábado", "Domingo")

/** «lunes, miércoles y viernes». */
private fun daysText(days: Set<Int>) = spanishList(days.sorted().map { weekdayNames[it - 1].lowercase() })

private fun SessionRecipe.plusText() = blocks.joinToString(" + ") { it.function.displayName }

/** Solo ofrece combinaciones de 3 días sin dos seguidos, así las sesiones siempre van en noches alternas. */
@Composable
fun SessionDaysPicker(days: Set<Int>, onChange: (Set<Int>) -> Unit) = Column {
    Dropdown(SessionWeekdays.allValid, days, "plan.sessionDays", { daysText(it).capitalized }, onChange)
    Gray("Tres noches a la semana, nunca dos seguidas. El resto de días, COOL o descanso.", footnote = true)
}

val PlanProgress.statusText: String
    get() = when (status) {
        PlanProgress.Status.NOT_STARTED -> "Sin empezar"
        PlanProgress.Status.ACTIVE -> if (completedRounds > 0) "En curso, ${completedRounds + 1}.ª vez" else "En curso"
        PlanProgress.Status.PAUSED -> "En pausa"
        PlanProgress.Status.COMPLETED -> "Completado"
    }

/** Anillo de un plan: se llena con cada sesión hecha y se cierra al completarlo. */
@Composable
fun PlanRing(progress: PlanProgress, size: Dp) {
    val brand = LocalBrand.current
    Box(
        Modifier.size(size).clearAndSetSemantics {
            contentDescription = "${progress.statusText}, ${progress.done} de ${progress.target} sesiones"
        },
        Alignment.Center,
    ) {
        CoralRing(progress.fraction, Modifier.size(size), width = 6.dp, track = brand.coralSoft.copy(alpha = 0.3f))
        if (progress.status == PlanProgress.Status.COMPLETED) RingCheck(size * 0.36f)
        else if (progress.done > 0) Txt("${progress.done}", Type.callout, weight = FontWeight.SemiBold)
    }
}

/** Un anillo por plan, para ver de un vistazo cuáles se están completando y cuáles no. */
@Composable
fun PlanRingsGrid(plans: List<Plan>, sessionDays: Set<Int>) {
    val nav = LocalNav.current
    val brand = LocalBrand.current
    Column(verticalArrangement = Arrangement.spacedBy(18.dp)) {
        for (row in PlanTemplate.all.chunked(4)) Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
            for (template in row) {
                val progress = PlanProgress.of(template.id, plans)
                val open = { nav.push(template.name) { PlanDetail(template, sessionDays) } }
                Column(
                    Modifier.weight(1f).clickable(onClick = open).testTag("plan.ring.${template.id.name.lowercase()}").clearAndSetSemantics {
                        contentDescription = "${template.name}: ${progress.statusText}, ${progress.done} de ${progress.target} sesiones"
                        role = Role.Button
                        onClick { open(); true }
                    },
                    Arrangement.spacedBy(5.dp), Alignment.CenterHorizontally,
                ) {
                    PlanRing(progress, 62.dp)
                    Txt(template.name, Type.caption, weight = if (progress.isCurrent) FontWeight.SemiBold else null, align = TextAlign.Center)
                    Txt(
                        progress.statusText, Type.caption2, align = TextAlign.Center,
                        color = if (progress.status == PlanProgress.Status.ACTIVE) brand.coralDeep else brand.gray,
                    )
                }
            }
            repeat(4 - row.size) { Spacer(Modifier.weight(1f)) }
        }
    }
    Gray(
        "Cada sesión de tratamiento llena un poco el anillo de su plan; las noches de COOL se apuntan aparte. Si cambias de plan, lo hecho se guarda en su anillo.",
        footnote = true,
    )
}

/** Lista de planes para empezar uno o continuar uno a medias. */
@Composable
fun PlanPicker(onStart: () -> Unit) {
    val store = LocalApp.current.store
    val nav = LocalNav.current
    val data = LocalData.current
    val plans = remember { data.plans }
    val days = remember { data.weekdays }
    Scroll(0.dp) {
        for (t in PlanTemplate.all) {
            val progress = PlanProgress.of(t.id, plans)
            Row(
                Modifier.fillMaxWidth().clickable(role = Role.Button) {
                    nav.push(t.name) {
                        PlanDetail(t, days, if (progress.remainingWeeks == null) "Empezar este plan" else "Continuar este plan") { chosen ->
                            store.update { it.startPlan(t.id, chosen, Clock.now()) }
                            onStart()
                        }
                    }
                }.testTag("plan.row.${t.id.name.lowercase()}").padding(vertical = 14.dp),
                Arrangement.spacedBy(14.dp),
            ) {
                PlanRing(progress, 46.dp)
                Column(Modifier.weight(1f)) {
                    Txt(t.name, Type.headline)
                    Gray(t.summary, footnote = true)
                }
            }
            Line()
        }
    }
}

/**
 * Ficha de un plan: para qué sirve cada función («Prioridad») y la rutina de la semana.
 * Si se puede elegir, deja cambiar los días de tratamiento.
 */
@Composable
fun PlanDetail(template: PlanTemplate, initialDays: Set<Int>, chooseTitle: String = "Elegir este plan", onChoose: ((Set<Int>) -> Unit)? = null) {
    val brand = LocalBrand.current
    var days by remember { mutableStateOf(initialDays.takeIf(SessionWeekdays::isValid) ?: SessionWeekdays.standard) }
    val hasDays = template.id != PlanTemplateID.COOL_ONLY
    Scroll(20.dp) {
        Txt(template.summary)
        template.note?.let {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Icon(Icons.Outlined.Info, null, Modifier.size(20.dp), tint = brand.gray)
                Gray(it)
            }
        }
        if (template.focus.isNotEmpty()) {
            SectionTitle("Prioridad")
            Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                for (f in template.focus) Row {
                    Txt(f.function.displayName, Type.callout, Modifier.width(74.dp), brand.coral, FontWeight.SemiBold)
                    Txt(f.benefit, Type.callout)
                }
            }
        }
        SectionTitle("Rutina")
        if (onChoose != null && hasDays) SessionDaysPicker(days) { days = it }
        if (template.weeklyRoutine.isEmpty()) {
            Card(spacing = 8.dp) { Rotation(template, days, if (onChoose != null && hasDays) days else template.defaultWeekdays) }
        } else {
            template.weeklyRoutine.forEachIndexed { index, week ->
                Card(spacing = 8.dp) {
                    week.title?.let { Txt(it, Type.headline) }
                    for (weekday in 1..7) Row {
                        Txt(weekdayNames[weekday - 1], Type.callout, Modifier.width(92.dp))
                        when (val day = template.routineDay(index, weekday, days) ?: PlanDay.Rest) {
                            is PlanDay.Session -> Txt(day.recipe.plusText(), Type.callout, weight = FontWeight.SemiBold)
                            PlanDay.Cool -> Gray("Solo COOL")
                            PlanDay.Rest -> Gray("Descanso")
                        }
                    }
                }
            }
        }
        Gray("Cada función dura 4 minutos. Si un día no puedes, la app recoloca la sesión respetando el descanso.", footnote = true)
        template.recommendedWeeks?.let {
            Row(Modifier.fillMaxWidth().background(brand.coral.copy(alpha = 0.08f)).padding(14.dp), Arrangement.spacedBy(10.dp)) {
                Icon(Icons.Outlined.DateRange, null, Modifier.size(20.dp))
                Txt("Para obtener mejores resultados, mantén este plan entre ${it.first} y ${it.last} semanas.", Type.callout, weight = FontWeight.SemiBold)
            }
        }
        if (onChoose != null) PrimaryButton(chooseTitle, "plan.choose") { onChoose(days) }
    }
}

@Composable
private fun Rotation(template: PlanTemplate, sessionDays: Set<Int>, days: Set<Int>) {
    for (r in template.rotation) Txt("${r.name}: ${r.plusText()}", Type.callout, weight = FontWeight.SemiBold)
    if (template.id == PlanTemplateID.OFFICIAL) {
        Txt("Semanas impares: Sesión A ${daysText(sessionDays)}. Semanas pares: Sesión B esos mismos días.", Type.callout)
    } else {
        if (template.rotation.size > 1) Txt("Se alternan en noches alternas.", Type.callout)
        if (days.isNotEmpty() && template.rotation.isNotEmpty()) Txt("Días: ${days.sorted().joinToString { weekdayNames[it - 1].lowercase() }}.", Type.callout)
    }
    Gray(if (template.rotation.isEmpty()) "COOL todos los días." else "El resto de días, solo COOL o descanso.")
}
