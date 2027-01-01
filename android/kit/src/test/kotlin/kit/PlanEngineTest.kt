package com.sharifjano.masdermrf.kit

import com.sharifjano.masdermrf.kit.DeviceFunction.*
import com.sharifjano.masdermrf.kit.PlanTemplateID.*
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDateTime
import java.time.ZoneId

internal fun List<ScheduledSession>.isValid() = RuleValidator.validate(this).isEmpty()
internal fun Plan.functions(day: LocalDay) = session(day)?.recipe?.blocks?.map { it.function }
internal fun Plan.withStatus(status: SessionStatus, day: LocalDay) = withStatus(status, listOf(day))
internal fun Plan.withStatus(status: SessionStatus, days: List<LocalDay>) =
    copy(sessions = sessions.map { if (it.day in days) it.copy(status = status) else it })

/** Las [done] primeras sesiones que cuentan, hechas. */
internal fun planWith(id: PlanTemplateID, start: LocalDay, weeks: Int? = null, done: Int = 0): Plan {
    val plan = PlanEngine.generate(id, start, weeks, setOf(1, 3, 5))
    val days = plan.sessions.filter { it.recipe.isFullSession || id == COOL_ONLY }.take(done).map { it.day }
    return plan.withStatus(SessionStatus.DONE, days).copy(startedOn = if (done > 0) start else null)
}

class PlanEngineTest {
    private val lunes = LocalDay(2026, 12, 14)

    @Test fun diaDeLaSemana() {
        assertEquals(1, lunes.isoWeekday)
        assertEquals(7, (lunes + 6).isoWeekday)
        assertEquals("2026-12-14", lunes.toString())
        assertEquals(0, LocalDay(2001, 1, 1).ordinal)
    }

    @Test fun ningunPlanRompeElManual() {
        for (id in PlanTemplateID.entries) for (d in 0..6) for (level in 1..3) for (days in SessionWeekdays.allValid + listOf(null, (1..7).toSet())) {
            val plan = PlanEngine.generate(id, lunes + d, weekdays = days, level = level)
            assertTrue("$id $d $days", plan.sessions.isValid())
            assertEquals(plan.sessions.size, plan.sessions.map { it.day }.toSet().size)
        }
    }

    @Test fun oficialSigueLaTablaDelManual() {
        val plan = PlanEngine.generate(OFFICIAL, lunes, weeks = 4)
        assertEquals(28, plan.sessions.size)
        assertEquals(12, plan.fullSessionCount)
        val movido = PlanEngine.generate(OFFICIAL, lunes, weekdays = setOf(2, 4, 6))
        for (week in 0..3) for (d in 0..6) {
            val expected = if (week % 2 == 0) "A" else "B"
            assertEquals(if (d in listOf(0, 2, 4)) expected else "COOL", plan.session(lunes + week * 7 + d)?.recipe?.id)
            assertEquals(if (d in listOf(1, 3, 5)) expected else "COOL", movido.session(lunes + week * 7 + d)?.recipe?.id)
        }
    }

    @Test fun iniciacionSigueLasDosSemanasDeCristinaEnNivel1() {
        val plan = PlanEngine.generate(INITIATION, lunes, level = 3)
        assertTrue(plan.sessions.flatMap { it.recipe.blocks }.mapNotNull { it.level }.all { it == 1 })
        assertEquals(lunes + 13, plan.end)
        assertEquals(6, plan.fullSessionCount)
        val expected = mapOf(
            0 to listOf(CLEAN, COOL), 1 to listOf(COOL), 2 to listOf(IMPORT, COOL), 3 to null, 4 to listOf(RF, COOL),
            5 to listOf(COOL), 6 to null, 7 to listOf(CLEAN, EMS, COOL), 9 to listOf(IMPORT, RF, COOL), 11 to listOf(EYE, JAW, COOL),
        )
        expected.forEach { (d, f) -> assertEquals("día $d", f, plan.functions(lunes + d)) }
    }

    @Test fun iniciacionEmpiezaElLunesSiguiente() {
        val plan = PlanEngine.generate(INITIATION, lunes + 3)
        assertEquals("COOL", plan.session(lunes + 3)?.recipe?.id)
        assertEquals(listOf(CLEAN, COOL), plan.functions(lunes + 7))
        assertEquals(lunes + 20, plan.end)
        assertEquals(6, plan.fullSessionCount)
    }

    @Test fun iniciacionEnMartesJuevesYSabado() {
        val plan = PlanEngine.generate(INITIATION, lunes, weekdays = setOf(2, 4, 6))
        assertEquals(
            listOf(listOf(COOL), listOf(CLEAN, COOL), listOf(IMPORT, COOL), listOf(RF, COOL), null),
            listOf(0, 1, 3, 5, 6).map { plan.functions(lunes + it) },
        )
        assertEquals(6, plan.fullSessionCount)
    }

