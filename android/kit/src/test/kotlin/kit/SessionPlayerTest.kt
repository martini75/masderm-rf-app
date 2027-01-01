package com.sharifjano.masdermrf.kit

import com.sharifjano.masdermrf.kit.DeviceFunction.*
import com.sharifjano.masdermrf.kit.PlayerEvent.*
import com.sharifjano.masdermrf.kit.SessionAlert.Kind
import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId

/** El reproductor es inmutable: aquí se guarda el último estado para escribir las pruebas paso a paso. */
private class Live(recipe: SessionRecipe) {
    var p = SessionPlayer(recipe)
    fun run(step: SessionPlayer.() -> SessionPlayer.Step): List<PlayerEvent> = p.step().also { p = it.player }.events
}

private val madrid = ZoneId.of("Europe/Madrid")
private fun at(day: Int, h: Int, m: Int = 0): Instant = LocalDateTime.of(2026, 12, day, h, m).atZone(madrid).toInstant()

class SessionPlayerTest {
    @Test fun flujoCompletoDeLaSesionA() {
        val s = Live(SessionRecipe.officialA)
        assertEquals(listOf(FunctionStarted(RF, 0)), s.run { start(0.0) })
        assertTrue(s.run { update(119.0) }.isEmpty())
        assertEquals(listOf(HalfwayBeep(RF)), s.run { update(120.0) })
        assertTrue(s.run { update(200.0) }.isEmpty())
        assertEquals(listOf(FunctionFinished(RF, EYE)), s.run { update(240.0) })
        assertEquals(PlayerStage.AWAITING_BUTTON to 1, s.p.stage to s.p.index)
        assertEquals(50.0, s.p.remaining(250.0), 0.0)
        assertEquals(listOf(FunctionStarted(EYE, 1)), s.run { confirmNextFunction(250.0) })
        assertEquals(listOf(HalfwayBeep(EYE), FunctionFinished(EYE, EMS)), s.run { update(490.0) })
    }

    @Test fun seApagaSolaSiNoSePulsaEnUnMinuto() {
        val s = Live(SessionRecipe.officialB)
        s.run { start(0.0) }
        s.run { update(240.0) }
        assertTrue(s.run { update(299.0) }.isEmpty())
        assertEquals(listOf(DeviceAutoOff), s.run { update(300.0) })
        assertEquals(PlayerStage.DEVICE_OFF, s.p.stage)
        assertEquals(listOf(FunctionStarted(IMPORT, 1)), s.run { confirmNextFunction(400.0) })
    }

    @Test fun vueltaDeSegundoPlanoProcesaTodoLoPendiente() {
        val s = Live(SessionRecipe.officialA)
        s.run { start(0.0) }
        assertEquals(listOf(HalfwayBeep(RF), FunctionFinished(RF, EYE), DeviceAutoOff), s.run { update(1000.0) })
        val cool = Live(SessionRecipe.coolOnly)
        cool.run { start(0.0) }
        assertEquals(listOf(HalfwayBeep(COOL), SessionFinished), cool.run { update(240.0) })
    }

    @Test fun pausaEntreFunciones() {
        val s = Live(SessionRecipe.officialA)
        assertTrue(s.run { pause(0.0) }.isEmpty())
        s.run { start(0.0) }
        assertTrue("el aparato no tiene pausa", s.run { pause(100.0) }.isEmpty())
        assertTrue(s.run { resume(110.0) }.isEmpty())
        s.run { update(240.0) }
        assertEquals(listOf(Paused(EYE)), s.run { pause(250.0) })
        assertTrue(s.run { update(5000.0) }.isEmpty())
        assertEquals(EYE, s.p.currentBlock?.function)
        assertTrue(s.p.upcomingAlerts(5000.0).isEmpty())
        assertEquals(listOf(FunctionStarted(EYE, 1)), s.run { resume(5000.0) })
        assertEquals(240.0, s.p.remaining(5000.0), 0.0)
        s.run { update(5300.0) }
        assertEquals(PlayerStage.DEVICE_OFF, s.p.stage)
        assertEquals(listOf(Paused(EMS)), s.run { pause(5310.0) })
    }

    @Test fun instruccionesDelBotonYBateria() {
        assertTrue("parpadeando" in SessionPlayer.buttonInstruction(RF, EYE))
        assertTrue("hasta que se ilumine RF" in SessionPlayer.buttonInstruction(RF, RF))
        assertEquals(6, BatteryEstimate(0).remainingSessions)
        assertTrue(BatteryEstimate(6 * 1200).shouldCharge)
    }

