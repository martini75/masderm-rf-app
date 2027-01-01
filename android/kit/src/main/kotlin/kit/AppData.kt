package com.sharifjano.masdermrf.kit

import kotlinx.serialization.Serializable
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

// Todo lo que guarda la app y los cambios que se le pueden hacer. Es inmutable y no depende de Android:
// cada acción devuelve los datos nuevos, así las reglas se prueban sin teléfono.

/** El momento en que ocurre algo y la zona horaria del teléfono. */
data class Moment(val instant: Instant, val zone: ZoneId) {
    val tonight: LocalDay get() = LocalDay.night(instant, zone)
    val date: LocalDate get() = instant.atZone(zone).toLocalDate()

    /** De madrugada, «esta noche» todavía es la de ayer. */
    val isPastMidnight: Boolean get() = tonight < LocalDay(date)
}

@Serializable
enum class Goal(val title: String, val suggestedTemplate: PlanTemplateID) {
    FIRMNESS("Firmeza", PlanTemplateID.FIRMNESS),
    WRINKLES("Arrugas", PlanTemplateID.ANTI_WRINKLE),
    OVAL("Óvalo facial", PlanTemplateID.OVAL_AND_NECK),
    EYE_CONTOUR("Contorno de ojos", PlanTemplateID.EYE_CONTOUR),
    RADIANCE("Luminosidad", PlanTemplateID.OFFICIAL),
    MAINTENANCE("Mantenimiento", PlanTemplateID.OFFICIAL),
}

@Serializable
enum class SkinType(val title: String) { DRY("Seca"), NORMAL("Normal"), COMBINATION("Mixta"), OILY("Grasa") }

@Serializable
data class UserProfile(
    val name: String,
    val goals: List<Goal> = emptyList(),
    val skinType: SkinType = SkinType.NORMAL,
    val sensitiveSkin: Boolean = false,
    val usesRetinoidsOrAcids: Boolean = false,
    val eligibility: Eligibility = Eligibility(),
    val contraindicationsAnsweredOn: LocalDay,
    val weekdays: Set<Int> = SessionWeekdays.standard,
    val remindersEnabled: Boolean = false,
    val reminderHour: Int = 21,
    val reminderMinute: Int = 0,
) {
    /** Volver a preguntar cada 6 meses. */
    fun needsContraindicationRecheck(today: LocalDay): Boolean =
        today >= contraindicationsAnsweredOn.plusMonths(SafetyLimits.CONTRAINDICATION_RECHECK_MONTHS)
}

@Serializable
data class DeviceRecord(
    val purchaseDate: LocalDay? = null,
    val serialNumber: String = "",
    val usedSecondsSinceCharge: Int = 0,
    val lastChargeMillis: Long? = null,
)

@Serializable
data class StoredPlan(
    val createdAtMillis: Long,
    val plan: Plan,
    /** Última sesión pospuesta, para poder deshacerlo. */
    val undo: PostponeUndo? = null,
    /** Pausa elegida al acabar el plan: el día en que se quiere volver. */
    val pausedUntil: LocalDay? = null,
    /** Ya se ha enseñado la pantalla de plan completado. */
    val closingSeen: Boolean = false,
    /** Última semana en que se ha dicho «Ahora no» a valorar la piel (0 = punto de partida). */
    val skippedSkinWeek: Int? = null,
) {
    /** Día de vuelta, mientras dura la pausa. */
    fun pauseEnd(tonight: LocalDay): LocalDay? = pausedUntil?.takeIf { it > tonight }

    /** Lo que se puede deshacer ahora: la última sesión pospuesta esta noche, si el plan no ha cambiado después. */
    fun availableUndo(tonight: LocalDay): PostponeUndo? = undo?.takeIf { it.restored(plan, tonight) != null }
}

@Serializable
data class FunctionRun(val function: DeviceFunction, val level: Int?, val seconds: Int)

@Serializable
data class SessionLog(
    val dateMillis: Long,
    val recipeName: String,
    val runs: List<FunctionRun>,
    val feedback: SessionFeedback,
    val note: String,
    val plannedSeconds: Int,
) {
    val totalSeconds: Int get() = runs.sumOf { it.seconds }
    val isPartial: Boolean get() = totalSeconds < plannedSeconds
    fun day(zone: ZoneId): LocalDay = LocalDay.of(Instant.ofEpochMilli(dateMillis), zone)

    /** La noche real en que se hizo, para las reglas de descanso. */
    fun performed(zone: ZoneId) =
        PerformedSession(LocalDay.night(Instant.ofEpochMilli(dateMillis), zone), runs.any { it.function != DeviceFunction.COOL })
}