    @Test fun rutinasDeObjetivo() {
        for (id in listOf(ANTI_WRINKLE, FIRMNESS, OVAL_AND_NECK, EYE_CONTOUR)) {
            val plan = PlanEngine.generate(id, lunes, weekdays = setOf(2, 4)) // No válidos: se ignoran.
            assertEquals(lunes + 83, plan.end)
            assertEquals(8..12, PlanTemplate.of(id).recommendedWeeks)
            for (d in 0..27) assertEquals("$id $d", d % 7 in listOf(0, 2, 4), plan.session(lunes + d)?.recipe?.isFullSession)
        }
        val arrugas = PlanEngine.generate(ANTI_WRINKLE, lunes)
        assertEquals(listOf(IMPORT, RF, EMS, COOL), arrugas.functions(lunes))
        assertEquals(listOf(RF, EYE, EMS, JAW, COOL), arrugas.functions(lunes + 2))
        assertEquals(listOf(RF, EYE, EMS, COOL), arrugas.functions(lunes + 4))
        assertEquals(listOf(JAW, RF, EMS, IMPORT, COOL), PlanEngine.generate(OVAL_AND_NECK, lunes).functions(lunes))
        val movido = PlanEngine.generate(ANTI_WRINKLE, lunes, weekdays = setOf(2, 4, 6))
        for (d in listOf(0, 2, 4)) assertEquals(arrugas.functions(lunes + d), movido.functions(lunes + d + 1))
        assertEquals(listOf(COOL), movido.functions(lunes))
    }

    @Test fun mantenimientoYSoloCool() {
        val m = PlanEngine.generate(MAINTENANCE, lunes)
        assertEquals(36, m.fullSessionCount)
        assertEquals(setOf(1, 3, 5), m.sessions.filter { it.recipe.isFullSession }.map { it.day.isoWeekday }.toSet())
        assertEquals(listOf("A", "B", "A"), m.sessions.filter { it.recipe.isFullSession }.take(3).map { it.recipe.id })
        val cool = PlanEngine.generate(COOL_ONLY, lunes)
        assertEquals(0, cool.fullSessionCount)
        assertEquals(84, cool.sessions.size)
    }

    @Test fun bloqueos() {
        val e = Eligibility(contraindications = setOf(Contraindication.IMPLANTED_MEDICAL_DEVICE))
        assertTrue(PlanEngine.generate(OFFICIAL, lunes, eligibility = e).sessions.isEmpty())
        val tras = PlanEngine.generate(OFFICIAL, lunes, weeks = 8, eligibility = Eligibility(lastAestheticProcedure = lunes))
        assertEquals(LocalDay(2027, 1, 14), tras.sessions.first().day)
    }

    @Test fun saltarseUnaNocheRecolocaEnOrden() {
        val plan = PlanEngine.generate(OFFICIAL, lunes)
        val after = PlanEngine.skip(lunes, plan)
        assertEquals(SessionStatus.SKIPPED, after.session(lunes)?.status)
        assertTrue(after.sessions.isValid())
        assertEquals(plan.fullSessionCount, after.sessions.count { it.isPendingFull })
        assertEquals(listOf("A", "A", "A", "B"), listOf(2, 4, 7, 9).map { after.session(lunes + it)?.recipe?.id })
    }

    @Test fun irritacionPasaASoloCool() {
        val after = PlanEngine.pauseForIrritation(lunes, PlanEngine.generate(OFFICIAL, lunes))
        for (d in 0..2) assertEquals(SessionRecipe.coolOnly, after.session(lunes + d)?.recipe)
        assertTrue(after.session(lunes + 4)!!.recipe.isFullSession)
        assertTrue(after.sessions.isValid())
    }

    @Test fun cambiarDiasConElPlanEmpezado() {
        val plan = PlanEngine.generate(FIRMNESS, lunes).withStatus(SessionStatus.DONE, lunes)
        for (hoy in listOf(lunes, lunes + 1)) {
            val after = PlanEngine.changeWeekdays(setOf(2, 4, 6), plan, hoy)
            assertEquals(SessionStatus.DONE, after.session(lunes)?.status)
            assertEquals(plan.start to plan.end, after.start to after.end)
            // El martes iría justo después de la sesión del lunes: pasa a COOL.
            assertEquals(
                listOf(false, true, false, true),
                listOf(1, 3, 4, 8).map { after.session(lunes + it)!!.recipe.isFullSession },
            )
            assertTrue(after.sessions.isValid())
            assertEquals(1, PlanProgress.of(FIRMNESS, listOf(after)).done)
        }
        val pendiente = PlanEngine.changeWeekdays(setOf(2, 4, 6), PlanEngine.generate(OFFICIAL, lunes), lunes)
        assertEquals(SessionRecipe.coolOnly, pendiente.session(lunes)?.recipe)
        assertTrue(pendiente.session(lunes + 1)!!.recipe.isFullSession)
    }
}

