package com.sharifjano.masdermrf.ui

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Battery2Bar
import androidx.compose.material.icons.outlined.Battery5Bar
import androidx.compose.material.icons.outlined.CheckCircle
import androidx.compose.material.icons.outlined.Notifications
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import com.sharifjano.masdermrf.kit.BatteryEstimate
import com.sharifjano.masdermrf.kit.HolidaySeason
import com.sharifjano.masdermrf.kit.LocalDay
import com.sharifjano.masdermrf.kit.PlanClosing
import com.sharifjano.masdermrf.kit.PlanEngine
import com.sharifjano.masdermrf.kit.PlanProgress
import com.sharifjano.masdermrf.kit.PlayerStage
import com.sharifjano.masdermrf.kit.ScheduledSession
import com.sharifjano.masdermrf.kit.SessionRecipe
import com.sharifjano.masdermrf.kit.SessionSnapshot
import com.sharifjano.masdermrf.kit.SessionStatus
import com.sharifjano.masdermrf.kit.WeekProgress
import com.sharifjano.masdermrf.Clock
import com.sharifjano.masdermrf.Store

@Composable
fun TodayScreen() {
    val data = LocalData.current
    val at = LocalMoment.current
    val windows = LocalWindows.current
    val store = LocalApp.current.store
    val today = at.tonight
    val plan = data.plan
    val open = data.openSession
    val blocked = data.eligibility.blocks(today)
    val closing = data.closing(at)
    val paused = closing != null && data.current?.pauseEnd(today) != null
    val doneToday = data.performed(at).any { it.night == today }
    // Solo lo registrado: una sesión a medias llena su tramo al terminarla o registrarla.
    val week = plan?.let { WeekProgress.of(it, data.logged(at.zone), today) }
    val missed = plan?.let { PlanEngine.missedSessions(it, today) }.orEmpty().filter { it.day != open?.planDay }
    val celebrate = { windows.celebrateIfCompleted(store) }

    Scroll(24.dp) {
        Txt("Hola, ${data.profile?.name.orEmpty()}", Type.large)
        if (blocked != null) Notice(blocked.description)

        if (closing != null && plan != null) {
            SectionTitle("Tu plan")
            PlanClosingCard(closing, PlanProgress.of(plan.templateID, data.plans))
        }

        // Toca valorar la piel. Con el plan completado se pide en su propia pantalla.
        val journey = data.skinJourney(at)
        val review = journey?.pendingReview(data.current?.skippedSkinWeek)
        if (closing != PlanClosing.Completed && !paused && blocked == null && journey != null && review != null) {
            SectionTitle("Tu piel")
            SkinReviewCard(journey, review) { windows.skinReview(review) }
        }

        if (week != null && week.target > 0 && (closing == null || (closing == PlanClosing.Completed && !paused))) {
            SectionTitle("Tu semana")
            WeekCard(week, today)
        }

        if (!paused || open != null || doneToday) {
            SectionTitle("Hoy")
            if (open != null) OpenCard(open, celebrate) else TodayCard(doneToday, celebrate)
        }

        if (missed.isNotEmpty() && !paused) {
            SectionTitle("Sesiones anteriores")
            MissedCard(missed, celebrate)
        }

        HolidaySeason.of(today)?.let {
            Notice("Es ${it.displayName}: si quieres, puedes hacer una pausa del aparato. Las cremas puedes seguir usándolas.")
        }

        SectionTitle("Tu aparato")
        BatteryCard()

        if (closing == null || (1..7).any { plan?.session(today + it) != null }) {
            SectionTitle("Próximos días")
            Column {
                for (offset in 1..7) {
                    val day = today + offset
                    val recipe = plan?.session(day)?.recipe
                    val full = recipe?.isFullSession == true
                    Row(Modifier.fillMaxWidth().padding(vertical = 10.dp), Arrangement.SpaceBetween) {
                        Txt(day.weekdayDay, Type.callout)
                        Txt(
                            recipe?.name ?: "Descanso", Type.callout,
                            color = if (full) LocalBrand.current.coral else LocalBrand.current.gray, weight = if (full) FontWeight.SemiBold else null,
                        )
                    }
                    Line()
                }
            }
        }
        LegalNotice()
    }
}

