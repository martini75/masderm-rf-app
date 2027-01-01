package com.sharifjano.masdermrf.kit

/**
 * Cuánto se ha avanzado en un plan contando todas las veces que se ha empezado.
 * Es lo que llena su anillo: cuentan las sesiones hechas, no los días que pasan.
 */
data class PlanProgress(
    val templateID: PlanTemplateID,
    val done: Int,
    val target: Int,
    /** Noches de solo COOL hechas con un plan de tratamiento. No llenan el anillo, pero se enseñan aparte. */
    val coolNights: Int,
    /** Es el plan que se está siguiendo ahora. */
    val isCurrent: Boolean,
    /** Vueltas que ya se completaron antes de la que se está contando. */
    val completedRounds: Int,
) {
    enum class Status { NOT_STARTED, ACTIVE, PAUSED, COMPLETED }

    val fraction: Float get() = minOf(1f, done.toFloat() / maxOf(target, 1))
    val totalDone: Int get() = completedRounds * target + done
    val status: Status
        get() = when {
            done >= target -> Status.COMPLETED
            isCurrent -> Status.ACTIVE
            done > 0 -> Status.PAUSED
            else -> Status.NOT_STARTED
        }

    /** Semanas que faltan al volver a un plan a medias. null si toca empezarlo entero. */
    val remainingWeeks: Int?
        get() {
            val template = PlanTemplate.of(templateID)
            if (!template.canContinue || done <= 0 || done >= target) return null
            return (target - done + template.sessionsPerWeek - 1) / template.sessionsPerWeek
        }

    companion object {
        /** @param plans todos los planes empezados, el actual primero. */
        fun of(id: PlanTemplateID, plans: List<Plan>): PlanProgress {
            val template = PlanTemplate.of(id)
            val target = template.targetSessions
            val isCurrent = plans.firstOrNull()?.templateID == id
            val rounds = rounds(id, plans)
            val closed = rounds.count { done(it) >= target }
            val current = rounds.lastOrNull()?.let(::done) ?: 0
            val (done, completedRounds) = when {
                // Iniciación va en orden (semana 1, semana 2): al repetirla se empieza de cero.
                !template.canContinue && closed == 0 -> (rounds.maxOfOrNull(::done) ?: 0) to 0
                // Un plan completado conserva su anillo aunque se deje a medias otra vuelta.
                closed > 0 && !isCurrent -> target to closed - 1
                else -> minOf(current, target) to if (current >= target) closed - 1 else closed
            }
            val coolNights = if (id == PlanTemplateID.COOL_ONLY) 0 else {
                plans.filter { it.templateID == id }.sumOf { p -> p.sessions.count { it.isDone && !it.recipe.isFullSession } }
            }
            return PlanProgress(id, done, target, coolNights, isCurrent, completedRounds)
        }

        /**
         * Los intentos del plan agrupados en vueltas, de la más antigua a la más reciente. Una vuelta se
         * cierra al llegar a las sesiones del plan: repetirlo empieza otra.
         */
        internal fun rounds(id: PlanTemplateID, plans: List<Plan>): List<List<Plan>> {
            val template = PlanTemplate.of(id)
            val rounds = mutableListOf<List<Plan>>()
            plans.asReversed().filter { it.templateID == id }.forEach { attempt ->
                val last = rounds.lastOrNull()
                if (last != null && template.canContinue && done(last) < template.targetSessions) {
                    rounds[rounds.lastIndex] = last + attempt
                } else {
                    rounds += listOf(attempt)
                }
            }
            return rounds
        }

        private fun done(attempts: List<Plan>): Int = attempts.sumOf { p ->
            p.sessions.count { it.isDone && (it.recipe.isFullSession || p.templateID == PlanTemplateID.COOL_ONLY) }
        }
    }
}

/** Cómo ha acabado el plan actual. */
sealed interface PlanClosing {
    data object Completed : PlanClosing

    /** Se han acabado las semanas y quedan sesiones. [weeks] es null si hay que empezarlo entero. */
    data class Unfinished(val sessions: Int, val weeks: Int?) : PlanClosing

    companion object {
        /** null mientras el plan sigue en marcha. [plans]: todos los planes empezados, el actual primero. */
        fun of(plans: List<Plan>, tonight: LocalDay): PlanClosing? {
            // Sin sesiones: el aparato está bloqueado por una contraindicación.
            val plan = plans.firstOrNull()?.takeIf { it.sessions.isNotEmpty() } ?: return null
            val progress = PlanProgress.of(plan.templateID, plans)
            return when {
                progress.status == PlanProgress.Status.COMPLETED -> Completed
                tonight > plan.end -> Unfinished(progress.target - progress.done, progress.remainingWeeks)
                else -> null
            }
        }
    }
}

/**
 * Sesiones de la semana en curso (de lunes a domingo): es lo que llena el anillo semanal.
 * Con un plan de tratamiento cuentan las sesiones completas (3 tramos); con Solo COOL, las noches de COOL (7).
 */
data class WeekProgress(
    val done: Int,
    /** Tramos del anillo. 0 si esta semana no toca nada (por ejemplo, el plan empieza el lunes). */
    val target: Int,
    /** Próxima noche del plan en la que toca una sesión de las que cuentan. */
    val next: LocalDay?,
    val countsCool: Boolean,
) {
    val isComplete: Boolean get() = target > 0 && done >= target

    companion object {
        /** @param performed lo hecho de verdad, con cualquier plan: cambiar de plan no vacía la semana. */
        fun of(plan: Plan, performed: List<PerformedSession>, tonight: LocalDay): WeekProgress {
            val monday = tonight + (1 - tonight.isoWeekday)
            val week = monday..monday + 6
            val coolPlan = plan.templateID == PlanTemplateID.COOL_ONLY
            val doneNights = performed.filter { it.night in week && (it.isFullSession || coolPlan) }.map { it.night }.toSet()
            val counted = plan.sessions.filter { (it.recipe.isFullSession || coolPlan) && !it.isDone }
            // Las pospuestas a otra semana siguen contando en esta: con 2 de 3 el anillo no se cierra.
            // Las que se han cambiado por COOL para descansar la piel ya no se piden.
            val open = counted.count { it.day in week && it.day !in doneNights }
            val target = minOf(PlanTemplate.of(plan.templateID).sessionsPerWeek, doneNights.size + open)
            return WeekProgress(
                done = minOf(doneNights.size, target),
                target = target,
                next = counted.firstOrNull { it.isPlanned && it.day >= tonight && it.day !in doneNights }?.day,
                countsCool = coolPlan,
            )
        }
    }
}
