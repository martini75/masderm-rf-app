package com.sharifjano.masdermrf.kit

import kotlinx.serialization.Serializable

/** Un bloque de una función. El aparato siempre hace bloques de 4 minutos. COOL no tiene nivel (null). */
@Serializable
data class SessionBlock(val function: DeviceFunction, val level: Int?) {
    val seconds: Int get() = DeviceSpec.FUNCTION_DURATION_SECONDS

    companion object {
        fun of(function: DeviceFunction, level: Int = 1) =
            SessionBlock(function, if (function.hasLevels) level else null)
    }
}

/** Una sesión planificada: secuencia de bloques de 4 minutos. */
@Serializable
data class SessionRecipe(val id: String, val name: String, val blocks: List<SessionBlock>) {
    constructor(id: String, name: String, vararg functions: DeviceFunction) :
        this(id, name, functions.map { SessionBlock.of(it) })

    val totalSeconds: Int get() = blocks.sumOf { it.seconds }
    fun seconds(group: LimitGroup) = blocks.filter { it.function.limitGroup == group }.sumOf { it.seconds }

    /** ¿Incluye funciones distintas de COOL? Entonces cuenta como sesión completa (noches alternas). */
    val isFullSession: Boolean get() = blocks.any { it.function != DeviceFunction.COOL }

    fun withLevel(level: Int) = copy(blocks = blocks.map { SessionBlock.of(it.function, level) })

    val usualLevel: Int get() = blocks.firstNotNullOfOrNull { it.level } ?: 1
    val functionsSummary: String get() = blocks.joinToString(" · ") { it.function.displayName }

    companion object {
        /** Sesiones A y B del calendario del manual. */
        val officialA = SessionRecipe("A", "Sesión A", DeviceFunction.RF, DeviceFunction.EYE, DeviceFunction.EMS, DeviceFunction.JAW, DeviceFunction.COOL)
        val officialB = SessionRecipe("B", "Sesión B", DeviceFunction.CLEAN, DeviceFunction.IMPORT, DeviceFunction.EMS, DeviceFunction.JAW, DeviceFunction.COOL)

        /** Solo COOL: puede ser diario, 4 minutos. */
        val coolOnly = SessionRecipe("COOL", "Solo COOL", DeviceFunction.COOL)
    }
}

@Serializable
enum class SessionStatus { PLANNED, DONE, SKIPPED }

/** Una sesión colocada en un día concreto del calendario. */
@Serializable
data class ScheduledSession(
    val day: LocalDay,
    val recipe: SessionRecipe,
    val status: SessionStatus = SessionStatus.PLANNED,
) {
    val isPlanned: Boolean get() = status == SessionStatus.PLANNED
    val isDone: Boolean get() = status == SessionStatus.DONE
    val isPendingFull: Boolean get() = isPlanned && recipe.isFullSession
}

/** Un plan generado: lista de sesiones ordenada por día. */
@Serializable
data class Plan(
    val templateID: PlanTemplateID,
    val start: LocalDay,
    val end: LocalDay,
    val sessions: List<ScheduledSession>,
    /** Primera noche en que se hizo algo del plan: es su día 1. null si aún no se ha empezado. */
    val startedOn: LocalDay? = null,
) {
    /** Días que dura, desde el día 1 si ya se ha empezado. */
    val dayCount: Int get() = (startedOn ?: start).daysTo(end) + 1

    /** Día del plan en [day], contando desde que se empezó de verdad. null si aún no se ha empezado. */
    fun dayNumber(day: LocalDay): Int? = startedOn?.let { minOf(maxOf(it.daysTo(day) + 1, 1), dayCount) }

    fun session(day: LocalDay): ScheduledSession? = sessions.firstOrNull { it.day == day }
    val fullSessionCount: Int get() = sessions.count { it.recipe.isFullSession }
    internal val level: Int get() = sessions.firstNotNullOfOrNull { s -> s.recipe.blocks.firstNotNullOfOrNull { it.level } } ?: 1
}

/** Una sesión ya hecha, con la noche real en que se hizo (no el día del plan al que corresponde). */
data class PerformedSession(val night: LocalDay, val isFullSession: Boolean)

/** Lo que se registra al terminar (en menos de 15 segundos). Sensación de 1 (incómoda) a 5 (muy agradable). */
@Serializable
data class SessionFeedback(
    val level: Int,
    val comfort: Int,
    val redness: Boolean = false,
    val heat: Boolean = false,
    val itching: Boolean = false,
) {
    val hasIrritation: Boolean get() = redness || heat || itching
}
