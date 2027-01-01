package com.sharifjano.masdermrf.kit

import kotlinx.serialization.Serializable

/** Una regla del manual que se ha intentado romper. El mensaje se muestra tal cual. */
sealed class RuleViolation(val description: String) {
    data object EmptySession : RuleViolation("Una sesión necesita al menos una función.")
    data class SessionTooLong(val seconds: Int) : RuleViolation("El manual permite como máximo 20 minutos por sesión.")
    data class GroupTooLong(val group: LimitGroup, val seconds: Int) : RuleViolation(
        when (group) {
            LimitGroup.RADIOFREQUENCY -> "Las funciones con radiofrecuencia (CLEAN, IMPORT, RF y EYE) suman como máximo 8 minutos por sesión."
            LimitGroup.NON_RADIOFREQUENCY -> "EMS y JAW suman como máximo 8 minutos por sesión."
            LimitGroup.COOL -> "COOL se usa como máximo 4 minutos."
        },
    )
    data class TooManyConsecutiveRepeats(val function: DeviceFunction) :
        RuleViolation("Puedes repetir ${function.displayName} como máximo 2 veces seguidas.")
    data class LevelOutOfRange(val function: DeviceFunction, val level: Int) :
        RuleViolation("El aparato tiene 3 niveles de intensidad.")
    data class MoreThanOneSessionPerDay(val day: LocalDay) : RuleViolation("El manual permite 1 sesión al día.")
    data class FullSessionsOnConsecutiveDays(val first: LocalDay, val second: LocalDay) :
        RuleViolation("Las sesiones con funciones distintas de COOL van en noches alternas, nunca dos días seguidos.")
    data class TooManyFullSessionsInWeek(val endingOn: LocalDay, val count: Int) :
        RuleViolation("Con noches alternas son unas 3 sesiones por semana.")
    data object BlockedByContraindication :
        RuleViolation("Has indicado una contraindicación del manual. Consulta con tu médico antes de usar el aparato.")
    data class BlockedAfterAestheticProcedure(val until: LocalDay) : RuleViolation(
        "Tras una intervención estética hay que esperar al menos 1 mes. Podrás volver a usarlo a partir del " +
            until.date.format(java.time.format.DateTimeFormatter.ofPattern("d/M/yyyy")) + ".",
    )
}

/** Situación que puede bloquear el uso del aparato. */
@Serializable
data class Eligibility(
    val contraindications: Set<Contraindication> = emptySet(),
    /** Fecha de la última intervención estética (bótox, hilos tensores…). */
    val lastAestheticProcedure: LocalDay? = null,
) {
    val blockedByContraindication: Boolean get() = contraindications.isNotEmpty()

    /** Primer día en que se puede volver a usar tras una intervención estética. */
    val aestheticBlockEnds: LocalDay?
        get() = lastAestheticProcedure?.plusMonths(SafetyLimits.MONTHS_TO_WAIT_AFTER_AESTHETIC_PROCEDURE)

    fun blocks(day: LocalDay): RuleViolation? {
        if (blockedByContraindication) return RuleViolation.BlockedByContraindication
        val end = aestheticBlockEnds
        return if (end != null && day < end) RuleViolation.BlockedAfterAestheticProcedure(end) else null
    }
}

/** Validador puro. Todo lo que se programa o se registra pasa por aquí. */
object RuleValidator {
    /** Valida una sesión aislada. */
    fun validate(recipe: SessionRecipe): List<RuleViolation> {
        val v = mutableListOf<RuleViolation>()
        if (recipe.blocks.isEmpty()) v += RuleViolation.EmptySession
        if (recipe.totalSeconds > SafetyLimits.MAX_SESSION_SECONDS) v += RuleViolation.SessionTooLong(recipe.totalSeconds)
        for (group in LimitGroup.entries) {
            val s = recipe.seconds(group)
            if (s > SafetyLimits.maxSeconds(group)) v += RuleViolation.GroupTooLong(group, s)
        }
        var run = 0
        var previous: DeviceFunction? = null
        for (block in recipe.blocks) {
            run = if (block.function == previous) run + 1 else 1
            previous = block.function
            if (run > SafetyLimits.MAX_CONSECUTIVE_REPEATS_OF_FUNCTION) {
                val violation = RuleViolation.TooManyConsecutiveRepeats(block.function)
                if (violation !in v) v += violation
            }
            if (block.level != null && block.level !in DeviceSpec.levels) {
                v += RuleViolation.LevelOutOfRange(block.function, block.level)
            }
        }
        return v
    }

