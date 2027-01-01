package com.sharifjano.masdermrf.kit

import kotlinx.serialization.json.Json
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDateTime
import java.time.ZoneId

class AppDataTest {
    private val zone = ZoneId.of("Europe/Madrid")
    private val lunes = LocalDay(2026, 12, 21)
    private fun at(day: LocalDay, hour: Int = 21, minute: Int = 0) =
        Moment(LocalDateTime.of(day.date, java.time.LocalTime.of(hour, minute)).atZone(zone).toInstant(), zone)
    private val inicio = AppData().onboarded(UserProfile("Prueba", contraindicationsAnsweredOn = lunes), PlanTemplateID.FIRMNESS, at(lunes, 10))
    private fun AppData.hacer(day: LocalDay, planDay: LocalDay? = day, feedback: SessionFeedback = SessionFeedback(1, 4)): AppData {
        val recipe = plan?.session(planDay ?: day)?.recipe ?: SessionRecipe.coolOnly
        return record(recipe, recipe.blocks.map { AppliedBlock(it.function, it.seconds) }, at(day).instant, planDay, feedback, "", zone)
    }

    @Test fun registrarMarcaElPlanElDia1YLaBateria() {
        val d = inicio.hacer(lunes)
        assertTrue(d.plan!!.session(lunes)!!.isDone)
        assertEquals(lunes, d.plan!!.startedOn)
        assertEquals(1200, d.device.usedSecondsSinceCharge)
        assertEquals(RuleViolation.MoreThanOneSessionPerDay(lunes), d.violation(SessionRecipe.coolOnly, at(lunes, 22)))
        assertEquals(RuleViolation.FullSessionsOnConsecutiveDays(lunes, lunes + 1), d.violation(SessionRecipe.officialA, at(lunes + 1)))
        // Apuntar una sesión anterior a la última carga no gasta batería.
        assertEquals(0, inicio.charged(at(lunes, 23)).hacer(lunes).device.usedSecondsSinceCharge)
    }

    @Test fun laIrritacionPausaTresDias() {
        val d = inicio.hacer(lunes, feedback = SessionFeedback(1, 2, redness = true))
        assertEquals(SessionRecipe.coolOnly, d.plan!!.session(lunes + 2)?.recipe)
        assertTrue(d.plan!!.session(lunes + 4)!!.recipe.isFullSession)
    }

    @Test fun unaSesionAMediasCuentaYSeCierraSolaOtraNoche() {
        val player = SessionPlayer(inicio.plan!!.session(lunes)!!.recipe).start(0.0).player.interrupt(90.0).player
        val d = inicio.copy(openSession = SessionSnapshot(at(lunes).instant.toEpochMilli(), lunes, player))
        assertEquals(d, d.closeExpired(at(lunes, 23)))
        assertNotNull(d.violation(SessionRecipe.officialA, at(lunes + 1)))
        val cerrada = d.closeExpired(at(lunes + 1))
        assertNull(cerrada.openSession)
        assertEquals(90, cerrada.logs.single().totalSeconds)
        assertTrue(cerrada.logs.single().isPartial && cerrada.plan!!.session(lunes)!!.isDone)
    }

    @Test fun cambiarDePlanConLaSesionHechaEmpiezaManana() {
        val d = inicio.hacer(lunes).startPlan(PlanTemplateID.OFFICIAL, setOf(2, 4, 6), at(lunes, 22))
        assertEquals(lunes + 1, d.plan!!.start)
        assertEquals(setOf(2, 4, 6), d.weekdays)
        assertEquals(1, PlanProgress.of(PlanTemplateID.FIRMNESS, d.plans).done)
        // Al volver a Firmeza se piden solo las semanas que faltan.
        assertEquals(lunes + 1 + 12 * 7 - 1, d.startPlan(PlanTemplateID.FIRMNESS, null, at(lunes + 1)).plan!!.end)
    }

    @Test fun posponerYDeshacer() {
        val d = inicio.postpone(lunes, lunes + 1, at(lunes))
        assertEquals(SessionStatus.SKIPPED, d.plan!!.session(lunes)!!.status)
        assertEquals(inicio.plan, d.undoPostpone(at(lunes, 23)).plan)
        assertEquals(d, d.undoPostpone(at(lunes + 1)))
    }

    @Test fun recordatoriosYMasTarde() {
        assertTrue(inicio.reminders(at(lunes, 10)).isEmpty())
        val on = inicio.copy(profile = inicio.profile!!.copy(remindersEnabled = true))
        assertEquals(lunes, on.reminders(at(lunes, 10)).first().day)
        val later = on.copy(later = LaterReminder(lunes, at(lunes, 23).instant.toEpochMilli()))
        assertEquals(lunes + 1, later.reminders(at(lunes, 10)).first().day)
        assertEquals(later, later.withoutStaleLater(at(lunes, 22)))
        assertNull(later.hacer(lunes).withoutStaleLater(at(lunes, 22)).later)
        assertNull(later.pendingLater(at(lunes, 23, 1)))
        assertEquals(at(lunes + 90, 21).instant, inicio.pausedUntil(lunes + 90).pauseEndReminder(at(lunes)))
        assertNull(inicio.pausedUntil(lunes).pauseEndReminder(at(lunes)))
    }

    @Test fun seGuardaYSeLeeIgual() {
        val d = inicio.hacer(lunes).postpone(lunes + 2, lunes + 3, at(lunes + 2)).withSkinCheck(mapOf(SkinScale.FIRMNESS to 2), at(lunes))
        assertEquals(d, Json.decodeFromString<AppData>(Json.encodeToString(d)))
    }
}
