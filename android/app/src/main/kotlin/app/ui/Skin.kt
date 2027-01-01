package com.sharifjano.masdermrf.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.selection.selectable
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.sharifjano.masdermrf.Clock
import com.sharifjano.masdermrf.kit.LocalDay
import com.sharifjano.masdermrf.kit.PlanProgress
import com.sharifjano.masdermrf.kit.SkinJourney
import com.sharifjano.masdermrf.kit.SkinScale

val SkinScale.title: String
    get() = when (this) {
        SkinScale.FIRMNESS -> "Firmeza"
        SkinScale.WRINKLES -> "Líneas de expresión"
        SkinScale.OVAL -> "Óvalo facial"
        SkinScale.EYE_CONTOUR -> "Contorno de ojos"
        SkinScale.RADIANCE -> "Luminosidad"
    }

/** Qué significan el 1 y el 5. */
private val SkinScale.ends: Pair<String, String>
    get() = when (this) {
        SkinScale.FIRMNESS -> "Poco firme" to "Muy firme"
        SkinScale.WRINKLES -> "Muy marcadas" to "Apenas se ven"
        SkinScale.OVAL -> "Poco definido" to "Muy definido"
        SkinScale.EYE_CONTOUR -> "Cansado" to "Descansado"
        SkinScale.RADIANCE -> "Apagada" to "Muy luminosa"
    }

/** Describe lo que ha marcado la usuaria, sin decir a qué se debe. */
private fun SkinScale.changeText(before: Int, now: Int, since: String): String {
    val (same, better, worse) = when (this) {
        SkinScale.FIRMNESS -> Triple("La ves igual", "La ves más firme", "La ves menos firme")
        SkinScale.WRINKLES -> Triple("Las ves igual", "Las ves menos marcadas", "Las ves más marcadas")
        SkinScale.OVAL -> Triple("Lo ves igual", "Lo ves más definido", "Lo ves menos definido")
        SkinScale.EYE_CONTOUR -> Triple("Lo ves igual", "Lo ves más descansado", "Lo ves más cansado")
        SkinScale.RADIANCE -> Triple("La ves igual", "La ves más luminosa", "La ves menos luminosa")
    }
    return "${if (now == before) same else if (now > before) better else worse} que $since."
}

private const val PERCEPTION = "Es tu percepción, no un diagnóstico."

/** @param week semana por la que se pregunta: 0 es el punto de partida. null si se abre desde Progreso. */
fun Windows.skinReview(week: Int?) = show { close ->
    val store = LocalApp.current.store
    val skip = {
        if (week != null) store.update { it.skippedSkinWeek(week) }
        close()
    }
    val nav = remember { Nav(Page("Tu piel") { SkinReview(week, close) }) }
    NavHost(nav, if (week != null) "Ahora no" else "Cancelar", skip)
}

fun Windows.skinResult() = sheet("Tu piel") { SkinResult() }

@Composable
private fun SkinReview(week: Int?, close: () -> Unit) {
    val windows = LocalWindows.current
    val journey = LocalData.current.skinJourney(LocalMoment.current) ?: return
    SkinCheckForm(journey) {
        close()
        if ((week ?: 0) > 0) windows.skinResult()
    }
}

/** Las preguntas del plan. No hay ninguna respuesta puesta: así no se guarda un 3 sin querer. */
@Composable
fun SkinCheckForm(journey: SkinJourney, onSave: () -> Unit) {
    val store = LocalApp.current.store
    var scores by remember { mutableStateOf(emptyMap<SkinScale, Int>()) }
    val weeks = journey.template.skinReviewWeeks.filter { it > journey.completedWeeks }
    Scroll {
        Txt("¿Cómo ves hoy tu piel?", Type.large)
        if (weeks.isNotEmpty()) {
            val list = if (weeks.size == 1) "la semana ${weeks[0]}" else "las semanas ${weeks.dropLast(1).joinToString(", ")} y ${weeks.last()}"
            Gray("Te lo volveremos a preguntar en $list para que puedas comparar.")
        }
        for (scale in journey.template.skinScales) ScaleCard(scale, scores[scale]) { scores = scores + (scale to it) }
        PrimaryButton("Guardar", "skin.save", scores.size == journey.template.skinScales.size) {
            store.update { it.withSkinCheck(scores, Clock.now()) }
            onSave()
        }
        Gray(PERCEPTION, footnote = true)
    }
}

