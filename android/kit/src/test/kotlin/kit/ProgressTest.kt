package com.sharifjano.masdermrf.kit

import com.sharifjano.masdermrf.kit.PlanTemplateID.*
import com.sharifjano.masdermrf.kit.SkinScale.RADIANCE
import com.sharifjano.masdermrf.kit.SkinScale.WRINKLES
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

class PlanProgressTest {
    private val lunes = LocalDay(2026, 12, 21)
    private fun plan(id: PlanTemplateID, weeks: Int? = null, done: Int = 0, start: LocalDay = lunes) = planWith(id, start, weeks, done)
    private fun progress(id: PlanTemplateID, vararg plans: Plan) = PlanProgress.of(id, plans.toList())

    @Test fun hacerTodoElPlanCierraElAnillo() {
        for (t in PlanTemplate.all) {
            assertEquals(if (t.id == INITIATION) 2 else 12, t.defaultWeeks)
            assertEquals(PlanProgress.Status.COMPLETED, progress(t.id, plan(t.id, done = t.targetSessions)).status)
            assertEquals(PlanProgress.Status.ACTIVE, progress(t.id, plan(t.id, done = t.targetSessions - 1)).status)
        }
    }

    @Test fun estados() {
        val plans = arrayOf(plan(FIRMNESS, done = 9), plan(OFFICIAL, done = 3), plan(EYE_CONTOUR))
        assertEquals(PlanProgress.Status.ACTIVE, progress(FIRMNESS, *plans).status)
        assertEquals(0.25f, progress(FIRMNESS, *plans).fraction)
        assertEquals(PlanProgress.Status.PAUSED, progress(OFFICIAL, *plans).status)
        assertEquals(PlanProgress.Status.NOT_STARTED, progress(EYE_CONTOUR, *plans).status)
        assertEquals(0f, progress(OFFICIAL).fraction)
    }

    @Test fun elCoolDeLosDiasSueltosNoLlenaElAnillo() {
        val p = plan(OFFICIAL)
        val cool = p.withStatus(SessionStatus.DONE, p.sessions.filter { !it.recipe.isFullSession }.map { it.day })
        assertEquals(0 to 48, progress(OFFICIAL, cool).let { it.done to it.coolNights })
        assertEquals(0, progress(COOL_ONLY, plan(COOL_ONLY, done = 3)).coolNights)
    }

    @Test fun volverAUnPlanSumaLoHechoYSoloPideLoQueFalta() {
        val antes = arrayOf(plan(OFFICIAL, done = 2), plan(FIRMNESS, done = 10))
        assertEquals(9, progress(FIRMNESS, *antes).remainingWeeks) // faltan 26 sesiones
        assertEquals(PlanProgress.Status.COMPLETED, progress(FIRMNESS, plan(FIRMNESS, weeks = 9, done = 26), *antes).status)
        assertNull(progress(EYE_CONTOUR, *antes).remainingWeeks)
        assertNull(progress(FIRMNESS, plan(FIRMNESS, done = 36)).remainingWeeks)
        val ini = progress(INITIATION, plan(INITIATION, done = 3), plan(INITIATION, done = 4))
        assertTrue(ini.done == 4 && ini.target == 6 && ini.remainingWeeks == null)
    }

    @Test fun repetirUnPlanCompletadoEmpiezaOtraVuelta() {
        val primera = plan(MAINTENANCE, done = 36)
        val segunda = plan(MAINTENANCE, start = lunes + 84, done = 2)
        val p = progress(MAINTENANCE, segunda, primera)
        assertTrue(p.done == 2 && p.status == PlanProgress.Status.ACTIVE && p.completedRounds == 1 && p.remainingWeeks == 12)
        assertEquals(PlanProgress.Status.COMPLETED, progress(MAINTENANCE, plan(FIRMNESS, start = lunes + 100), segunda, primera).status)
        val ini = progress(INITIATION, plan(INITIATION, done = 1), plan(INITIATION, done = 6))
        assertTrue(ini.done == 1 && ini.completedRounds == 1)
        val dos = progress(MAINTENANCE, plan(MAINTENANCE, start = lunes + 84, done = 36), primera)
        assertTrue(dos.status == PlanProgress.Status.COMPLETED && dos.completedRounds == 1)
    }

