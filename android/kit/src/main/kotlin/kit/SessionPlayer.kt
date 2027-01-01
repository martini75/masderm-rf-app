package com.sharifjano.masdermrf.kit

import kotlinx.serialization.Serializable
import java.time.Instant
import java.time.ZoneId
import kotlin.math.ceil

/** Eventos que la pantalla traduce en vibración, sonido y avisos. */
sealed interface PlayerEvent {
    data class FunctionStarted(val function: DeviceFunction, val index: Int) : PlayerEvent

    /** Igual que el pitido del aparato a los 2 minutos. */
    data class HalfwayBeep(val function: DeviceFunction) : PlayerEvent

    /** La función ha terminado: en el aparato parpadea la siguiente y hay que pulsar el botón. */
    data class FunctionFinished(val function: DeviceFunction, val next: DeviceFunction) : PlayerEvent

    /** Han pasado 60 s sin pulsar: el aparato se ha apagado solo. */
    data object DeviceAutoOff : PlayerEvent
    data class Paused(val next: DeviceFunction) : PlayerEvent
    data object SessionFinished : PlayerEvent
}

@Serializable
enum class PlayerStage {
    READY,
    RUNNING,

    /** La función anterior ha terminado: hay que pulsar el botón antes de que se apague solo. */
    AWAITING_BUTTON,

    /** El aparato se ha apagado solo. */
    DEVICE_OFF,

    /** En pausa, sin reloj: al seguir empieza la función que toca, o continúa si se quedó a medias. */
    PAUSED,
    FINISHED,
}

/** Tiempo aplicado de verdad de una función. */
data class AppliedBlock(val function: DeviceFunction, val seconds: Int)

/** Aviso que se programa mientras la sesión sigue en segundo plano. [at] va en segundos del reloj de la sesión. */
data class SessionAlert(val kind: Kind, val at: Double, val title: String, val body: String) {
    enum class Kind { HALFWAY, FUNCTION_FINISHED, DEVICE_AUTO_OFF, SESSION_FINISHED }
}

/**
 * Temporizador fiel al aparato: bloques de 4 min, aviso a los 2 min y minuto de apagado automático.
 *
 * Trabaja con marcas de tiempo absolutas (segundos del reloj de la sesión), así no se desincroniza si la
 * app pasa a segundo plano. Es inmutable: cada paso devuelve el estado nuevo y lo que ha ocurrido.
 */
