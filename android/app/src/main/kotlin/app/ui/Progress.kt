package com.sharifjano.masdermrf.ui

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.sharifjano.masdermrf.kit.DeviceFunction
import com.sharifjano.masdermrf.kit.Plan
import com.sharifjano.masdermrf.kit.PlanProgress
import com.sharifjano.masdermrf.kit.PlanTemplate
import com.sharifjano.masdermrf.kit.PlanTemplateID
import com.sharifjano.masdermrf.kit.SessionLog
import com.sharifjano.masdermrf.kit.SkinRecord
import com.sharifjano.masdermrf.kit.SkinScale

/** Lo que el aparato no registra: días con el plan, historial, minutos por función y diario de piel. */
@Composable
fun ProgressScreen() {
    val data = LocalData.current
    val at = LocalMoment.current
    val windows = LocalWindows.current
    val journey = data.skinJourney(at)
    Scroll(24.dp) {
        SectionTitle("Tus planes")
        PlanRingsGrid(data.plans, data.weekdays)
        data.plan?.let { PlanDays(it) }

        SectionTitle("Minutos por función")
        if (data.logs.isEmpty()) Gray("Aún no hay sesiones. Tu primera sesión aparecerá aquí.") else MinutesChart(data.logs)

        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
            SectionTitle("Diario de piel")
            LinkButton("Añadir", "progress.skin", enabled = journey != null) { windows.skinReview(null) }
        }
        // Los registros que contestan a las preguntas del plan actual.
        val scales = journey?.template?.skinScales.orEmpty()
        val records = data.skinChecks.map { it.record(at.zone) }.filter { r -> scales.all { it in r.scores } }
        if (scales.isNotEmpty() && records.size >= 2) {
            SkinChart(scales, records)
            if (journey?.canCompare == true) SecondaryButton("Ver antes y ahora", "progress.compare") { windows.skinResult() }
        } else {
            Gray("Valora tu piel al empezar el plan y en las semanas 4, 8 y 12 para ver tu evolución.")
        }

        SectionTitle("Historial")
        Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
            for (log in data.logs) LogRow(log, log.day(at.zone).dateText)
        }
    }
}

@Composable
private fun LogRow(log: SessionLog, date: String) {
    Column(Modifier.testTag("progress.log"), Arrangement.spacedBy(4.dp)) {
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween) {
            Txt(log.recipeName, Type.body, weight = FontWeight.SemiBold)
            Txt(date, Type.footnote)
        }
        Gray(log.runs.joinToString(" · ") { it.function.displayName + it.level?.let { n -> " N$n" }.orEmpty() }, footnote = true)
        if (log.isPartial) BrandTag("Parcial · ${(log.totalSeconds + 30) / 60} de ${log.plannedSeconds / 60} min")
        if (log.feedback.hasIrritation) BrandTag("Irritación")
    }
    Line()
}

/** Días con el plan actual, desde la primera noche en que hizo algo de él (no desde que lo eligió). */
@Composable
private fun PlanDays(plan: Plan) {
    val brand = LocalBrand.current
    val plans = LocalData.current.plans
    val template = PlanTemplate.of(plan.templateID)
    val total = plan.dayCount
    val day = plan.dayNumber(LocalMoment.current.tonight) ?: 0
    // Lo mismo que cuenta el anillo: también lo hecho si el plan se dejó y se ha retomado.
    val progress = PlanProgress.of(plan.templateID, plans)
    val elsewhere = PlanTemplateID.entries.filter { it != plan.templateID && it != PlanTemplateID.COOL_ONLY }
        .sumOf { PlanProgress.of(it, plans).totalDone }
    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
        SectionTitle("Días con tu plan")
        Txt(template.name, Type.headline)
        StatRow {
            StatBox(if (day == 0) "—" else "$day", if (day == 1) "día de $total" else "días de $total")
            StatBox(if (day == 0) "—" else "${(day + 6) / 7}", "semana de ${(total + 6) / 7}")
            StatBox("${progress.done}", "de ${progress.target} sesiones")
        }
        Bar(day.toFloat() / maxOf(total, 1))
        if (day == 0) {
            Gray(
                if (progress.done > 0) "Aún no has retomado este plan. Los días contarán desde la primera noche que hagas lo que toca."
                else "Aún no has empezado este plan. El día 1 será la primera noche que hagas lo que toca.",
                footnote = true,
            )
        }
        if (progress.coolNights > 0) {
            val n = if (progress.coolNights == 1) "1 noche" else "${progress.coolNights} noches"
            Gray("También has hecho $n de COOL con este plan.", footnote = true)
        }
        if (elsewhere > 0) {
            val n = if (elsewhere == 1) "1 sesión" else "$elsewhere sesiones"
            Gray("Con otros planes llevas $n de tratamiento.", footnote = true)
        }
        template.recommendedWeeks?.let {
            Gray("Para obtener mejores resultados, mantén el plan entre ${it.first} y ${it.last} semanas.", footnote = true)
        }
    }
}