    @Test fun avisos() {
        val s = Live(SessionRecipe.officialA)
        assertTrue(s.p.upcomingAlerts(0.0).isEmpty())
        s.run { start(0.0) }
        val a = s.p.upcomingAlerts(0.0)
        assertEquals(listOf(Kind.HALFWAY, Kind.FUNCTION_FINISHED, Kind.DEVICE_AUTO_OFF), a.map { it.kind })
        assertEquals(listOf(120.0, 240.0, 300.0), a.map { it.at })
        assertEquals(SessionPlayer.buttonInstruction(RF, EYE), a[1].body)
        assertEquals(listOf(Kind.FUNCTION_FINISHED, Kind.DEVICE_AUTO_OFF), s.p.upcomingAlerts(150.0).map { it.kind })
        assertEquals(240.0, s.p.countdownEnd)
        s.run { update(240.0) }
        assertEquals(listOf(Kind.DEVICE_AUTO_OFF), s.p.upcomingAlerts(250.0).map { it.kind })
        assertEquals(300.0, s.p.countdownEnd)
        val cool = Live(SessionRecipe.coolOnly)
        cool.run { start(0.0) }
        assertEquals(listOf(Kind.HALFWAY, Kind.SESSION_FINISHED), cool.p.upcomingAlerts(0.0).map { it.kind })
    }
}

class InterruptedSessionTest {
    /** Todas las funciones completas salvo la última, que se corta a los [cut] segundos. */
    private fun almostDone(cut: Double): Pair<Live, Double> {
        val s = Live(SessionRecipe.officialA)
        s.run { start(0.0) }
        for (i in 1..4) {
            s.run { update(i * 240.0) }
            s.run { confirmNextFunction(i * 240.0) }
        }
        assertEquals(Paused(COOL), s.run { interrupt(960 + cut) }.last())
        return s to 960 + cut
    }

    @Test fun apagadoAlFinalConservaTodoYAlSeguirSoloCorreLoQueFaltaba() {
        val (s, now) = almostDone(200.0)
        val esperado = listOf(240, 240, 240, 240, 200)
        assertEquals(esperado, s.p.appliedBlocks(now + 5000).map { it.seconds })
        assertEquals(esperado, s.p.finish(now + 5000).appliedBlocks(now + 9000).map { it.seconds })
        s.run { resume(now + 600) }
        assertEquals(40.0, s.p.remaining(now + 600), 0.0)
        assertTrue(s.run { update(now + 639) }.isEmpty())
        assertEquals(listOf(SessionFinished), s.run { update(now + 640) })
        assertEquals(1200, s.p.appliedBlocks(now + 640).sumOf { it.seconds })
    }

    @Test fun variosCortesNuncaPasanDelLimiteDeRadiofrecuencia() {
        val s = Live(SessionRecipe.officialA)
        s.run { start(0.0) }
        var now = 0.0
        while (s.p.stage != PlayerStage.FINISHED) {
            now += 70
            s.run { interrupt(now) }
            now += 30
            s.run { resume(now) }
        }
        assertEquals(480, s.p.appliedBlocks(now).filter { it.function.usesRadiofrequency }.sumOf { it.seconds })
    }

    /** Al volver a encenderlo, el aparato cuenta otros 4 minutos: hay que apagarlo antes. */
    @Test fun trasUnaContinuacionHayQueApagarElAparato() {
        val s = Live(SessionRecipe.officialA)
        s.run { start(0.0) }
        s.run { interrupt(180.0) }
        s.run { resume(300.0) }
        assertTrue(s.p.mustTurnOffAfterCurrentBlock)
        val alerts = s.p.upcomingAlerts(300.0)
        assertEquals(listOf(Kind.FUNCTION_FINISHED to 360.0), alerts.map { it.kind to it.at })
        assertTrue("apaga" in alerts[0].title)
        assertEquals(listOf(FunctionFinished(RF, EYE)), s.run { update(360.0) })
        assertEquals(PlayerStage.PAUSED to 1, s.p.stage to s.p.index)
        assertEquals(240.0, s.p.remaining(400.0), 0.0)
        s.run { resume(400.0) }
        assertFalse(s.p.mustTurnOffAfterCurrentBlock)
    }

    @Test fun terminarAMedias() {
        val s = Live(SessionRecipe.officialA)
        s.run { start(0.0) }
        assertEquals(listOf(AppliedBlock(RF, 90)), s.p.finish(90.0).appliedBlocks(500.0))
    }

    private fun snapshot(from: Instant, steps: Live.() -> Unit = {}) =
        SessionSnapshot(from.toEpochMilli(), LocalDay(2026, 12, 21), Live(SessionRecipe.officialA).apply(steps).p)

    @Test fun seGuardaYSeRecuperaIgual() {
        val s = snapshot(at(22, 1)) { run { start(0.0) }; run { interrupt(100.0) } }
        assertEquals(s, Json.decodeFromString<SessionSnapshot>(Json.encodeToString(s)))
    }

