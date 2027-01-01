package com.sharifjano.masdermrf.kit

import java.time.Instant
import java.time.LocalTime
import java.time.ZoneId

/** Un recordatorio listo para programar. */
data class ReminderRequest(val day: LocalDay, val fireAt: Instant)

/** Decide qué recordatorios de sesión programar. Lógica pura: no toca el plan ni el sistema. */
object ReminderPlanner {
    const val MAX_PENDING = 48

    /** Un aviso de madrugada (00:30) es de la noche que empezó el día anterior. */
    fun fireAt(day: LocalDay, hour: Int, minute: Int, zone: ZoneId): Instant {
        val fireDay = if (hour < LocalDay.NIGHT_CUTOFF_HOUR) day + 1 else day
        return fireDay.date.atTime(LocalTime.of(hour, minute)).atZone(zone).toInstant()
    }

    /** @param postponedNight noche con un aviso «Más tarde hoy» pendiente; esa noche no suena el habitual. */
    fun requests(plan: Plan?, hour: Int, minute: Int, now: Instant, zone: ZoneId, postponedNight: LocalDay? = null): List<ReminderRequest> {
        val today = LocalDay.night(now, zone)
        return plan?.sessions.orEmpty()
            .filter { it.isPlanned && it.day >= today && it.day != postponedNight }
            .sortedBy { it.day }
            .map { ReminderRequest(it.day, fireAt(it.day, hour, minute, zone)) }
            .filter { it.fireAt > now }
            .take(MAX_PENDING)
    }

    /** Título y texto del aviso de una sesión. */
    fun text(recipe: SessionRecipe): Pair<String, String> {
        val minutes = recipe.totalSeconds / 60
        if (!recipe.isFullSession) return "Hoy toca solo COOL" to "$minutes minutos de frío para calmar y cerrar poros."
        val names = spanishList(recipe.blocks.map { it.function.displayName })
        return "Hoy toca la ${recipe.name}" to "$names · $minutes min. Ten el aparato cargado y la cara limpia."
    }
}

/** "RF, EYE, EMS, JAW y COOL". */
fun spanishList(items: List<String>): String =
    if (items.size < 2) items.firstOrNull().orEmpty() else items.dropLast(1).joinToString(", ") + " y " + items.last()

/** «Más tarde hoy»: volver a avisar esta misma noche a la hora que se elija. */
object LaterTonight {
    /** Momento de esta noche con esa hora. null si ya ha pasado o cae después de la hora de corte (04:00). */
    fun at(hour: Int, minute: Int, now: Instant, zone: ZoneId): Instant? {
        val tonight = LocalDay.night(now, zone)
        return ReminderPlanner.fireAt(tonight, hour, minute, zone).takeIf { it > now && LocalDay.night(it, zone) == tonight }
    }

    /** Hora que se propone al abrir: dentro de una hora, o lo más tarde posible si ya no queda una hora. */
    fun suggestion(now: Instant, zone: ZoneId): Instant {
        val inAnHour = now.plusSeconds(3600)
        if (LocalDay.night(inAnHour, zone) == LocalDay.night(now, zone)) return inAnHour
        return at(LocalDay.NIGHT_CUTOFF_HOUR - 1, 59, now, zone) ?: now
    }
}