/** Barra de avance fina. */
@Composable
fun Bar(fraction: Float, modifier: Modifier = Modifier) {
    val brand = LocalBrand.current
    Box(modifier.fillMaxWidth().height(4.dp).clip(CircleShape).background(Color(0xFFE2E2E2)).clearAndSetSemantics {}) {
        Box(Modifier.fillMaxWidth(fraction.coerceIn(0f, 1f)).fillMaxHeight().background(brand.coral))
    }
}

@Composable
private fun MinutesChart(logs: List<SessionLog>) {
    val brand = LocalBrand.current
    val minutes = DeviceFunction.entries.associateWith { f -> logs.sumOf { log -> log.runs.filter { it.function == f }.sumOf { it.seconds } } / 60 }
    val top = maxOf(minutes.values.max(), 1)
    Row(Modifier.fillMaxWidth().testTag("progress.minutes"), Arrangement.spacedBy(6.dp), Alignment.Bottom) {
        for ((f, value) in minutes) Column(
            Modifier.weight(1f).clearAndSetSemantics { contentDescription = "${f.displayName}: $value minutos" },
            horizontalAlignment = Alignment.CenterHorizontally,
        ) {
            Txt("$value", Type.caption, color = brand.gray)
            Box(Modifier.fillMaxWidth().height((130f * value / top).dp).background(if (f.usesRadiofrequency) brand.coral else brand.coralSoft.copy(alpha = 0.6f)))
            Line()
            Txt(f.displayName, Type.caption2, Modifier.padding(top = 4.dp), maxLines = 1, align = TextAlign.Center)
        }
    }
}

/** Evolución de cada pregunta del plan, de 1 a 5. */
@Composable
private fun SkinChart(scales: List<SkinScale>, records: List<SkinRecord>) {
    val brand = LocalBrand.current
    val colors = listOf(brand.coral, brand.ink)
    val first = records.first().day
    val span = maxOf(first.daysTo(records.last().day), 1)
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Row {
            Column(Modifier.height(160.dp).width(16.dp), Arrangement.SpaceBetween) { for (v in 5 downTo 1) Txt("$v", Type.caption2, color = brand.gray) }
            Canvas(
                Modifier.weight(1f).height(160.dp).padding(vertical = 7.dp, horizontal = 5.dp).semantics {
                    contentDescription = scales.joinToString(". ") { s -> "${s.title}: " + records.joinToString { "${it.scores[s]}" } }
                },
            ) {
                fun y(v: Int) = size.height * (5 - v) / 4f
                for (v in 1..5) drawLine(Color(0xFFE2E2E2), Offset(0f, y(v)), Offset(size.width, y(v)), 1.dp.toPx())
                scales.forEachIndexed { i, scale ->
                    val points = records.map { Offset(size.width * first.daysTo(it.day) / span, y(it.scores.getValue(scale))) }
                    points.zipWithNext { a, b -> drawLine(colors[i % 2], a, b, 2.dp.toPx()) }
                    for (p in points) drawCircle(colors[i % 2], 4.dp.toPx(), p)
                }
            }
        }
        Row(Modifier.fillMaxWidth().padding(start = 16.dp), Arrangement.SpaceBetween) {
            Txt(first.shortText, Type.caption2, color = brand.gray)
            Txt(records.last().day.shortText, Type.caption2, color = brand.gray)
        }
        FlowRow(horizontalArrangement = Arrangement.spacedBy(14.dp)) {
            scales.forEachIndexed { i, s ->
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Box(Modifier.size(8.dp).clip(CircleShape).background(colors[i % 2]))
                    Spacer(Modifier.width(5.dp))
                    Txt(s.title, Type.caption)
                }
            }
        }
    }
}