class CatchUpTest {
    private val lunes = LocalDay(2026, 12, 21)
    private val martes = lunes + 1
    private val miercoles = lunes + 2
    private val plan = PlanEngine.generate(OFFICIAL, lunes)

    @Test fun hastaLasCuatroCuentaLaNocheAnterior() {
        val madrid = ZoneId.of("Europe/Madrid")
        fun night(h: Int, m: Int) = LocalDay.night(LocalDateTime.of(2026, 12, 22, h, m).atZone(madrid).toInstant(), madrid)
        assertEquals(listOf(lunes, lunes, martes, martes), listOf(night(0, 0), night(3, 59), night(4, 0), night(23, 59)))
    }

    @Test fun hacerlaEnSuNocheNoMueveNada() =
        assertEquals(plan.withStatus(SessionStatus.DONE, lunes), PlanEngine.complete(lunes, lunes, plan))

    @Test fun recuperarElMartesDejaElMiercolesEnCoolYCorreElResto() {
        val after = PlanEngine.complete(lunes, martes, plan)
        assertEquals(SessionStatus.DONE, after.session(lunes)?.status)
        assertEquals(SessionStatus.SKIPPED, after.session(martes)?.status)
        assertEquals(ScheduledSession(miercoles, SessionRecipe.coolOnly), after.session(miercoles))
        assertEquals(plan.session(miercoles)?.recipe, after.session(lunes + 4)?.recipe)
        assertTrue(after.sessions.isValid())
    }

    @Test fun recuperarEnUnaNocheDeSesionCorreLaDeEsaNoche() {
        val after = PlanEngine.complete(lunes, miercoles, plan)
        assertEquals(SessionStatus.SKIPPED, after.session(miercoles)?.status)
        assertEquals(plan.session(miercoles)?.recipe, after.session(lunes + 4)?.recipe)
        assertTrue(after.sessions.isValid())
    }

    /** Recuperar cualquier sesión cualquier noche posterior nunca deja dos noches seguidas de verdad. */
    @Test fun elPlanRestanteRespetaElDescansoReal() {
        for (t in PlanTemplate.all) {
            val p = PlanEngine.generate(t.id, lunes)
            for (s in p.sessions.take(14).filter { it.recipe.isFullSession }) for (delay in 1..7) {
                val noche = s.day + delay
                val after = PlanEngine.complete(s.day, noche, p)
                assertTrue(after.sessions.isValid())
                after.sessions.filter { it.day > noche && it.day <= noche + 2 && it.isPlanned }.forEach {
                    assertNull(RuleValidator.blocksPerforming(it.recipe, it.day, listOf(PerformedSession(noche, true))))
                }
            }
        }
    }

    @Test fun noDejaRecuperarSinDescanso() {
        val a = SessionRecipe.officialA
        val ayer = listOf(PerformedSession(lunes, true))
        assertEquals(RuleViolation.FullSessionsOnConsecutiveDays(lunes, martes), RuleValidator.blocksPerforming(a, martes, ayer))
        assertNull(RuleValidator.blocksPerforming(a, miercoles, ayer))
        assertNull(RuleValidator.blocksPerforming(SessionRecipe.coolOnly, martes, ayer))
        assertEquals(RuleViolation.MoreThanOneSessionPerDay(lunes), RuleValidator.blocksPerforming(SessionRecipe.coolOnly, lunes, ayer))
        assertEquals(
            RuleViolation.BlockedByContraindication,
            RuleValidator.blocksPerforming(a, martes, emptyList(), Eligibility(setOf(Contraindication.SYSTEMIC_DISEASE))),
        )
    }

    @Test fun sesionesPendientesSoloCompletasYRecientes() {
        assertTrue(PlanEngine.missedSessions(PlanEngine.skip(lunes, plan), miercoles).isEmpty())
        assertTrue(PlanEngine.missedSessions(plan, lunes).isEmpty())
        assertEquals(listOf(miercoles, lunes), PlanEngine.missedSessions(plan, lunes + 3).map { it.day })
        assertEquals(listOf(lunes + 7, lunes + 4, miercoles), PlanEngine.missedSessions(plan, lunes + 8).map { it.day })
    }
}

