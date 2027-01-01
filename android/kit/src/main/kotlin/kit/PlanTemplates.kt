package com.sharifjano.masdermrf.kit

import com.sharifjano.masdermrf.kit.DeviceFunction.CLEAN
import com.sharifjano.masdermrf.kit.DeviceFunction.COOL
import com.sharifjano.masdermrf.kit.DeviceFunction.EMS
import com.sharifjano.masdermrf.kit.DeviceFunction.EYE
import com.sharifjano.masdermrf.kit.DeviceFunction.IMPORT
import com.sharifjano.masdermrf.kit.DeviceFunction.JAW
import com.sharifjano.masdermrf.kit.DeviceFunction.RF
import kotlinx.serialization.Serializable

@Serializable
enum class PlanTemplateID { OFFICIAL, INITIATION, FIRMNESS, ANTI_WRINKLE, OVAL_AND_NECK, EYE_CONTOUR, MAINTENANCE, COOL_ONLY }

/** Lo que aporta cada función dentro de un plan. Se enseña al tocar el plan, antes de la rutina. */
data class FunctionFocus(val function: DeviceFunction, val benefit: String)

/** Qué toca un día concreto en un plan con rutina semanal. */
sealed interface PlanDay {
    data class Session(val recipe: SessionRecipe) : PlanDay
    data object Cool : PlanDay
    data object Rest : PlanDay
}

/** Rutina fija por día de la semana (1 = lunes … 7 = domingo). Los días que no aparecen son COOL o descanso. */
data class WeekRoutine(val title: String? = null, val days: Map<Int, PlanDay>) {
    internal val sessionDays: List<Int> get() = days.filterValues { it is PlanDay.Session }.keys.sorted()
}

/** Días de tratamiento que se eligen (1 = lunes … 7 = domingo). */
object SessionWeekdays {
    /** Los del manual y de los planes de Cristina: lunes, miércoles y viernes. */
    val standard = setOf(1, 3, 5)

    /** Tres días sin dos seguidos, contando que el domingo va antes del lunes siguiente. */
    fun isValid(days: Set<Int>): Boolean =
        days.size == 3 && days.all { it in 1..7 } && days.none { (it % 7 + 1) in days }

    /** Todas las combinaciones válidas, en orden: L-X-V, L-X-S, L-J-S, M-J-S, M-J-D, M-V-D, X-V-D. */
    val allValid: List<Set<Int>> = buildList {
        for (a in 1..5) for (b in a + 1..6) for (c in b + 1..7) setOf(a, b, c).let { if (isValid(it)) add(it) }
    }
}

