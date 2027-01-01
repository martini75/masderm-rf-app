package com.sharifjano.masdermrf.kit

import kotlinx.serialization.Serializable

/** Motor de reglas: genera y cambia planes que nunca superan los límites del manual. */
object PlanEngine {

    fun generate(
        templateID: PlanTemplateID,
        start: LocalDay,
        weeks: Int? = null,
        weekdays: Set<Int>? = null,
        level: Int = 1,
        eligibility: Eligibility = Eligibility(),
    ): Plan {
        val template = PlanTemplate.of(templateID)
        // Una rutina de varias semanas distintas (Iniciación) empieza siempre en lunes:
        // hasta entonces solo COOL, y el plan dura sus semanas completas desde ese lunes.
        val routineStart = if (template.weeklyRoutine.size > 1 && start.isoWeekday != 1) start + (8 - start.isoWeekday) else start
        val end = routineStart + (maxOf(1, weeks ?: template.defaultWeeks) * 7 - 1)
        val usedLevel = (template.fixedLevel ?: level).coerceIn(DeviceSpec.levels)

        // Con una contraindicación no hay sesiones con el aparato: solo tutorial.
        if (eligibility.blockedByContraindication) return Plan(templateID, start, end, emptyList())

        val sessions = mutableListOf<ScheduledSession>()
        fun place(recipe: SessionRecipe, day: LocalDay): Boolean {
            if (eligibility.blocks(day) != null) return false
            // Lo anterior a 8 días no puede afectar a este: así no se revisa el plan entero cada vez.
            val recent = sessions.filter { it.day.daysTo(day) <= 8 }
            if (RuleValidator.canSchedule(recipe, day, recent).isNotEmpty()) return false
            sessions.removeAll { it.day == day }
            sessions += ScheduledSession(day, recipe)
            return true
        }

        val monday = routineStart - (routineStart.isoWeekday - 1)
        var rotationIndex = 0
        var day = start
        while (day <= end) {
            when {
                templateID == PlanTemplateID.OFFICIAL -> {
                    val recipe = PlanTemplate.officialDay(monday.daysTo(day) / 7, day.isoWeekday, weekdays).withLevel(usedLevel)
                    if (!place(recipe, day) && recipe.isFullSession) place(SessionRecipe.coolOnly, day)
                }
                template.weeklyRoutine.isNotEmpty() -> {
                    val entry = if (day < routineStart) {
                        PlanDay.Cool
                    } else {
                        template.routineDay(monday.daysTo(day) / 7, day.isoWeekday, weekdays)
                    }
                    when (entry) {
                        is PlanDay.Session ->
                            if (!place(entry.recipe.withLevel(usedLevel), day)) place(SessionRecipe.coolOnly, day)
                        PlanDay.Cool -> place(SessionRecipe.coolOnly, day)
                        PlanDay.Rest, null -> Unit
                    }
                }
                else -> {
                    val days = weekdays ?: template.defaultWeekdays
                    val placed = template.rotation.isNotEmpty() && day.isoWeekday in days &&
                        place(template.rotation[rotationIndex % template.rotation.size].withLevel(usedLevel), day)
                    if (placed) rotationIndex++ else place(SessionRecipe.coolOnly, day)
                }
            }
            day += 1
        }
        check(RuleValidator.validate(sessions).isEmpty()) { "El motor generó un plan que rompe el manual" }
        return Plan(templateID, start, end, sessions.sortedBy { it.day })
    }

    /**
     * Cambio de días de tratamiento con el plan ya empezado. Lo ya hecho se queda como está; desde [today]
     * el plan se rehace con los días nuevos, sin mover el inicio ni el final. Si la primera sesión nueva
     * caería justo después de una ya hecha, ese día pasa a COOL para respetar las noches alternas.
     */
    fun changeWeekdays(weekdays: Set<Int>, plan: Plan, today: LocalDay, eligibility: Eligibility = Eligibility()): Plan {
        // Una semana de margen: Iniciación puede empezar el lunes siguiente. Lo que pase del final se descarta.
        val weeks = (plan.start.daysTo(plan.end) + 1 + 6) / 7 + 1
        val fresh = generate(plan.templateID, plan.start, weeks, weekdays, plan.level, eligibility)
        // La de esta noche también se conserva si ya está hecha.
        val sessions = plan.sessions.filter { it.day < today || (it.day == today && it.isDone) }.toMutableList()
        val firstNew = if (sessions.lastOrNull()?.day == today) today + 1 else today
        fresh.sessions.filter { it.day >= firstNew && it.day <= plan.end }.forEach { sessions += it.orCool(sessions) }
        return plan.copy(sessions = sessions.sortedBy { it.day })
    }