/** Al volver de la sesión que completa el plan se enseña el resultado, una sola vez. */
private fun Windows.celebrateIfCompleted(store: Store) {
    val data = store.data.value
    if (data.closing(Clock.now()) != PlanClosing.Completed || data.current?.closingSeen != false) return
    store.update { it.closingSeen() }
    planCompleted()
}

@Composable
private fun TodayCard(doneToday: Boolean, celebrate: () -> Unit) {
    val data = LocalData.current
    val at = LocalMoment.current
    val windows = LocalWindows.current
    val today = at.tonight
    val session = data.plan?.session(today)
    Card {
        if (at.isPastMidnight) {
            Gray("Hasta las ${LocalDay.NIGHT_CUTOFF_HOUR}:00 sigue contando la noche del ${today.weekdayText}.", footnote = true)
        }
        if (doneToday) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Icon(Icons.Outlined.CheckCircle, null, tint = LocalBrand.current.coral)
                Txt("Sesión de hoy hecha", Type.headline)
            }
            Txt("El manual permite 1 sesión al día. Mañana, protección solar.", Type.callout)
        } else if (session != null && session.isPlanned) {
            val rule = data.violation(session.recipe, at)
            Txt(session.recipe.name, Type.title2)
            Gray(session.recipe.functionsSummary)
            Txt("${session.recipe.totalSeconds / 60} minutos", Type.footnote)
            if (rule != null) Txt(rule.description, Type.callout, color = LocalBrand.current.coralDeep)
            LaterNotice()
            PrimaryButton("Empezar sesión", "today.start", rule == null) { windows.play(Playable(session), celebrate) }
            SecondaryButton("Ya la he hecho", "today.alreadyDone") { windows.logPast(session, celebrate) }
            SecondaryButton("Posponer", "today.postpone") { windows.postpone(session) }
        } else {
            if (session?.status == SessionStatus.SKIPPED) {
                Txt("Sesión aplazada", Type.title2)
                val undo = data.current?.availableUndo(today)
                if (undo != null && undo.day == today) PostponedNotice(undo) else Gray("Puedes ver los próximos días en el calendario.")
            } else {
                Txt("Hoy descansas", Type.title2)
            }
            Txt("Si quieres, puedes hacer 4 minutos de COOL.", Type.callout)
            SecondaryButton("Hacer COOL", "today.cool", data.eligibility.blocks(today) == null) {
                windows.play(Playable(SessionRecipe.coolOnly), celebrate)
            }
        }
    }
}

/** Sesión a medias: se retoma donde se quedó o se registra con lo que se haya hecho. */
@Composable
private fun OpenCard(open: SessionSnapshot, celebrate: () -> Unit) {
    val at = LocalMoment.current
    val windows = LocalWindows.current
    val recipe = open.player.recipe
    val finished = open.updated(at.instant).player.stage == PlayerStage.FINISHED
    val minutes = (open.appliedBlocks(at.instant).sumOf { it.seconds } + 30) / 60
    Card {
        Txt(if (finished) "Falta registrar la sesión" else "Sesión a medias", Type.title2)
        Gray("${recipe.name}: $minutes de ${recipe.totalSeconds / 60} minutos hechos.")
        if (!finished && open.canResume(at.instant, at.zone)) {
            PrimaryButton("Seguir donde lo dejé", "today.resume") { windows.play(Playable(open), celebrate) }
            SecondaryButton("Terminar aquí y registrarla", "today.finish") { windows.play(Playable(open, finishing = true), celebrate) }
        } else {
            PrimaryButton("Registrarla", "today.register") { windows.play(Playable(open, finishing = true), celebrate) }
        }
    }
}