data class PlanTemplate(
    val id: PlanTemplateID,
    val name: String,
    val summary: String,
    /** Sesiones completas que se van alternando (planes sin rutina semanal fija). */
    val rotation: List<SessionRecipe> = emptyList(),
    private val rotationWeekdays: Set<Int> = SessionWeekdays.standard,
    val defaultWeeks: Int = 12,
    /** Nivel fijo (Iniciación va siempre en nivel 1). */
    val fixedLevel: Int? = null,
    /** Rutina día a día. Si hay más de una semana, se recorren en orden y luego se repiten. */
    val weeklyRoutine: List<WeekRoutine> = emptyList(),
    /** Para qué sirve cada función en este plan («Prioridad»). */
    val focus: List<FunctionFocus> = emptyList(),
    val note: String? = null,
    /** Cuánto conviene mantener el plan para ver resultados, en semanas (Marketing: 8-12). */
    val recommendedWeeks: IntRange? = null,
) {
    /** Días preferidos para las sesiones completas. */
    val defaultWeekdays: Set<Int>
        get() = if (weeklyRoutine.isEmpty()) rotationWeekdays else weeklyRoutine.flatMap { it.sessionDays }.toSet()

    /** Todas las sesiones completas que puede proponer el plan. */
    val allRecipes: List<SessionRecipe>
        get() = rotation + weeklyRoutine.flatMap { w -> w.sessionDays.map { (w.days.getValue(it) as PlanDay.Session).recipe } }

    /**
     * Qué toca el día [weekday] de la semana [week] (contando desde 0) en un plan con rutina.
     * Las sesiones pasan, en orden, a los días elegidos; los que la rutina tenía de sesión quedan en COOL.
     * Si los días no son válidos se usa la rutina tal cual.
     */
    fun routineDay(week: Int, weekday: Int, sessionDays: Set<Int>? = null): PlanDay? {
        if (weeklyRoutine.isEmpty()) return null
        val routine = weeklyRoutine[week % weeklyRoutine.size]
        val original = routine.sessionDays
        val chosen = sessionDays?.sorted()
        if (chosen == null || chosen == original || chosen.size != original.size || !SessionWeekdays.isValid(sessionDays)) {
            return routine.days[weekday] ?: PlanDay.Cool
        }
        val i = chosen.indexOf(weekday)
        if (i >= 0) return routine.days[original[i]]
        val entry = routine.days[weekday] ?: PlanDay.Cool
        return if (entry is PlanDay.Session) PlanDay.Cool else entry
    }

    /** Sesiones que cuentan cada semana: 3 de tratamiento o, en Solo COOL, una al día. */
    val sessionsPerWeek: Int get() = if (id == PlanTemplateID.COOL_ONLY) 7 else SessionWeekdays.standard.size

    /** Sesiones para completar el plan (36 en los de 12 semanas). */
    val targetSessions: Int get() = defaultWeeks * sessionsPerWeek

    /** Se puede dejar y seguir más adelante: todas sus semanas son equivalentes. */
    val canContinue: Boolean get() = weeklyRoutine.size <= 1

    /** Plan que se propone al completar este. Nunca pide más sesiones por semana que el que se acaba. */
    fun nextStep(goal: PlanTemplateID?): PlanTemplateID = when (id) {
        PlanTemplateID.INITIATION -> goal?.takeIf { it != PlanTemplateID.INITIATION } ?: PlanTemplateID.OFFICIAL
        PlanTemplateID.COOL_ONLY -> PlanTemplateID.COOL_ONLY
        else -> PlanTemplateID.MAINTENANCE
    }

    /** Dos preguntas por plan: lo que se trabaja con él y la luminosidad. */
    val skinScales: List<SkinScale>
        get() = when (id) {
            PlanTemplateID.ANTI_WRINKLE -> listOf(SkinScale.WRINKLES, SkinScale.RADIANCE)
            PlanTemplateID.OVAL_AND_NECK -> listOf(SkinScale.OVAL, SkinScale.RADIANCE)
            PlanTemplateID.EYE_CONTOUR -> listOf(SkinScale.EYE_CONTOUR, SkinScale.RADIANCE)
            else -> listOf(SkinScale.FIRMNESS, SkinScale.RADIANCE)
        }

    /** Semanas en que se vuelve a preguntar. Iniciación es demasiado corta para comparar. */
    val skinReviewWeeks: List<Int> get() = if (defaultWeeks < 12) emptyList() else listOf(4, 8, 12)

    companion object {
        /**
         * Calendario de 4 semanas del manual. Semanas 1 y 3: Sesión A lunes, miércoles y viernes.
         * Semanas 2 y 4: Sesión B esos mismos días. El resto, solo COOL.
         */
        fun officialDay(week: Int, weekday: Int, sessionDays: Set<Int>?): SessionRecipe {
            val days = sessionDays?.takeIf(SessionWeekdays::isValid) ?: SessionWeekdays.standard
            return when {
                weekday !in days -> SessionRecipe.coolOnly
                week % 2 == 0 -> SessionRecipe.officialA
                else -> SessionRecipe.officialB
            }
        }

        // Rutinas de los planes de Cristina (Marketing), revisadas contra los límites del manual.
        // El orden de las funciones es el del botón del aparato, salvo en Óvalo facial, que empieza por JAW.
        private fun s(id: String, name: String, vararg f: DeviceFunction) = PlanDay.Session(SessionRecipe(id, name, *f))
        private fun sameEachDay(day: PlanDay) = listOf(WeekRoutine(days = mapOf(1 to day, 3 to day, 5 to day)))

        val all: List<PlanTemplate> = listOf(
            PlanTemplate(
                PlanTemplateID.OFFICIAL, "Oficial Masderm",
                "El calendario del manual durante 12 semanas: Sesión A lunes, miércoles y viernes una semana, Sesión B la siguiente, y COOL el resto de días.",
                rotation = listOf(SessionRecipe.officialA, SessionRecipe.officialB),
            ),
            PlanTemplate(
                PlanTemplateID.INITIATION, "Iniciación",
                "2 semanas en nivel 1 para que tu piel conozca las funciones poco a poco.",
                defaultWeeks = 2, fixedLevel = 1,
                weeklyRoutine = listOf(
                    WeekRoutine(
                        "Semana 1 · Adaptación",
                        mapOf(
                            1 to s("ini-1-lun", "Adaptación: CLEAN", CLEAN, COOL),
                            2 to PlanDay.Cool,
                            3 to s("ini-1-mie", "Adaptación: IMPORT", IMPORT, COOL),
                            4 to PlanDay.Rest,
                            5 to s("ini-1-vie", "Adaptación: RF", RF, COOL),
                            6 to PlanDay.Cool,
                            7 to PlanDay.Rest,
                        ),
                    ),
                    WeekRoutine(
                        "Semana 2 · Introducción",
                        mapOf(
                            1 to s("ini-2-lun", "Introducción: CLEAN y EMS", CLEAN, EMS, COOL),
                            2 to PlanDay.Cool,
                            3 to s("ini-2-mie", "Introducción: IMPORT y RF", IMPORT, RF, COOL),
                            4 to PlanDay.Rest,
                            5 to s("ini-2-vie", "Introducción: EYE y JAW", EYE, JAW, COOL),
                            6 to PlanDay.Cool,
                            7 to PlanDay.Rest,
                        ),
                    ),
                ),
                note = "Recomendado las 2 primeras semanas con el aparato.",
            ),
            PlanTemplate(
                PlanTemplateID.ANTI_WRINKLE, "Antiarrugas",
                "RF, IMPORT y EYE para las líneas de expresión, con EMS para tonificar.",
                // RF, IMPORT y EYE juntos sumarían 12 minutos de radiofrecuencia y el manual
                // permite 8, por eso EYE nunca va con IMPORT.
                weeklyRoutine = listOf(
                    WeekRoutine(
                        days = mapOf(
                            1 to s("arrugas-lun", "Antiarrugas: RF e IMPORT", IMPORT, RF, EMS, COOL),
                            3 to s("arrugas-mie", "Antiarrugas: RF y EYE", RF, EYE, EMS, JAW, COOL),
                            5 to s("arrugas-vie", "Antiarrugas: RF y EYE", RF, EYE, EMS, COOL),
                        ),
                    ),
                ),
                focus = listOf(
                    FunctionFocus(RF, "Estimulación de colágeno y elastina."),
                    FunctionFocus(IMPORT, "Favorece la penetración de los activos."),
                    FunctionFocus(EYE, "Líneas del contorno de ojos."),
                    FunctionFocus(EMS, "Tonificación facial."),
                ),
                recommendedWeeks = 8..12,
            ),
            PlanTemplate(
                PlanTemplateID.FIRMNESS, "Firmeza",
                "RF y EMS en cada sesión para una piel más firme y tonificada.",
                weeklyRoutine = sameEachDay(s("firmeza", "Firmeza", IMPORT, RF, EMS, JAW, COOL)),
                focus = listOf(
                    FunctionFocus(RF, "Colágeno y elastina."),
                    FunctionFocus(EMS, "Tonificación muscular."),
                    FunctionFocus(JAW, "Trabajo de la zona mandibular."),
                    FunctionFocus(IMPORT, "Complemento para los activos reafirmantes."),
                ),
                recommendedWeeks = 8..12,
            ),
            PlanTemplate(
                PlanTemplateID.OVAL_AND_NECK, "Óvalo facial",
                "JAW y EMS para definir mandíbula y papada, con RF para la firmeza.",
                weeklyRoutine = sameEachDay(s("ovalo", "Óvalo facial", JAW, RF, EMS, IMPORT, COOL)),
                focus = listOf(
                    FunctionFocus(JAW, "Especialmente mandíbula y papada."),
                    FunctionFocus(EMS, "Tonificación."),
                    FunctionFocus(RF, "Firmeza de la piel."),
                    FunctionFocus(IMPORT, "Complemento."),
                ),
                recommendedWeeks = 8..12,
            ),
            PlanTemplate(
                PlanTemplateID.EYE_CONTOUR, "Contorno de ojos",
                "Sesiones cortas centradas en el contorno de ojos.",
                weeklyRoutine = sameEachDay(s("ojos", "Contorno de ojos", IMPORT, EYE, COOL)),
                focus = listOf(
                    FunctionFocus(EYE, "Función específica para el contorno."),
                    FunctionFocus(IMPORT, "Favorece la absorción del producto."),
                    FunctionFocus(COOL, "Descongestiona y calma."),
                ),
                recommendedWeeks = 8..12,
            ),
            PlanTemplate(
                PlanTemplateID.MAINTENANCE, "Mantenimiento",
                "3 sesiones a la semana para mantener resultados.",
                rotation = listOf(SessionRecipe.officialA, SessionRecipe.officialB),
            ),
            PlanTemplate(
                PlanTemplateID.COOL_ONLY, "Solo COOL",
                "4 minutos de frío a diario. Sin radiofrecuencia ni EMS.",
                rotationWeekdays = emptySet(),
            ),
        )

        fun of(id: PlanTemplateID): PlanTemplate = all.first { it.id == id }
    }
}