    @Test fun siLaAppSeCierraLaFuncionEnMarchaCuentaEntera() {
        val s = snapshot(at(21, 22)) { run { start(0.0) } }
        assertEquals(listOf(120), s.appliedBlocks(at(21, 22, 2)).map { it.seconds })
        assertEquals(listOf(240), s.appliedBlocks(at(21, 23)).map { it.seconds })
        assertEquals(PlayerStage.DEVICE_OFF, s.updated(at(21, 23)).player.stage)
    }

    @Test fun soloSeRetomaLaMismaNoche() {
        assertTrue(snapshot(at(21, 21)).canResume(at(22, 3, 59), madrid))
        assertFalse(snapshot(at(21, 21)).canResume(at(22, 4), madrid))
        assertTrue(snapshot(at(22, 3, 50)).canResume(at(22, 4, 10), madrid))
        assertFalse(snapshot(at(22, 3, 50)).canResume(at(22, 21), madrid))
    }

    @Test fun aMediasCuentaParaElDescanso() {
        val hecha = snapshot(at(22, 1)) { run { start(0.0) }; run { interrupt(60.0) } }.performed(at(22, 9), madrid)
        val lunes = LocalDay(2026, 12, 21)
        assertEquals(PerformedSession(lunes, true), hecha)
        assertNotNull(RuleValidator.blocksPerforming(SessionRecipe.officialA, lunes + 1, listOf(hecha)))
        assertNull(RuleValidator.blocksPerforming(SessionRecipe.officialA, lunes + 2, listOf(hecha)))
    }
}

class RemindersTest {
    private val lunes = LocalDay(2026, 12, 14)
    private fun plan(vararg s: ScheduledSession) = Plan(PlanTemplateID.OFFICIAL, lunes, lunes + 27, s.toList())
    private fun requests(p: Plan?, hour: Int, now: Instant, minute: Int = 0, postponed: LocalDay? = null) =
        ReminderPlanner.requests(p, hour, minute, now, madrid, postponed)

    @Test fun unAvisoPorSesionALaHoraElegida() {
        val p = plan(ScheduledSession(lunes, SessionRecipe.officialA), ScheduledSession(lunes + 1, SessionRecipe.coolOnly))
        assertEquals(listOf(at(14, 21, 30), at(15, 21, 30)), requests(p, 21, at(14, 8), 30).map { it.fireAt })
        assertEquals(listOf(lunes + 1), requests(p, 21, at(14, 18), postponed = lunes).map { it.day })
        assertTrue(requests(null, 21, at(14, 8)).isEmpty())
        val (title, body) = ReminderPlanner.text(SessionRecipe.officialA)
        assertEquals("Hoy toca la Sesión A", title)
        assertEquals("RF, EYE, EMS, JAW y COOL · 20 min. Ten el aparato cargado y la cara limpia.", body)
        assertEquals("Hoy toca solo COOL", ReminderPlanner.text(SessionRecipe.coolOnly).first)
    }

    @Test fun saltaHechasSaltadasYPasadas() {
        val p = plan(
            ScheduledSession(lunes - 2, SessionRecipe.officialA),
            ScheduledSession(lunes, SessionRecipe.officialB),
            ScheduledSession(lunes + 2, SessionRecipe.officialA, SessionStatus.DONE),
            ScheduledSession(lunes + 4, SessionRecipe.officialB, SessionStatus.SKIPPED),
            ScheduledSession(lunes + 6, SessionRecipe.officialA),
        )
        assertEquals(listOf(lunes + 6), requests(p, 21, at(14, 22)).map { it.day })
        val muchos = plan(*(0..199).map { ScheduledSession(lunes + it, SessionRecipe.coolOnly) }.toTypedArray())
        assertEquals(ReminderPlanner.MAX_PENDING, requests(muchos, 21, at(14, 8)).size)
    }

    @Test fun avisoDeMadrugadaEsDeLaNocheAnterior() {
        val r = requests(plan(ScheduledSession(lunes, SessionRecipe.officialA)), 0, at(15, 0, 10), 30)
        assertEquals(listOf(ReminderRequest(lunes, at(15, 0, 30))), r)
    }

    @Test fun masTardeHoyLlegaHastaLasCuatro() {
        fun later(h: Int, m: Int, now: Instant) = LaterTonight.at(h, m, now, madrid)
        assertEquals(at(14, 23, 15), later(23, 15, at(14, 21)))
        assertEquals(at(15, 0, 30), later(0, 30, at(14, 21)))
        assertNull(later(4, 0, at(14, 21)))
        assertNull(later(20, 0, at(14, 21)))
        assertEquals(at(15, 1), later(1, 0, at(15, 0, 30)))
        assertNull(later(21, 0, at(15, 0, 30)))
        assertEquals(at(14, 22), LaterTonight.suggestion(at(14, 21), madrid))
        assertEquals(at(15, 3, 59), LaterTonight.suggestion(at(15, 3, 30), madrid))
    }
}