@Serializable
data class SessionPlayer(
    val recipe: SessionRecipe,
    val stage: PlayerStage = PlayerStage.READY,
    /** Función en marcha o, si no hay ninguna, la que toca. */
    val index: Int = 0,
    /**
     * Momento en que empezó la fase actual. Al retomar una función a medias va adelantado lo ya aplicado,
     * para que cuente solo lo que falta.
     */
    val phaseStart: Double = 0.0,
    private val beepSent: Boolean = false,
    /** Segundos aplicados de cada bloque (sin contar el que esté en marcha). */
    private val applied: List<Double> = List(recipe.blocks.size) { 0.0 },
    /**
     * El bloque en marcha es la continuación de uno que se cortó: el aparato contará otros 4 minutos,
     * así que hay que apagarlo a mano cuando se complete lo que faltaba.
     */
    private val isContinuation: Boolean = false,
) {
    init {
        require(RuleValidator.validate(recipe).isEmpty()) { "No se puede reproducir una sesión que rompe el manual" }
    }

    data class Step(val player: SessionPlayer, val events: List<PlayerEvent> = emptyList())

    private val block: SessionBlock get() = recipe.blocks[index]
    val currentBlock: SessionBlock?
        get() = if (stage == PlayerStage.READY || stage == PlayerStage.FINISHED) null else block

    /** Se pulsa "Empezar" a la vez que se enciende el aparato. */
    fun start(now: Double): Step = if (stage == PlayerStage.READY) begin(now) else Step(this)

    /** Se ha pulsado el botón del aparato (o se ha vuelto a encender tras el apagado automático). */
    fun confirmNextFunction(now: Double): Step =
        if (stage == PlayerStage.AWAITING_BUTTON || stage == PlayerStage.DEVICE_OFF) begin(now) else Step(this)

    /** La sesión se da por terminada antes del final. Lo aplicado se conserva. */
    fun finish(now: Double): SessionPlayer = interrupt(now).player.copy(stage = PlayerStage.FINISHED)

    /**
     * El aparato se ha apagado (o hay que cortar) a mitad de una función: la app no puede saberlo sola
     * porque el aparato no se comunica con ella. Guarda lo aplicado hasta [now].
     */
    fun interrupt(now: Double): Step {
        val (p, events) = update(now)
        if (p.stage != PlayerStage.RUNNING) return p.pause(now).let { Step(it.player, events + it.events) }
        val stopped = p.copy(
            applied = p.applied.with(p.index, maxOf(0.0, now - p.phaseStart)),
            stage = PlayerStage.PAUSED,
            phaseStart = now,
        )
        return Step(stopped, events + PlayerEvent.Paused(p.block.function))
    }

    /**
     * Pausa entre dos funciones. El aparato no tiene pausa: con una función en marcha no se puede parar
     * (si se corta, es [interrupt]).
     */
    fun pause(now: Double): Step =
        if (stage == PlayerStage.AWAITING_BUTTON || stage == PlayerStage.DEVICE_OFF) {
            Step(copy(stage = PlayerStage.PAUSED, phaseStart = now), listOf(PlayerEvent.Paused(block.function)))
        } else {
            Step(this)
        }

    /** Sigue tras la pausa. Si esa función se quedó a medias, solo corre el tiempo que faltaba. */
    fun resume(now: Double): Step = if (stage == PlayerStage.PAUSED) begin(now) else Step(this)

    /** Avanza el reloj. Devuelve los eventos ocurridos desde la última llamada. */
    fun update(now: Double): Step {
        when (stage) {
            PlayerStage.RUNNING -> {
                val events = mutableListOf<PlayerEvent>()
                val elapsed = now - phaseStart
                var p = this
                if (!beepSent && elapsed >= DeviceSpec.HALFWAY_BEEP_SECONDS) {
                    p = p.copy(beepSent = true)
                    events += PlayerEvent.HalfwayBeep(block.function)
                }
                if (elapsed < FUNCTION) return Step(p, events)
                p = p.copy(applied = applied.with(index, FUNCTION))
                if (index + 1 >= recipe.blocks.size) {
                    return Step(p.copy(stage = PlayerStage.FINISHED), events + PlayerEvent.SessionFinished)
                }
                events += PlayerEvent.FunctionFinished(block.function, recipe.blocks[index + 1].function)
                // Tras una continuación el aparato sigue en marcha: hay que apagarlo, sin minuto de espera.
                val next = p.copy(
                    stage = if (isContinuation) PlayerStage.PAUSED else PlayerStage.AWAITING_BUTTON,
                    index = index + 1,
                    phaseStart = phaseStart + FUNCTION,
                ).update(now)
                return Step(next.player, events + next.events)
            }
            PlayerStage.AWAITING_BUTTON ->
                if (now - phaseStart >= DeviceSpec.AUTO_OFF_SECONDS) {
                    return Step(copy(stage = PlayerStage.DEVICE_OFF), listOf(PlayerEvent.DeviceAutoOff))
                }
            else -> Unit
        }
        return Step(this)
    }

    /** Segundos aplicados del bloque [i], incluido el que esté en marcha. */
    fun appliedSeconds(i: Int, now: Double): Int {
        val seconds = if (stage == PlayerStage.RUNNING && i == index) now - phaseStart else applied[i]
        return ceil(seconds.coerceIn(0.0, FUNCTION)).toInt()
    }

    /** Lo que se ha aplicado de verdad: bloques empezados, en orden, con sus segundos. */
    fun appliedBlocks(now: Double): List<AppliedBlock> = recipe.blocks.mapIndexedNotNull { i, b ->
        appliedSeconds(i, now).takeIf { it > 0 }?.let { AppliedBlock(b.function, it) }
    }

    /** ¿Hay que apagar el aparato a mano al acabar la función en marcha? */
    val mustTurnOffAfterCurrentBlock: Boolean get() = stage == PlayerStage.RUNNING && isContinuation

    /** Segundos restantes de la función actual (o del minuto de apagado automático). */
    fun remaining(now: Double): Double = when (stage) {
        PlayerStage.RUNNING -> maxOf(0.0, FUNCTION - (now - phaseStart))
        PlayerStage.AWAITING_BUTTON -> maxOf(0.0, DeviceSpec.AUTO_OFF_SECONDS - (now - phaseStart))
        PlayerStage.PAUSED -> FUNCTION - applied[index]
        else -> 0.0
    }

    /** Progreso 0…1 de la función actual, para el anillo coral. */
    fun progress(now: Double): Float = when (stage) {
        PlayerStage.PAUSED -> applied[index] / FUNCTION
        PlayerStage.RUNNING -> ((now - phaseStart) / FUNCTION).coerceIn(0.0, 1.0)
        PlayerStage.FINISHED -> 1.0
        else -> 0.0
    }.toFloat()

    /** Texto corto de lo que hay que hacer ahora, para el aviso fijo de la sesión. */
    val instruction: String
        get() {
            val name = block.function.displayName
            return when (stage) {
                PlayerStage.READY -> ""
                PlayerStage.RUNNING ->
                    if (isContinuation) "Apaga el aparato cuando la cuenta llegue a cero." else "Desliza despacio, hacia arriba y en círculos."
                PlayerStage.AWAITING_BUTTON -> buttonInstruction(recipe.blocks[index - 1].function, block.function)
                PlayerStage.DEVICE_OFF -> "El aparato se ha apagado solo. Enciéndelo y elige $name."
                PlayerStage.PAUSED ->
                    if (applied[index] > 0) "En pausa a mitad de $name. Abre la app para seguir." else "En pausa. Siguiente: $name. Abre la app para seguir."
                PlayerStage.FINISHED -> "Sesión terminada. Registra cómo ha ido."
            }
        }

    /** Fin de la cuenta atrás en marcha, en segundos del reloj de la sesión. null si no corre ninguna. */
    val countdownEnd: Double?
        get() = when (stage) {
            PlayerStage.RUNNING -> phaseStart + FUNCTION
            PlayerStage.AWAITING_BUTTON -> phaseStart + DeviceSpec.AUTO_OFF_SECONDS
            else -> null
        }

    /**
     * Avisos pendientes desde la fase actual hasta que haya que actuar. Más allá no se puede prever:
     * la siguiente función empieza cuando se pulsa el botón.
     */
    fun upcomingAlerts(now: Double): List<SessionAlert> {
        val alerts = mutableListOf<SessionAlert>()
        if (stage == PlayerStage.RUNNING) {
            val f = block.function
            val end = phaseStart + FUNCTION
            val next = recipe.blocks.getOrNull(index + 1)?.function
            alerts += SessionAlert(
                SessionAlert.Kind.HALFWAY, phaseStart + DeviceSpec.HALFWAY_BEEP_SECONDS,
                "${f.displayName}: mitad", "Llevas 2 minutos. Quedan otros 2.",
            )
            when {
                next == null -> alerts += SessionAlert(
                    SessionAlert.Kind.SESSION_FINISHED, end, "Sesión terminada",
                    "Apaga el aparato y registra cómo ha ido en 15 segundos.",
                )
                isContinuation -> alerts += SessionAlert(
                    SessionAlert.Kind.FUNCTION_FINISHED, end, "${f.displayName} completada: apaga el aparato",
                    "Con lo de antes ya suma 4 minutos. Abre la app para seguir con ${next.displayName}.",
                )
                else -> {
                    alerts += SessionAlert(SessionAlert.Kind.FUNCTION_FINISHED, end, "${f.displayName} terminada", buttonInstruction(f, next))
                    alerts += autoOffAlert(end + DeviceSpec.AUTO_OFF_SECONDS, next)
                }
            }
        } else if (stage == PlayerStage.AWAITING_BUTTON) {
            alerts += autoOffAlert(phaseStart + DeviceSpec.AUTO_OFF_SECONDS, block.function)
        }
        return alerts.filter { it.at > now }
    }

    private fun autoOffAlert(at: Double, next: DeviceFunction) = SessionAlert(
        SessionAlert.Kind.DEVICE_AUTO_OFF, at, "El aparato se ha apagado",
        "Ha pasado 1 minuto sin pulsar. Enciéndelo y elige ${next.displayName} para seguir.",
    )

    private fun begin(now: Double): Step {
        val already = applied[index]
        val running = copy(
            stage = PlayerStage.RUNNING,
            phaseStart = now - already,
            isContinuation = already > 0,
            beepSent = already >= DeviceSpec.HALFWAY_BEEP_SECONDS,
        )
        return Step(running, listOf(PlayerEvent.FunctionStarted(block.function, index)))
    }

    companion object {
        private const val FUNCTION = DeviceSpec.FUNCTION_DURATION_SECONDS.toDouble()

        private fun List<Double>.with(i: Int, value: Double) = mapIndexed { j, v -> if (j == i) value else v }

        /** Instrucción para pasar a la siguiente función en el aparato. */
        fun buttonInstruction(finished: DeviceFunction, next: DeviceFunction): String =
            if (finished.next == next) {
                "Pulsa el botón para activar ${next.displayName}, que está parpadeando."
            } else {
                "Pulsa el botón de encendido hasta que se ilumine ${next.displayName}."
            }
    }
}