    @Test fun elDia1EsElPrimeroHechoYDuraSusSemanasCompletas() {
        assertNull(plan(OFFICIAL).dayNumber(lunes + 5))
        assertEquals(84, plan(OFFICIAL).dayCount)
        val jueves = lunes + 3
        for (id in listOf(OFFICIAL, FIRMNESS, MAINTENANCE, COOL_ONLY)) {
            val antes = plan(id)
            val p = PlanEngine.markStarted(antes, jueves, setOf(1, 3, 5))
            assertEquals(listOf(1, 8, 84), listOf(p.dayNumber(jueves), p.dayNumber(jueves + 7), p.dayCount))
            assertEquals(antes.sessions, p.sessions.take(antes.sessions.size))
            assertEquals(
                PlanTemplate.of(id).targetSessions,
                p.sessions.count { it.day >= jueves && (it.recipe.isFullSession || id == COOL_ONLY) },
            )
            assertTrue(p.sessions.isValid())
            assertEquals(p, PlanEngine.markStarted(p, jueves + 1))
        }
        assertEquals(plan(OFFICIAL).copy(startedOn = lunes), PlanEngine.markStarted(plan(OFFICIAL), lunes))
        val ini = PlanEngine.markStarted(plan(INITIATION), lunes + 2)
        assertEquals(plan(INITIATION).copy(startedOn = lunes + 2), ini)
    }

    @Test fun elPlanSeGuardaYSeLeeIgual() {
        val p = plan(ANTI_WRINKLE, done = 4)
        assertEquals(p, Json.decodeFromString<Plan>(Json.encodeToString(p)))
    }
}

class PlanClosingTest {
    private val lunes = LocalDay(2026, 9, 28)
    private fun closing(day: Int, vararg plans: Plan) = PlanClosing.of(plans.toList(), lunes + day)

    @Test fun cierres() {
        assertNull(closing(83, planWith(FIRMNESS, lunes, done = 35)))
        assertNull(closing(0))
        assertEquals(PlanClosing.Completed, closing(81, planWith(FIRMNESS, lunes, done = 36)))
        assertEquals(PlanClosing.Unfinished(5, 2), closing(84, planWith(FIRMNESS, lunes, done = 31)))
        assertEquals(PlanClosing.Unfinished(36, null), closing(84, planWith(FIRMNESS, lunes)))
        assertEquals(PlanClosing.Unfinished(2, null), closing(84, planWith(INITIATION, lunes, done = 4)))
        val bloqueado = PlanEngine.generate(FIRMNESS, lunes, eligibility = Eligibility(setOf(Contraindication.entries[0])))
        assertNull(closing(100, bloqueado))
    }

    @Test fun siguientePaso() {
        fun next(id: PlanTemplateID, goal: PlanTemplateID?) = PlanTemplate.of(id).nextStep(goal)
        assertEquals(ANTI_WRINKLE, next(INITIATION, ANTI_WRINKLE))
        assertEquals(OFFICIAL, next(INITIATION, null))
        assertEquals(MAINTENANCE, next(FIRMNESS, ANTI_WRINKLE))
        assertEquals(MAINTENANCE, next(MAINTENANCE, null))
        assertEquals(COOL_ONLY, next(COOL_ONLY, FIRMNESS))
    }
}

class SkinJourneyTest {
    private val lunes = LocalDay(2026, 9, 28)
    private fun record(day: Int, a: Int, b: Int) = SkinRecord(lunes + day, mapOf(FIRMNESS_SCALE to a, RADIANCE to b))
    private fun journey(plans: List<Plan>, records: List<SkinRecord>, day: Int) = SkinJourney.of(plans, records, lunes + day)!!
    private fun firmeza(done: Int = 0) = listOf(planWith(PlanTemplateID.FIRMNESS, lunes, done = done))

    @Test fun cadaPlanPreguntaPorSuObjetivoYLuminosidad() {
        for (t in PlanTemplate.all) assertTrue(t.skinScales.size == 2 && t.skinScales.last() == RADIANCE)
        assertEquals(WRINKLES, PlanTemplate.of(ANTI_WRINKLE).skinScales.first())
    }

    @Test fun preguntaElDia1YEnLasSemanas4y8() {
        val p = firmeza(1)
        val inicio = listOf(record(0, 2, 3))
        assertEquals(0, journey(firmeza(), emptyList(), 0).pendingReview(null))
        assertNull(journey(p, inicio, 27).pendingReview(null))
        assertEquals(4, journey(p, inicio, 28).pendingReview(null))
        assertNull(journey(p, inicio, 28).pendingReview(4))
        assertEquals(8, journey(p, inicio, 56).pendingReview(4))
        assertNull(journey(p, inicio + record(57, 3, 3), 60).pendingReview(null))
        assertEquals(12, journey(p, inicio, 84).pendingReview(null))
        assertNull(journey(listOf(planWith(INITIATION, lunes, done = 1)), emptyList(), 3).pendingReview(null))
    }