    /** La sesión tal cual si cabe junto a [existing]; si no, solo COOL ese día. */
    private fun ScheduledSession.orCool(existing: List<ScheduledSession>) =
        if (RuleValidator.canSchedule(recipe, day, existing).isEmpty()) this else copy(recipe = SessionRecipe.coolOnly)

    /**
     * Saltarse una noche: la sesión saltada ocupa el siguiente hueco de sesión completa y las demás se
     * desplazan un hueco, así se mantiene el orden (A, B…) y el descanso.
     */
    fun skip(day: LocalDay, plan: Plan, eligibility: Eligibility = Eligibility()): Plan {
        val skipped = plan.session(day)?.takeIf { it.isPlanned } ?: return plan
        val marked = plan.replace(skipped, skipped.copy(status = SessionStatus.SKIPPED))
        return if (skipped.recipe.isFullSession) shift(skipped, marked, eligibility) else marked
    }

    /** Coloca una sesión completa que ha perdido su día en el siguiente hueco y corre las demás. */
    private fun shift(moved: ScheduledSession, plan: Plan, eligibility: Eligibility): Plan {
        val sessions = plan.sessions.toMutableList()
        var carry = moved.recipe
        var lastSlot = moved.day
        for (i in sessions.indices) {
            val s = sessions[i]
            if (s.day > moved.day && s.isPendingFull) {
                sessions[i] = s.copy(recipe = carry)
                carry = s.recipe
                lastSlot = s.day
            }
        }
        // carry es ahora la última sesión desplazada: busca sitio antes del final. Si no cabe, se pierde.
        var candidate = lastSlot + 1
        while (candidate <= plan.end) {
            if (eligibility.blocks(candidate) == null && RuleValidator.canSchedule(carry, candidate, sessions).isEmpty()) {
                sessions.removeAll { it.day == candidate }
                sessions += ScheduledSession(candidate, carry)
                break
            }
            candidate += 1
        }
        return plan.copy(sessions = sessions.sortedBy { it.day })
    }

    /** Irritación registrada: pausa de sesiones completas y solo COOL durante [days] días. */
    fun pauseForIrritation(from: LocalDay, plan: Plan, days: Int = 3): Plan = plan.copy(
        sessions = plan.sessions.map {
            if (it.day >= from && it.day < from + days && it.isPendingFull) it.copy(recipe = SessionRecipe.coolOnly) else it
        },
    )

    // Recuperar sesiones

    /** Sesiones completas de noches anteriores que se quedaron sin hacer, de la más reciente a la más antigua. */
    fun missedSessions(plan: Plan, night: LocalDay, within: Int = 7): List<ScheduledSession> =
        plan.sessions.filter { it.isPendingFull && it.day < night && it.day.daysTo(night) <= within }.sortedByDescending { it.day }

    /**
     * Marca como hecha la sesión del plan del día [day], hecha en realidad la noche [night].
     * Si es una sesión recuperada, lo que tocaba esa noche ya no se hace (1 sesión al día) y la noche
     * siguiente queda solo con COOL (noches alternas). Lo desplazado se corre a los siguientes huecos.
     */
    fun complete(day: LocalDay, night: LocalDay, plan: Plan, eligibility: Eligibility = Eligibility()): Plan {
        val session = plan.session(day)?.takeIf { it.isPlanned } ?: return plan
        val marked = plan.replace(session, session.copy(status = SessionStatus.DONE))
        if (day >= night) return marked
        return clear(night + 1, SessionStatus.PLANNED, clear(night, SessionStatus.SKIPPED, marked, eligibility), eligibility)
    }

    /** Deja libre de sesión completa esa noche y corre lo que tuviera a los siguientes huecos. */
    private fun clear(night: LocalDay, status: SessionStatus, plan: Plan, eligibility: Eligibility): Plan {
        val displaced = plan.session(night)?.takeIf { it.isPlanned } ?: return plan
        if (!displaced.recipe.isFullSession) return plan.replace(displaced, displaced.copy(status = status))
        val freed = plan.replace(displaced, displaced.copy(recipe = SessionRecipe.coolOnly, status = status))
        return shift(displaced, freed, eligibility)
    }