class PostponeTest {
    private val lunes = LocalDay(2026, 12, 21)
    private val martes = lunes + 1
    private val miercoles = lunes + 2
    private val viernes = lunes + 4
    private val plan = PlanEngine.generate(OFFICIAL, lunes)

    @Test fun aMananaCorreLaQueQuedaPegada() {
        val after = PlanEngine.postpone(lunes, martes, plan)!!
        assertEquals(SessionStatus.SKIPPED, after.session(lunes)?.status)
        assertEquals(ScheduledSession(martes, plan.session(lunes)!!.recipe), after.session(martes))
        assertEquals(SessionRecipe.coolOnly, after.session(miercoles)?.recipe)
        assertEquals(plan.session(miercoles)?.recipe, after.session(viernes)?.recipe)
        assertTrue(after.sessions.isValid())
    }

    @Test fun aUnaNocheDeSesionOALibre() {
        assertEquals(PlanEngine.skip(lunes, plan), PlanEngine.postpone(lunes, miercoles, plan))
        // El domingo 27 está a dos noches del viernes, pero el lunes 28 queda pegado.
        val after = PlanEngine.postpone(lunes, lunes + 6, plan)!!
        assertEquals(plan.session(miercoles), after.session(miercoles))
        assertEquals(plan.session(viernes), after.session(viernes))
        assertEquals(plan.session(lunes)?.recipe, after.session(lunes + 6)?.recipe)
        assertEquals(SessionRecipe.coolOnly, after.session(lunes + 7)?.recipe)
    }

    @Test fun nochesQueNoSePuedenElegir() {
        assertNull(PlanEngine.postpone(lunes, lunes + 3, plan))
        assertNull(PlanEngine.postpone(miercoles, miercoles, plan))
        assertNull(PlanEngine.postpone(miercoles, martes, plan))
        assertNull(PlanEngine.postpone(lunes, plan.end + 1, plan))
        assertNull("solo COOL no se mueve", PlanEngine.postpone(martes, miercoles, plan))
        assertTrue(PlanEngine.postponeNights(lunes, plan.withStatus(SessionStatus.DONE, lunes)).isEmpty())
        assertEquals(listOf(martes, miercoles, viernes, lunes + 6, lunes + 7), PlanEngine.postponeNights(lunes, plan, within = 7))
    }

    @Test fun respetaElBloqueoPorIntervencionEstetica() {
        val e = Eligibility(lastAestheticProcedure = LocalDay(2026, 11, 23)) // Bloqueado hasta el 23 de diciembre.
        assertNull(PlanEngine.postpone(lunes, martes, plan, e))
        assertNotNull(PlanEngine.postpone(lunes, miercoles, plan, e))
    }

    @Test fun proximoDiaQueToca() {
        assertEquals(miercoles, PlanEngine.nextNightAfterSkipping(lunes, plan))
        assertNull(PlanEngine.nextNightAfterSkipping(lunes, plan.copy(sessions = plan.sessions.take(1), end = lunes)))
    }

    /** Ninguna noche ofrecida, en ningún plan, rompe el manual ni pierde lo que se pospone. */
    @Test fun todasLasNochesOfrecidasRespetanElManual() {
        for (t in PlanTemplate.all) {
            val p = PlanEngine.generate(t.id, lunes)
            for (s in p.sessions.filter { it.recipe.isFullSession }) {
                PlanEngine.nextNightAfterSkipping(s.day, p)?.let {
                    assertEquals(PlanEngine.skip(s.day, p), PlanEngine.postpone(s.day, it, p))
                }
                for (night in PlanEngine.postponeNights(s.day, p)) {
                    val after = PlanEngine.postpone(s.day, night, p)!!
                    assertTrue(after.sessions.isValid())
                    assertEquals(s.recipe, after.session(night)?.recipe)
                    assertEquals(after.sessions.size, after.sessions.map { it.day }.toSet().size)
                }
            }
        }
    }

    @Test fun deshacerSoloSiNoHaCambiadoNada() {
        val after = PlanEngine.postpone(lunes, martes, plan)!!
        val undo = PostponeUndo(lunes, martes, plan, after, lunes)
        assertEquals(plan, undo.restored(after, lunes))
        assertNull(undo.restored(after, martes))
        assertNull(undo.restored(after.withStatus(SessionStatus.DONE, martes), lunes))
        assertFalse(undo.losesSession)
        val corto = plan.copy(end = viernes, sessions = plan.sessions.filter { it.day <= viernes })
        assertTrue(PostponeUndo(lunes, martes, corto, PlanEngine.postpone(lunes, martes, corto)!!, lunes).losesSession)
    }
}