/** Sesiones de los últimos días que se quedaron sin hacer: se puede recuperar una esta noche. */
@Composable
private fun MissedCard(missed: List<ScheduledSession>, celebrate: () -> Unit) {
    val windows = LocalWindows.current
    val rule = LocalData.current.violation(missed.first().recipe, LocalMoment.current)
    Card {
        Gray(
            if (rule != null) "Ahora no puedes recuperar una sesión. ${rule.description}"
            else "Puedes hacer una ahora. Sustituye a lo que toca esta noche y mañana será solo COOL o descanso.",
        )
        for (s in missed) Row(verticalAlignment = Alignment.CenterVertically) {
            Column(Modifier.weight(1f)) {
                Txt(s.recipe.name, Type.headline)
                Gray(s.day.longText, footnote = true)
            }
            Column(horizontalAlignment = Alignment.End) {
                if (rule == null) {
                    LinkButton("Hacer ahora", "today.missed.do", "Hacer ahora la ${s.recipe.name} del ${s.day.weekdayText}") {
                        windows.play(Playable(s), celebrate)
                    }
                }
                LinkButton("Ya la hice", "today.missed.log", "Ya hice la ${s.recipe.name} del ${s.day.weekdayText}") { windows.logPast(s, celebrate) }
            }
        }
    }
}

@Composable
private fun BatteryCard() {
    val store = LocalApp.current.store
    val brand = LocalBrand.current
    val battery = BatteryEstimate(LocalData.current.device.usedSecondsSinceCharge)
    Card {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(10.dp)) {
            Icon(
                if (battery.shouldCharge) Icons.Outlined.Battery2Bar else Icons.Outlined.Battery5Bar, null,
                tint = if (battery.shouldCharge) brand.coralDeep else brand.ink,
            )
            Column(Modifier.weight(1f)) {
                Txt("Batería estimada: ${(battery.remainingFraction * 100).toInt()} %", Type.headline, weight = FontWeight.Normal)
                Gray(
                    if (battery.shouldCharge) "Cárgalo antes de la próxima sesión (unas 3 h)."
                    else "Te quedan unas ${battery.remainingSessions} sesiones completas.",
                    footnote = true,
                )
            }
            LinkButton("Cargado", "today.charged", "He cargado el aparato") { store.update { it.charged(Clock.now()) } }
        }
    }
}

/** «Tu semana»: el anillo y qué viene ahora. Al completarla invita a descansar, nunca a hacer más. */
@Composable
private fun WeekCard(week: WeekProgress, tonight: LocalDay) {
    val unit = if (week.countsCool) (if (week.target == 1) "noche" else "noches") else (if (week.target == 1) "sesión" else "sesiones")
    val title = if (week.isComplete) "¡Semana completada!" else "${week.done} de ${week.target} $unit"
    val next = week.next
    val detail = if (next == null) "Has llegado al final de tu plan." else {
        val days = tonight.daysTo(next)
        val whenText = when {
            days == 0 -> "hoy"
            days == 1 -> "mañana"
            days < 7 -> "el ${next.weekdayText}"
            else -> "el ${next.longText}"
        }
        when {
            week.isComplete && week.countsCool -> "La próxima noche de COOL es $whenText."
            week.isComplete -> "Ahora toca descanso o COOL. La próxima sesión es $whenText."
            week.countsCool -> "Próxima noche de COOL: $whenText."
            else -> "Próxima sesión: $whenText."
        }
    }
    Card(Modifier.semantics(mergeDescendants = true) {}.testTag("today.week")) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(16.dp)) {
            Box(Modifier.size(76.dp), Alignment.Center) {
                SegmentRing(week.done, week.target, Modifier.size(70.dp))
                if (week.isComplete) RingCheck(28.dp) else Txt("${week.done}", Type.title2)
            }
            Column(Modifier.weight(1f), Arrangement.spacedBy(4.dp)) {
                Txt(title, Type.headline)
                Gray(detail)
            }
        }
    }
}

/** «Te avisaremos a las 23:00», con la opción de quitarlo. */
@Composable
fun LaterNotice() {
    val store = LocalApp.current.store
    val at = LocalMoment.current
    val fire = LocalData.current.pendingLater(at) ?: return
    Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Icon(Icons.Outlined.Notifications, null, Modifier.size(20.dp))
        Txt("Te avisaremos a las ${fire.timeText(at.zone)}", Type.callout, Modifier.weight(1f))
        LinkButton("Deshacer", "later.undo", "Quitar el aviso") { store.update { it.copy(later = null) } }
    }
}
