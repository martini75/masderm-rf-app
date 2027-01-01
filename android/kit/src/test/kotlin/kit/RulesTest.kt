package com.sharifjano.masdermrf.kit

// Las mismas comprobaciones que MasdermKit/Tests en iPhone: si una regla cambia allí, debe cambiar aquí.

import com.sharifjano.masdermrf.kit.DeviceFunction.*
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

private fun recipe(vararg f: DeviceFunction) = SessionRecipe("x", "x", *f)

class DeviceKnowledgeTest {
    @Test fun sieteFuncionesEnElOrdenDelAparato() {
        assertEquals(listOf("CLEAN", "IMPORT", "RF", "EYE", "EMS", "JAW", "COOL"), DeviceFunction.entries.map { it.displayName })
        assertEquals(IMPORT, CLEAN.next)
        assertNull(COOL.next)
    }

    @Test fun gruposDeLimite() {
        assertEquals(listOf(CLEAN, IMPORT, RF, EYE), DeviceFunction.entries.filter { it.usesRadiofrequency })
        assertEquals(listOf(EMS, JAW), DeviceFunction.entries.filter { it.limitGroup == LimitGroup.NON_RADIOFREQUENCY })
        assertEquals(listOf(COOL), DeviceFunction.entries.filter { !it.vibrates && !it.hasLevels })
    }

    @Test fun tiemposYLimites() {
        assertEquals(240, DeviceSpec.FUNCTION_DURATION_SECONDS)
        assertEquals(120, DeviceSpec.HALFWAY_BEEP_SECONDS)
        assertEquals(60, DeviceSpec.AUTO_OFF_SECONDS)
        assertEquals(1..3, DeviceSpec.levels)
        assertEquals(20 * 60, SafetyLimits.MAX_SESSION_SECONDS)
        assertEquals(listOf(480, 480, 240), LimitGroup.entries.map(SafetyLimits::maxSeconds))
        assertEquals(1, SafetyLimits.MAX_SESSIONS_PER_DAY)
    }

    @Test fun cuestionarioCompleto() {
        assertEquals(8, Contraindication.entries.size)
        assertTrue(Contraindication.entries.all { it.question.endsWith("?") })
    }
}

class SessionRuleTest {
    @Test fun sesionesOficialesSonValidasYSuman20Min() {
        for (r in listOf(SessionRecipe.officialA, SessionRecipe.officialB)) {
            assertTrue(RuleValidator.validate(r).isEmpty())
            assertEquals(1200, r.totalSeconds)
            assertEquals(listOf(480, 480, 240), LimitGroup.entries.map(r::seconds))
        }
    }

    @Test fun loQuePasaDeLosLimitesSeRechaza() {
        assertTrue(RuleViolation.SessionTooLong(1440) in RuleValidator.validate(recipe(RF, EYE, EMS, JAW, COOL, COOL)))
        assertTrue(RuleViolation.GroupTooLong(LimitGroup.RADIOFREQUENCY, 720) in RuleValidator.validate(recipe(CLEAN, IMPORT, RF)))
        assertTrue(RuleViolation.GroupTooLong(LimitGroup.NON_RADIOFREQUENCY, 720) in RuleValidator.validate(recipe(EMS, JAW, EMS)))
        assertTrue(RuleViolation.GroupTooLong(LimitGroup.COOL, 480) in RuleValidator.validate(recipe(COOL, RF, COOL)))
        assertTrue(RuleValidator.validate(recipe(RF, RF)).isEmpty())
        assertTrue(RuleViolation.TooManyConsecutiveRepeats(EMS) in RuleValidator.validate(recipe(EMS, EMS, EMS)))
        assertTrue(RuleViolation.LevelOutOfRange(RF, 4) in RuleValidator.validate(SessionRecipe("x", "x", listOf(SessionBlock(RF, 4)))))
    }

    @Test fun todasLasPlantillasSonValidas() {
        for (t in PlanTemplate.all) for (r in t.allRecipes) assertTrue("${t.name}: ${r.name}", RuleValidator.validate(r).isEmpty())
    }

    /** Prueba exhaustiva: toda combinación de hasta 5 bloques que pase el validador cumple los límites. */
    @Test fun ningunaCombinacionValidaSuperaLosLimites() {
        var frontier = listOf(emptyList<DeviceFunction>())
        var checked = 0
        repeat(5) {
            frontier = frontier.flatMap { c -> DeviceFunction.entries.map { c + it } }
            for (c in frontier) {
                val r = recipe(*c.toTypedArray())
                if (RuleValidator.validate(r).isNotEmpty()) continue
                checked++
                assertTrue(c.size * 4 <= 20)
                assertTrue(c.count { it in listOf(CLEAN, IMPORT, RF, EYE) } * 4 <= 8)
                assertTrue(c.count { it == EMS || it == JAW } * 4 <= 8)
                assertTrue(c.count { it == COOL } * 4 <= 4)
            }
        }
        assertTrue(checked > 100)
    }
}

class HolidayTest {
    @Test fun pascuaYPausas() {
        assertEquals(LocalDay(2027, 3, 28), HolidaySeason.easterSunday(2027))
        assertEquals(LocalDay(2026, 4, 5), HolidaySeason.easterSunday(2026))
        assertEquals(HolidaySeason.CHRISTMAS, HolidaySeason.of(LocalDay(2026, 12, 25)))
        assertEquals(HolidaySeason.AUGUST, HolidaySeason.of(LocalDay(2027, 8, 10)))
        assertEquals(HolidaySeason.EASTER, HolidaySeason.of(LocalDay(2027, 3, 25)))
        assertNull(HolidaySeason.of(LocalDay(2027, 5, 10)))
    }

    @Test fun combinacionesDeDiasValidas() {
        assertEquals(7, SessionWeekdays.allValid.size)
        assertTrue(SessionWeekdays.isValid(setOf(2, 4, 6)) && SessionWeekdays.isValid(setOf(1, 3, 5)))
        assertFalse("domingo y lunes son noches seguidas", SessionWeekdays.isValid(setOf(1, 3, 7)))
        assertFalse(SessionWeekdays.isValid(setOf(1, 2, 5)))
        assertFalse(SessionWeekdays.isValid(setOf(2, 4)))
    }
}