    /** Valida un calendario completo (planificado o registrado). */
    fun validate(schedule: List<ScheduledSession>): List<RuleViolation> {
        val v = mutableListOf<RuleViolation>()
        val active = schedule.filter { it.status != SessionStatus.SKIPPED }
        active.forEach { v += validate(it.recipe) }
        active.groupBy { it.day }.forEach { (day, items) ->
            if (items.size > SafetyLimits.MAX_SESSIONS_PER_DAY) v += RuleViolation.MoreThanOneSessionPerDay(day)
        }
        val fullDays = active.filter { it.recipe.isFullSession }.map { it.day }.distinct().sorted()
        fullDays.zipWithNext { a, b ->
            if (a.daysTo(b) < SafetyLimits.MIN_DAYS_BETWEEN_FULL_SESSIONS) v += RuleViolation.FullSessionsOnConsecutiveDays(a, b)
        }
        fullDays.forEachIndexed { i, end ->
            val count = fullDays.subList(0, i + 1).count { it.daysTo(end) < 7 }
            if (count > SafetyLimits.MAX_FULL_SESSIONS_PER_ROLLING_WEEK) v += RuleViolation.TooManyFullSessionsInWeek(end, count)
        }
        return v
    }

    /** ¿Se puede añadir esta sesión el día indicado sin romper nada? Sustituye a lo que hubiera ese día. */
    fun canSchedule(recipe: SessionRecipe, day: LocalDay, existing: List<ScheduledSession>): List<RuleViolation> =
        validate(existing.filter { it.day != day } + ScheduledSession(day, recipe))

    /**
     * ¿Se puede hacer esta sesión esta noche? Cuenta lo que se ha hecho de verdad, sea del día del plan que sea.
     * Devuelve la regla que lo impide, o null si se puede.
     */
    fun blocksPerforming(
        recipe: SessionRecipe,
        night: LocalDay,
        performed: List<PerformedSession>,
        eligibility: Eligibility = Eligibility(),
    ): RuleViolation? {
        eligibility.blocks(night)?.let { return it }
        if (performed.any { it.night == night }) return RuleViolation.MoreThanOneSessionPerDay(night)
        if (!recipe.isFullSession) return null
        val fullNights = performed.filter { it.isFullSession && it.night < night }.map { it.night }.toSet()
        val last = fullNights.maxOrNull()
        if (last != null && last.daysTo(night) < SafetyLimits.MIN_DAYS_BETWEEN_FULL_SESSIONS) {
            return RuleViolation.FullSessionsOnConsecutiveDays(last, night)
        }
        val count = fullNights.count { it.daysTo(night) < 7 } + 1
        return if (count > SafetyLimits.MAX_FULL_SESSIONS_PER_ROLLING_WEEK) {
            RuleViolation.TooManyFullSessionsInWeek(night, count)
        } else {
            null
        }
    }
}

/** Pausa opcional cada 3 meses coincidiendo con vacaciones (centro de ayuda de Masderm). */
enum class HolidaySeason(val displayName: String) {
    CHRISTMAS("Navidad"), EASTER("Semana Santa"), AUGUST("agosto");

    companion object {
        fun of(day: LocalDay): HolidaySeason? {
            val d = day.date
            if ((d.monthValue == 12 && d.dayOfMonth >= 22) || (d.monthValue == 1 && d.dayOfMonth <= 6)) return CHRISTMAS
            if (d.monthValue == 8) return AUGUST
            // Domingo de Ramos a lunes de Pascua.
            return if (easterSunday(d.year).daysTo(day) in -7..1) EASTER else null
        }

        /** Algoritmo de Meeus/Jones/Butcher para el domingo de Pascua (calendario gregoriano). */
        fun easterSunday(year: Int): LocalDay {
            val a = year % 19
            val b = year / 100
            val c = year % 100
            val d = b / 4
            val e = b % 4
            val f = (b + 8) / 25
            val g = (b - f + 1) / 3
            val h = (19 * a + b - d - g + 15) % 30
            val i = c / 4
            val k = c % 4
            val l = (32 + 2 * e + 2 * i - h - k) % 7
            val m = (a + 11 * h + 22 * l) / 451
            val n = h + l - 7 * m + 114
            return LocalDay(year, n / 31, n % 31 + 1)
        }
    }
}
