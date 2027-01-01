package com.sharifjano.masdermrf

import com.sharifjano.masdermrf.kit.AppData
import com.sharifjano.masdermrf.kit.Goal
import com.sharifjano.masdermrf.kit.LocalDay
import com.sharifjano.masdermrf.kit.Moment
import com.sharifjano.masdermrf.kit.PlanEngine
import com.sharifjano.masdermrf.kit.PlanTemplateID
import com.sharifjano.masdermrf.kit.SessionFeedback
import com.sharifjano.masdermrf.kit.SessionStatus
import com.sharifjano.masdermrf.kit.SkinCheck
import com.sharifjano.masdermrf.kit.SkinScale
import com.sharifjano.masdermrf.kit.StoredPlan
import com.sharifjano.masdermrf.kit.AppliedBlock
import com.sharifjano.masdermrf.kit.UserProfile

/** Datos inventados para las pruebas y las capturas. No van en la app que se reparte. */
object Sample {
    fun profile(at: Moment) = UserProfile("Prueba", listOf(Goal.FIRMNESS), contraindicationsAnsweredOn = at.tonight)

    fun newPlan(at: Moment, id: PlanTemplateID = PlanTemplateID.FIRMNESS) = AppData().onboarded(profile(at), id, at)

    private fun millis(day: LocalDay, at: Moment) = day.date.atTime(21, 0).atZone(at.zone).toInstant().toEpochMilli()

    /** Un plan empezado hace [daysAgo] días con las primeras [done] sesiones hechas y registradas. */
    private fun AppData.with(id: PlanTemplateID, daysAgo: Int, done: Int, at: Moment): AppData {
        val start = at.tonight - daysAgo
        val plan = PlanEngine.generate(id, start, weekdays = setOf(1, 3, 5))
        val nights = plan.sessions.filter { it.recipe.isFullSession }.take(done).map { it.day }.toSet()
        val next = copy(
            storedPlans = listOf(
                StoredPlan(
                    millis(start, at),
                    plan.copy(startedOn = start, sessions = plan.sessions.map { if (it.day in nights) it.copy(status = SessionStatus.DONE) else it }),
                ),
            ) + storedPlans,
        )
        return plan.sessions.filter { it.day in nights && it.day < at.tonight }.fold(next) { d, s ->
            d.record(s.recipe, s.recipe.blocks.map { AppliedBlock(it.function, it.seconds) }, java.time.Instant.ofEpochMilli(millis(s.day, at)), null, SessionFeedback(1, 4), "", at.zone)
        }
    }

    /** Iniciación completada, Oficial en pausa y Firmeza en la semana 8 con punto de partida de la piel. */
    fun weekEight(at: Moment): AppData {
        val data = AppData(profile = profile(at)).with(PlanTemplateID.INITIATION, 120, 6, at)
            .with(PlanTemplateID.OFFICIAL, 100, 14, at).with(PlanTemplateID.FIRMNESS, 56, 23, at).charged(at)
        return data.copy(
            device = data.device.copy(usedSecondsSinceCharge = 40 * 60),
            skinChecks = listOf(SkinCheck(millis(at.tonight - 56, at), mapOf(SkinScale.FIRMNESS to 2, SkinScale.RADIANCE to 3))),
        )
    }

    /** Firmeza acabada con [done] de 36 sesiones. */
    fun finished(at: Moment, done: Int): AppData = AppData(profile = profile(at)).with(PlanTemplateID.FIRMNESS, 84, done, at).let {
        it.copy(skinChecks = listOf(SkinCheck(millis(at.tonight - 84, at), mapOf(SkinScale.FIRMNESS to 2, SkinScale.RADIANCE to 3))))
    }
}