    private fun Plan.replace(old: ScheduledSession, new: ScheduledSession) =
        copy(sessions = sessions.map { if (it.day == old.day) new else it })

    // Posponer

    /**
     * Mueve la sesión completa del día [day] a la noche [target]. Devuelve null si esa noche no se puede.
     * Lo que hubiera esa noche deja su sitio y la noche siguiente queda solo con COOL. Las sesiones
     * completas de esas dos noches se corren a los siguientes huecos.
     */
    fun postpone(day: LocalDay, target: LocalDay, plan: Plan, eligibility: Eligibility = Eligibility()): Plan? {
        if (target <= day || target > plan.end || eligibility.blocks(target) != null) return null
        val session = plan.session(day)?.takeIf { it.isPendingFull } ?: return null
        val displaced = listOfNotNull(plan.session(target)).toMutableList()
        var result = plan.replace(session, session.copy(status = SessionStatus.SKIPPED))
        result = result.copy(
            sessions = (result.sessions.filter { it.day != target } + session.copy(day = target)).sortedBy { it.day },
        )
        result.session(target + 1)?.takeIf { it.isPendingFull }?.let {
            displaced += it
            result = result.replace(it, it.copy(recipe = SessionRecipe.coolOnly))
        }
        displaced.filter { it.isPendingFull }.forEach { result = shift(it, result, eligibility) }
        return result.takeIf { RuleValidator.validate(it.sessions).isEmpty() }
    }

    /** Noches a las que se puede mover la sesión del día [day] sin romper el descanso. */
    fun postponeNights(day: LocalDay, plan: Plan, eligibility: Eligibility = Eligibility(), within: Int = 28): List<LocalDay> =
        (1..within).map { day + it }.filter { postpone(day, it, plan, eligibility) != null }

    /** Noche en la que se haría la sesión del día [day] si se salta con [skip]. null si ya no cabe en el plan. */
    fun nextNightAfterSkipping(day: LocalDay, plan: Plan, eligibility: Eligibility = Eligibility()): LocalDay? =
        skip(day, plan, eligibility).sessions.firstOrNull { it.day > day && it.isPendingFull }?.day

    // Día 1

    /**
     * Anota la primera noche en que se hace algo del plan. Si se configuró días antes, el final se retrasa
     * lo mismo, para que duren las semanas completas desde el día 1. Lo que ya tenía no cambia de sitio.
     * Iniciación solo cambia el día 1: sus dos semanas van en orden y no se pueden alargar por el final.
     */
    fun markStarted(plan: Plan, night: LocalDay, weekdays: Set<Int>? = null, eligibility: Eligibility = Eligibility()): Plan {
        plan.startedOn?.let { return plan.copy(startedOn = minOf(it, night)) }
        val started = plan.copy(startedOn = maxOf(night, plan.start))
        val delay = plan.start.daysTo(night)
        if (delay <= 0 || !PlanTemplate.of(plan.templateID).canContinue) return started
        val end = plan.end + delay
        val weeks = (plan.start.daysTo(end) + 7) / 7
        val fresh = generate(plan.templateID, plan.start, weeks, weekdays, plan.level, eligibility)
        val sessions = plan.sessions.toMutableList()
        fresh.sessions.filter { it.day > plan.end && it.day <= end && it.day >= night }.forEach { sessions += it.orCool(sessions) }
        return started.copy(sessions = sessions, end = end)
    }
}

/** Lo necesario para deshacer la última vez que se pospuso una sesión. */
@Serializable
data class PostponeUndo(
    /** Día que tenía la sesión. */
    val day: LocalDay,
    /** Noche a la que se ha movido. */
    val target: LocalDay,
    val before: Plan,
    val after: Plan,
    /** Noche en que se pospuso. */
    val madeOn: LocalDay,
) {
    /** El plan de antes, solo si es la misma noche y no se ha cambiado nada más desde entonces. */
    fun restored(current: Plan, tonight: LocalDay): Plan? = before.takeIf { tonight == madeOn && current == after }

    /** Al correr las demás, la última ya no cabe antes del final del plan. */
    val losesSession: Boolean get() = after.sessions.count { it.isPendingFull } < before.sessions.count { it.isPendingFull }
}
