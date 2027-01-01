package com.sharifjano.masdermrf.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sharifjano.masdermrf.Clock
import com.sharifjano.masdermrf.kit.Contraindication
import com.sharifjano.masdermrf.kit.Eligibility
import com.sharifjano.masdermrf.kit.Goal
import com.sharifjano.masdermrf.kit.LocalDay
import com.sharifjano.masdermrf.kit.PlanTemplate
import com.sharifjano.masdermrf.kit.PlanTemplateID
import com.sharifjano.masdermrf.kit.SessionWeekdays
import com.sharifjano.masdermrf.kit.SkinType
import com.sharifjano.masdermrf.kit.UserProfile

private enum class Step { WELCOME, GOALS, SAFETY, AESTHETIC, SKIN, PLAN }

/** Primer arranque, menos de 2 minutos: objetivos, cuestionario de seguridad, intervenciones estéticas, piel y plan. */
@Composable
fun Onboarding() {
    val store = LocalApp.current.store
    val brand = LocalBrand.current
    val windows = LocalWindows.current
    val today = LocalDay(LocalMoment.current.date)

    var step by remember { mutableStateOf(Step.WELCOME) }
    var name by remember { mutableStateOf("") }
    var goals by remember { mutableStateOf(emptySet<Goal>()) }
    var answers by remember { mutableStateOf(emptySet<Contraindication>()) }
    var hadProcedure by remember { mutableStateOf(false) }
    var procedure by remember { mutableStateOf(today) }
    var skinType by remember { mutableStateOf(SkinType.NORMAL) }
    var sensitive by remember { mutableStateOf(false) }
    var actives by remember { mutableStateOf(false) }
    var template by remember { mutableStateOf(PlanTemplateID.INITIATION) }
    var days by remember { mutableStateOf(SessionWeekdays.standard) }

    fun next() {
        if (step == Step.GOALS) template = goals.singleOrNull()?.suggestedTemplate ?: PlanTemplateID.INITIATION
        if (step != Step.PLAN) {
            step = Step.entries[step.ordinal + 1]
            return
        }
        val at = Clock.now()
        val profile = UserProfile(
            name.trim(), goals.sortedBy { it.ordinal }, skinType, sensitive, actives,
            Eligibility(answers, procedure.takeIf { hadProcedure }), at.tonight, days,
        )
        store.update { it.onboarded(profile, template, at) }
    }
    fun back() { step = Step.entries[step.ordinal - 1] }
    BackHandler(enabled = step != Step.WELCOME) { back() }

    Column(Modifier.fillMaxSize().statusBarsPadding().navigationBarsPadding().imePadding()) {
        Bar((step.ordinal + 1f) / Step.entries.size, Modifier.padding(horizontal = 16.dp, vertical = 8.dp))
        // Cada paso empieza arriba del todo.
        key(step) {
            Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(20.dp), Arrangement.spacedBy(20.dp)) {
                when (step) {
                    Step.WELCOME -> {
                        Txt(
                            brand.config.brandName, Type.large.copy(fontSize = 40.sp, lineHeight = 48.sp),
                            Modifier.fillMaxWidth().padding(top = 40.dp), weight = FontWeight.Thin, align = TextAlign.Center,
                        )
                        Txt(
                            "RADIOFRECUENCIA EN CASA", Type.callout.copy(letterSpacing = 1.5.sp), Modifier.fillMaxWidth(), align = TextAlign.Center,
                        )
                        Txt("Tu RF Face Device Plus no registra nada. Esta app planifica tus sesiones, te guía en tiempo real y te enseña a usarlo bien.")
                        InputField(name, "¿Cómo te llamas?", "onboarding.name") { name = it }
                        LegalNotice()
                    }
                    Step.GOALS -> {
                        SectionTitle("Tus objetivos")
                        Txt("Elige uno o varios. Te propondremos un plan.", Type.callout)
                        Column {
                            for (g in Goal.entries) ToggleRow(g.title, g in goals, "goal.${g.name.lowercase()}") { goals = if (it) goals + g else goals - g }
                        }
                    }
                    Step.SAFETY -> {
                        SectionTitle("Antes de empezar")
                        Txt("Estas preguntas salen del manual del aparato. Tus respuestas se quedan en tu teléfono.", Type.callout)
                        Column {
                            for (c in Contraindication.entries) {
                                ToggleRow(c.question, c in answers, "safety.${c.ordinal}", Type.callout) { answers = if (it) answers + c else answers - c }
                            }
                        }
                        if (answers.isNotEmpty()) {
                            Txt(
                                "Con lo que has indicado, el manual desaconseja usar el aparato. Consulta con tu médico. Podrás ver el tutorial, " +
                                    "pero la app no planificará sesiones.",
                                Type.callout, color = brand.coralDeep, weight = FontWeight.SemiBold,
                            )
                        }
                    }
                    Step.AESTHETIC -> {
                        SectionTitle("Intervenciones estéticas")
                        ToggleRow(
                            "¿Te has hecho bótox, hilos tensores u otra intervención estética en el último mes?", hadProcedure, "aesthetic",
                        ) { hadProcedure = it }
                        if (hadProcedure) {
                            DateRow("Fecha", procedure, to = today) { procedure = it }
                            Txt(
                                "Hay que esperar al menos 1 mes y consultar con tu especialista. Bloquearemos las sesiones hasta esa fecha.",
                                Type.callout, color = brand.coralDeep,
                            )
                        }
                    }
                    Step.SKIN -> {
                        SectionTitle("Tu piel")
                        Segments(SkinType.entries, skinType, { it.title }) { skinType = it }
                        ToggleRow("Piel sensible", sensitive) { sensitive = it }
                        ToggleRow("Uso retinoides, ácidos o exfoliantes", actives) { actives = it }
                        if (actives) Gray("Evita productos muy irritantes los días de sesión, salvo si solo usas COOL.", footnote = true)
                    }
                    Step.PLAN -> {
                        SectionTitle("Tu plan")
                        Txt("Te recomendamos empezar por Iniciación: 2 semanas en nivel 1.", Type.callout)
                        for (t in PlanTemplate.all) {
                            Option(template == t.id, t.name, t.summary, "onboarding.plan.${t.id.name.lowercase()}") {
                                windows.sheet(t.name) { close ->
                                    PlanDetail(t, days) {
                                        template = t.id
                                        days = it
                                        close()
                                    }
                                }
                            }
                        }
                        if (template != PlanTemplateID.COOL_ONLY) {
                            SectionTitle("Tus días de tratamiento")
                            SessionDaysPicker(days) { days = it }
                        }
                    }
                }
            }
        }
        Column(Modifier.padding(20.dp), Arrangement.spacedBy(10.dp)) {
            val ready = when (step) {
                Step.WELCOME -> name.isNotBlank()
                Step.GOALS -> goals.isNotEmpty()
                else -> true
            }
            PrimaryButton(if (step == Step.PLAN) "Empezar" else "Continuar", "onboarding.next", ready) { next() }
            if (step != Step.WELCOME) SecondaryButton("Atrás", "onboarding.back") { back() }
        }
    }
}