@Serializable
data class SkinCheck(val dateMillis: Long, val scores: Map<SkinScale, Int>) {
    fun record(zone: ZoneId) = SkinRecord(LocalDay.night(Instant.ofEpochMilli(dateMillis), zone), scores)
}

/** Aviso «Más tarde hoy». */
@Serializable
data class LaterReminder(val day: LocalDay, val fireAtMillis: Long)

@Serializable
data class AppData(
    val profile: UserProfile? = null,
    val device: DeviceRecord = DeviceRecord(),
    /** Todos los planes empezados, el actual primero. */
    val storedPlans: List<StoredPlan> = emptyList(),
    /** Del más reciente al más antiguo. */
    val logs: List<SessionLog> = emptyList(),
    /** Del más antiguo al más reciente. */
    val skinChecks: List<SkinCheck> = emptyList(),
    /** Sesión empezada y aún sin registrar. Como mucho hay una. */
    val openSession: SessionSnapshot? = null,
    val later: LaterReminder? = null,
) {
    val current: StoredPlan? get() = storedPlans.firstOrNull()
    val plan: Plan? get() = current?.plan
    val plans: List<Plan> get() = storedPlans.map { it.plan }
    val eligibility: Eligibility get() = profile?.eligibility ?: Eligibility()
    val weekdays: Set<Int> get() = profile?.weekdays ?: SessionWeekdays.standard

    /** Lo registrado. */
    fun logged(zone: ZoneId): List<PerformedSession> = logs.map { it.performed(zone) }

    /** Lo registrado más lo que esté a medias: también cuenta para el descanso. */
    fun performed(at: Moment): List<PerformedSession> =
        logged(at.zone) + listOfNotNull(openSession?.performed(at.instant, at.zone))

    /** Regla del manual que impide hacer esta sesión ahora, contando lo que se ha hecho de verdad. */
    fun violation(recipe: SessionRecipe, at: Moment): RuleViolation? =
        RuleValidator.blocksPerforming(recipe, at.tonight, performed(at), eligibility)

    /** El plan ha acabado. Con el uso del aparato bloqueado no se propone otro. */
    fun closing(at: Moment): PlanClosing? =
        if (eligibility.blocks(at.tonight) == null) PlanClosing.of(plans, at.tonight) else null

    fun skinJourney(at: Moment): SkinJourney? = SkinJourney.of(plans, skinChecks.map { it.record(at.zone) }, at.tonight)

    /** Cuándo va a sonar el aviso «Más tarde hoy», si hay uno pendiente para esta noche. */
    fun pendingLater(at: Moment): Instant? =
        later?.takeIf { it.day == at.tonight }?.let { Instant.ofEpochMilli(it.fireAtMillis) }?.takeIf { it > at.instant }

    private fun withCurrent(change: (StoredPlan) -> StoredPlan): AppData =
        copy(storedPlans = storedPlans.mapIndexed { i, p -> if (i == 0) change(p) else p })

    // Planes

    /** Termina la bienvenida: guarda el perfil y empieza el primer plan. */
    fun onboarded(profile: UserProfile, template: PlanTemplateID, at: Moment): AppData {
        val plan = PlanEngine.generate(template, at.tonight, weekdays = profile.weekdays, eligibility = profile.eligibility)
        return AppData(profile = profile, storedPlans = listOf(StoredPlan(at.instant.toEpochMilli(), plan)))
    }

    /**
     * Empieza un plan, o continúa uno a medias, y lo deja como plan actual.
     * @param sessionDays días de tratamiento elegidos. null para conservar los de siempre.
     */
    fun startPlan(id: PlanTemplateID, sessionDays: Set<Int>?, at: Moment): AppData {
        val days = sessionDays?.takeIf { id != PlanTemplateID.COOL_ONLY } ?: weekdays
        // Si esta noche ya se ha hecho la sesión, el plan nuevo empieza mañana: el manual permite 1 al día.
        val doneTonight = logged(at.zone).any { it.night == at.tonight }
        val plan = PlanEngine.generate(
            id, if (doneTonight) at.tonight + 1 else at.tonight,
            weeks = PlanProgress.of(id, plans).remainingWeeks, weekdays = days, eligibility = eligibility,
        )
        return copy(
            profile = profile?.copy(weekdays = days),
            storedPlans = listOf(StoredPlan(at.instant.toEpochMilli(), plan)) + storedPlans,
        )
    }

    /** Cambia los días de tratamiento: lo hecho se queda y el resto del plan se rehace desde hoy. */
    fun changeDays(days: Set<Int>, at: Moment): AppData {
        if (days == weekdays || !SessionWeekdays.isValid(days)) return this
        return copy(profile = profile?.copy(weekdays = days))
            .withCurrent { it.copy(plan = PlanEngine.changeWeekdays(days, it.plan, at.tonight, eligibility)) }
    }

    fun postpone(day: LocalDay, target: LocalDay, at: Moment): AppData {
        val before = plan ?: return this
        val after = PlanEngine.postpone(day, target, before, eligibility) ?: return this
        return withCurrent { it.copy(plan = after, undo = PostponeUndo(day, target, before, after, at.tonight)) }
    }

    fun undoPostpone(at: Moment): AppData =
        withCurrent { p -> p.availableUndo(at.tonight)?.let { p.copy(plan = it.before, undo = null) } ?: p }

    fun pausedUntil(day: LocalDay): AppData = withCurrent { it.copy(pausedUntil = day) }
    fun closingSeen(): AppData = withCurrent { it.copy(closingSeen = true) }
    fun skippedSkinWeek(week: Int): AppData = withCurrent { it.copy(skippedSkinWeek = week) }

    // Sesiones

    /**
     * Registra una sesión, entera o parcial. Es el único sitio que crea un [SessionLog].
     * @param blocks lo que se ha aplicado de verdad. Si es menos que la receta, queda como parcial.
     * @param date cuándo se empezó. Decide la noche que cuenta para el descanso.
     */
    fun record(
        recipe: SessionRecipe,
        blocks: List<AppliedBlock>,
        date: Instant,
        planDay: LocalDay?,
        feedback: SessionFeedback,
        note: String,
        zone: ZoneId,
    ): AppData {
        if (blocks.isEmpty()) return this
        val millis = date.toEpochMilli()
        val log = SessionLog(
            millis, recipe.name,
            blocks.map { FunctionRun(it.function, if (it.function.hasLevels) feedback.level else null, it.seconds) },
            feedback, note, recipe.totalSeconds,
        )
        // Una sesión apuntada después puede ser anterior a la última carga: esa batería ya no cuenta.
        val usesBattery = device.lastChargeMillis.let { it == null || it < millis }
        // Cuenta la noche en que se empezó, aunque se guarde pasada la hora de corte.
        val night = LocalDay.night(date, zone)
        return copy(
            logs = (logs + log).sortedByDescending { it.dateMillis },
            device = if (usesBattery) device.copy(usedSecondsSinceCharge = device.usedSecondsSinceCharge + log.totalSeconds) else device,
        ).withCurrent { stored ->
            var plan = stored.plan
            if (planDay != null) {
                plan = PlanEngine.complete(planDay, night, plan, eligibility)
                if (plan.session(planDay)?.isDone == true) plan = PlanEngine.markStarted(plan, night, weekdays, eligibility)
            }
            if (feedback.hasIrritation) plan = PlanEngine.pauseForIrritation(night + 1, plan)
            stored.copy(plan = plan)
        }
    }

    /** Una sesión a medias de otra noche ya no se puede retomar: queda registrada con lo que se hizo. */
    fun closeExpired(at: Moment): AppData {
        val open = openSession ?: return this
        if (open.canResume(at.instant, at.zone)) return this
        val recipe = open.player.recipe
        return record(
            recipe, open.appliedBlocks(at.instant), open.startedAt, open.planDay,
            SessionFeedback(recipe.usualLevel, comfort = 4), "", at.zone,
        ).copy(openSession = null)
    }

    /** El aparato no avisa de la carga: se marca a mano y la estimación vuelve al 100 %. */
    fun charged(at: Moment): AppData =
        copy(device = device.copy(usedSecondsSinceCharge = 0, lastChargeMillis = at.instant.toEpochMilli()))

    fun withSkinCheck(scores: Map<SkinScale, Int>, at: Moment): AppData =
        copy(skinChecks = skinChecks + SkinCheck(at.instant.toEpochMilli(), scores))

    // Recordatorios

    /** El aviso «Más tarde hoy» sobra si la sesión de esta noche ya no está pendiente. */
    fun withoutStaleLater(at: Moment): AppData =
        if (later != null && plan?.session(at.tonight)?.isPlanned != true) copy(later = null) else this

    /** Los avisos que tienen que estar programados ahora. */
    fun reminders(at: Moment): List<ReminderRequest> {
        val p = profile?.takeIf { it.remindersEnabled } ?: return emptyList()
        return ReminderPlanner.requests(
            plan, p.reminderHour, p.reminderMinute, at.instant, at.zone,
            postponedNight = pendingLater(at)?.let { at.tonight },
        )
    }

    /** Cuándo avisar de que termina la pausa. */
    fun pauseEndReminder(at: Moment): Instant? {
        val day = current?.pauseEnd(at.tonight) ?: return null
        val p = profile ?: return null
        return day.date.atTime(p.reminderHour, p.reminderMinute).atZone(at.zone).toInstant().takeIf { it > at.instant }
    }
}