/**
 * Sesión empezada y sin registrar. Se guarda en cada paso, así no se pierde el progreso aunque se cierre
 * la sesión o la app.
 */
@Serializable
data class SessionSnapshot(
    /** Momento real (ms) del segundo 0 del reloj de la sesión. */
    val startedAtMillis: Long,
    /** Día del plan al que corresponde. null si no es del plan. */
    val planDay: LocalDay?,
    val player: SessionPlayer,
) {
    val startedAt: Instant get() = Instant.ofEpochMilli(startedAtMillis)
    fun seconds(at: Instant): Double = maxOf(0.0, (at.toEpochMilli() - startedAtMillis) / 1000.0)
    fun instant(seconds: Double): Instant = startedAt.plusMillis((seconds * 1000).toLong())

    /**
     * El estado puesto al día. Si la app se cerró con una función en marcha, se da por aplicada hasta su
     * final: es lo prudente para los límites de radiofrecuencia y el descanso.
     */
    fun updated(at: Instant): SessionSnapshot = copy(player = player.update(seconds(at)).player)

    fun appliedBlocks(at: Instant): List<AppliedBlock> = updated(at).player.appliedBlocks(seconds(at))

    /** Solo se retoma la misma noche: es la misma sesión del día y sus límites de tiempo. */
    fun canResume(at: Instant, zone: ZoneId): Boolean =
        LocalDay.night(startedAt, zone) == LocalDay.night(at, zone) || seconds(at) < RESUME_GRACE_SECONDS

    /** Cuenta para el descanso y para el límite de 1 sesión al día aunque no esté registrada. */
    fun performed(at: Instant, zone: ZoneId) =
        PerformedSession(LocalDay.night(startedAt, zone), appliedBlocks(at).any { it.function != DeviceFunction.COOL })

    companion object {
        /** Margen para no cortar una sesión empezada justo antes de las 04:00. */
        const val RESUME_GRACE_SECONDS = 3 * 60 * 60
    }
}

/** El aparato no informa de su batería: se estima con los minutos de uso sobre las ~2 horas del manual. */
data class BatteryEstimate(val usedSeconds: Int) {
    val remainingFraction: Float get() = maxOf(0f, 1f - usedSeconds.toFloat() / DeviceSpec.BATTERY_LIFE_SECONDS)
    val remainingSessions: Int get() = maxOf(0, DeviceSpec.BATTERY_LIFE_SECONDS - usedSeconds) / SafetyLimits.MAX_SESSION_SECONDS

    /** Conviene cargar si no queda batería para una sesión completa más. */
    val shouldCharge: Boolean get() = remainingSessions < 1
}
