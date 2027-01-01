package com.sharifjano.masdermrf.kit

import kotlinx.serialization.Serializable

/** Lo que se valora de la piel, de 1 a 5. En todas, 5 es lo mejor. */
@Serializable
enum class SkinScale { FIRMNESS, WRINKLES, OVAL, EYE_CONTOUR, RADIANCE }

/** Una valoración guardada en el diario de piel. */
data class SkinRecord(val day: LocalDay, val scores: Map<SkinScale, Int>)

/**
 * «Antes y ahora» del plan actual: cuándo toca preguntar y qué se puede comparar.
 * Son percepciones: aquí no se saca ninguna conclusión sobre el aparato.
 */
class SkinJourney private constructor(private val plan: Plan, plans: List<Plan>, records: List<SkinRecord>, private val tonight: LocalDay) {
    /** [before] es null si solo hay un registro. */
    data class Change(val scale: SkinScale, val before: Int?, val now: Int)

    val template: PlanTemplate = PlanTemplate.of(plan.templateID)

    /** Semanas del plan ya cumplidas, contando las hechas antes de dejarlo si se ha retomado. */
    val completedWeeks: Int

    /** Primer y último registro del plan. null si no hay ninguno. */
    val baseline: SkinRecord?
    val latest: SkinRecord?

    /** El primer registro es de cuando se empezó el plan, y no de semanas después. */
    val baselineIsDayOne: Boolean

    init {
        val first = PlanProgress.rounds(plan.templateID, plans).lastOrNull()?.firstOrNull() ?: plan
        val firstDay = first.startedOn ?: first.start
        val usable = records.filter { r -> r.day >= firstDay - MARGIN && template.skinScales.all { it in r.scores } }
        // Si se corrige el mismo día, vale lo último.
        baseline = usable.firstOrNull()?.let { f -> usable.last { it.day == f.day } }
        latest = usable.lastOrNull()
        baselineIsDayOne = baseline != null && baseline.day < firstDay + MARGIN
        // Se cuenta desde el final: así un plan retomado sigue por la semana en que se dejó.
        val left = maxOf(0, tonight.daysTo(plan.end) + 1)
        completedWeeks = if (plan.startedOn == null) 0 else (template.defaultWeeks - (left + 6) / 7).coerceIn(0, template.defaultWeeks)
    }

    /** Primer día en que ya se han cumplido esas semanas. */
    private fun reached(week: Int) = plan.end + (1 - (template.defaultWeeks - week) * 7)

    /**
     * Semana por la que toca preguntar ahora (0 = punto de partida) o null si no toca.
     * @param skipped última semana por la que se ha dicho «Ahora no».
     */
    fun pendingReview(skipped: Int?): Int? {
        if (template.skinReviewWeeks.isEmpty()) return null
        val week = template.skinReviewWeeks.lastOrNull { it <= completedWeeks } ?: 0
        if (skipped != null && week <= skipped) return null
        if (latest == null) return week
        return if (week == 0 || latest.day >= reached(week)) null else week
    }

    /** Al completar el plan: falta valorar cómo se ve la piel al final. */
    val needsFinalRecord: Boolean
        get() {
            if (template.skinReviewWeeks.isEmpty()) return false
            if (latest == null) return true
            val lastDone = plan.sessions.lastOrNull { it.isDone }?.day ?: tonight
            return latest.day < lastDone - MARGIN
        }

    /** Hay dos registros de días distintos. */
    val canCompare: Boolean get() = baseline != null && latest != null && baseline.day < latest.day

    val changes: List<Change>
        get() = template.skinScales.mapNotNull { scale ->
            latest?.scores?.get(scale)?.let { Change(scale, if (canCompare) baseline?.scores?.get(scale) else null, it) }
        }

    /** Próxima semana en que se volverá a preguntar. */
    val nextReviewWeek: Int? get() = template.skinReviewWeeks.firstOrNull { it > completedWeeks }

    companion object {
        /** Un registro de hasta una semana antes sirve como punto de partida. */
        private const val MARGIN = 7

        /**
         * @param plans todos los planes empezados, el actual primero.
         * @param records el diario de piel, del más antiguo al más reciente.
         */
        fun of(plans: List<Plan>, records: List<SkinRecord>, tonight: LocalDay): SkinJourney? =
            plans.firstOrNull()?.let { SkinJourney(it, plans, records, tonight) }
    }
}