@Composable
private fun ScaleCard(scale: SkinScale, score: Int?, onSelect: (Int) -> Unit) {
    val brand = LocalBrand.current
    val (low, high) = scale.ends
    Card(spacing = 10.dp) {
        Txt(scale.title, Type.headline)
        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            for (value in 1..5) {
                val on = score == value
                Box(
                    Modifier.weight(1f).clip(brand.shape).background(if (on) brand.coral else brand.surface)
                        .border(1.dp, if (on) brand.coral else brand.gray.copy(alpha = 0.4f), brand.shape)
                        .selectable(on, role = Role.RadioButton) { onSelect(value) }.testTag("skin.${scale.name.lowercase()}.$value")
                        .semantics { contentDescription = "${scale.title}, $value de 5. 1 es ${low.lowercase()} y 5, ${high.lowercase()}" }
                        .heightIn(min = 48.dp),
                    Alignment.Center,
                ) { Txt("$value", Type.headline, Modifier.clearAndSetSemantics {}, if (on) Color.White else brand.ink, if (on) null else FontWeight.Normal) }
            }
        }
        Row(Modifier.fillMaxWidth().clearAndSetSemantics {}, Arrangement.SpaceBetween) {
            Gray(low, footnote = true)
            Gray(high, footnote = true)
        }
    }
}

/** «Antes y ahora» de cada pregunta del plan. Con un solo registro enseña solo ese. */
@Composable
fun SkinComparison(journey: SkinJourney, showsText: Boolean = true) {
    val tonight = LocalMoment.current.tonight
    fun label(day: LocalDay?) = day?.shortText.orEmpty()
    val before = if (journey.baselineIsDayOne) "Día 1" else label(journey.baseline?.day)
    val now = if (journey.latest?.day == tonight) "Hoy" else label(journey.latest?.day)
    val changes = journey.changes
    for (change in changes) {
        val old = change.before
        Card(Modifier.semantics(mergeDescendants = true) {}.testTag("skin.change.${change.scale.name.lowercase()}"), 10.dp) {
            Txt(change.scale.title, Type.headline)
            if (old != null) Meter(before, old, false)
            Meter(now, change.now, true)
            if (showsText && old != null) {
                Gray(change.scale.changeText(old, change.now, if (journey.baselineIsDayOne) "el primer día" else "en tu primer registro"))
            }
        }
    }
    if (changes.any { it.now < (it.before ?: 0) }) {
        Gray(
            "La piel cambia de un día a otro por muchos motivos. Si notas molestias, deja de usar el aparato y consulta con un especialista.",
            footnote = true,
        )
    }
    Gray(PERCEPTION, footnote = true)
}

@Composable
private fun Meter(label: String, value: Int, isNow: Boolean) {
    val brand = LocalBrand.current
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Txt(label, Type.callout, Modifier.widthIn(min = 62.dp), if (isNow) brand.ink else brand.gray, if (isNow) FontWeight.SemiBold else null)
        Row(Modifier.weight(1f), Arrangement.spacedBy(3.dp)) {
            for (i in 1..5) {
                val on = i <= value
                val color = if (isNow) (if (on) brand.coral else brand.coralSoft.copy(alpha = 0.3f)) else brand.gray.copy(alpha = if (on) 0.75f else 0.2f)
                Box(Modifier.weight(1f).height(12.dp).background(color))
            }
        }
        Txt("$value de 5", Type.callout, weight = FontWeight.SemiBold)
    }
}

/** Resultado de una valoración: qué ha cambiado y lo que se lleva hecho del plan. */
@Composable
private fun SkinResult() {
    val data = LocalData.current
    val journey = data.skinJourney(LocalMoment.current) ?: return
    val progress = PlanProgress.of(journey.template.id, data.plans)
    Scroll {
        Txt(
            when {
                !journey.canCompare -> "Tu primer registro"
                journey.baselineIsDayOne && journey.completedWeeks > 1 -> "Tu piel, ${journey.completedWeeks} semanas después"
                else -> "Antes y ahora"
            },
            Type.large, Modifier.testTag("skin.result"),
        )
        if (!journey.canCompare) {
            val next = journey.nextReviewWeek?.let { " En la semana $it lo haremos con este registro." }.orEmpty()
            Gray("No tenemos tu punto de partida, así que aún no podemos comparar.$next")
        }
        SkinComparison(journey)
        SectionTitle("Lo que has hecho")
        StatRow {
            StatBox("${progress.done}", "de ${progress.target} sesiones")
            StatBox("${journey.completedWeeks}", "de ${journey.template.defaultWeeks} semanas")
        }
    }
}

/** Invitación en Hoy a valorar la piel. */
@Composable
fun SkinReviewCard(journey: SkinJourney, week: Int, onOpen: () -> Unit) = Card {
    Txt(if (week == 0) "¿Cómo ves hoy tu piel?" else "Han pasado ${journey.completedWeeks} semanas", Type.title2)
    Gray(
        when {
            week == 0 -> "Valórala en dos toques. En las semanas 4, 8 y 12 podrás comparar."
            journey.baseline == null -> "Valora tu piel en dos toques para poder comparar más adelante."
            else -> "Valora tu piel en dos toques y compárala con la de antes."
        },
    )
    SecondaryButton("Valorar mi piel", "today.skin", onClick = onOpen)
}