    @Test fun compararConElPuntoDePartida() {
        val j = journey(firmeza(23), listOf(record(0, 1, 1), record(0, 2, 3), record(56, 4, 3)), 56)
        assertTrue(j.canCompare && j.baselineIsDayOne && j.completedWeeks == 8 && j.nextReviewWeek == 12)
        assertEquals(listOf(SkinJourney.Change(FIRMNESS_SCALE, 2, 4), SkinJourney.Change(RADIANCE, 3, 3)), j.changes)
        val sin = journey(firmeza(23), listOf(record(56, 3, 4)), 56)
        assertTrue(!sin.canCompare && !sin.baselineIsDayOne && sin.changes.all { it.before == null })
        val fin = journey(firmeza(36), listOf(record(56, 3, 4), record(83, 4, 4)), 83)
        assertTrue(fin.canCompare && !fin.baselineIsDayOne)
    }

    @Test fun registrosDeOtrosPlanes() {
        val arrugas = journey(listOf(planWith(ANTI_WRINKLE, lunes)), listOf(record(-1, 4, 4)), 0)
        assertTrue(arrugas.baseline == null && arrugas.pendingReview(null) == 0)
        val m = listOf(planWith(MAINTENANCE, lunes))
        assertNull(journey(m, listOf(record(-1, 4, 4)), 0).pendingReview(null))
        assertEquals(0, journey(m, listOf(record(-30, 4, 4)), 0).pendingReview(null))
    }

    @Test fun alRetomarUnPlanSigueConSuPuntoDePartida() {
        val plans = listOf(planWith(PlanTemplateID.FIRMNESS, lunes + 84, weeks = 2, done = 1)) + firmeza(31)
        val j = journey(plans, listOf(record(0, 2, 2), record(84, 4, 4)), 90)
        assertEquals(lunes, j.baseline?.day)
        assertEquals(10, j.completedWeeks)
        assertNull(j.pendingReview(null))
    }

    @Test fun laValoracionFinalSePideUnaVez() {
        assertTrue(journey(firmeza(36), listOf(record(0, 2, 2), record(56, 3, 3)), 81).needsFinalRecord)
        assertFalse(journey(firmeza(36), listOf(record(0, 2, 2), record(81, 3, 3)), 120).needsFinalRecord)
        assertFalse(journey(listOf(planWith(INITIATION, lunes, done = 6)), emptyList(), 12).needsFinalRecord)
    }

    private companion object { val FIRMNESS_SCALE = SkinScale.FIRMNESS }
}

class WeekProgressTest {
    private val lunes = LocalDay(2026, 12, 21)
    private fun plan(id: PlanTemplateID = OFFICIAL, start: Int = 0) = PlanEngine.generate(id, lunes + start, weekdays = setOf(1, 3, 5))
    private fun hechas(vararg d: Int) = d.map { PerformedSession(lunes + it, true) }
    private fun cool(vararg d: Int) = d.map { PerformedSession(lunes + it, false) }

    @Test fun tresSesionesCierranLaSemana() {
        assertEquals(WeekProgress(0, 3, lunes, false), WeekProgress.of(plan(), emptyList(), lunes))
        assertEquals(WeekProgress(1, 3, lunes + 2, false), WeekProgress.of(plan(), hechas(0), lunes))
        val tres = WeekProgress.of(plan(), hechas(0, 2, 4), lunes + 5)
        assertTrue(tres.isComplete && tres.target == 3 && tres.next == lunes + 7)
        assertEquals(WeekProgress(0, 3, lunes + 7, false), WeekProgress.of(plan(), hechas(0, 2, 4), lunes + 7))
        assertEquals(0, WeekProgress.of(plan(), cool(1), lunes + 1).done)
    }

    @Test fun aplazadasPrimeraSemanaYPausa() {
        assertEquals(3, WeekProgress.of(plan(), hechas(0, 2), lunes + 6).target)
        val aplazada = PlanEngine.postpone(lunes + 4, lunes + 7, plan())!!
        assertEquals(2 to 3, WeekProgress.of(aplazada, hechas(0, 2), lunes + 5).let { it.done to it.target })
        assertEquals(3, WeekProgress.of(PlanEngine.postpone(lunes, lunes + 1, plan())!!, emptyList(), lunes + 1).target)
        assertEquals(1, WeekProgress.of(plan(start = 3), emptyList(), lunes + 3).target)
        assertEquals(0, WeekProgress.of(plan(start = 5), emptyList(), lunes + 5).target)
        assertTrue(WeekProgress.of(PlanEngine.pauseForIrritation(lunes + 1, plan(), 6), hechas(0), lunes + 1).isComplete)
    }

    @Test fun cambiarDePlanYSoloCool() {
        val w = WeekProgress.of(plan(PlanTemplateID.FIRMNESS, 3), hechas(0, 2), lunes + 3)
        assertEquals(2 to 3, w.done to w.target)
        assertEquals(WeekProgress(2, 7, lunes + 2, true), WeekProgress.of(plan(COOL_ONLY), cool(0, 1), lunes + 1))
    }
}
