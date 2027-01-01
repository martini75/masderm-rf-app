package com.sharifjano.masdermrf.kit

import kotlinx.serialization.Serializable
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

/** Un día de calendario local. Se guarda como días desde el 1 de enero de 2001, igual que en iPhone. */
@JvmInline
@Serializable
value class LocalDay(val ordinal: Int) : Comparable<LocalDay> {
    constructor(date: LocalDate) : this((date.toEpochDay() - EPOCH).toInt())
    constructor(year: Int, month: Int, day: Int) : this(LocalDate.of(year, month, day))

    val date: LocalDate get() = LocalDate.ofEpochDay(EPOCH + ordinal)

    /** 1 = lunes … 7 = domingo. */
    val isoWeekday: Int get() = date.dayOfWeek.value

    operator fun plus(days: Int) = LocalDay(ordinal + days)
    operator fun minus(days: Int) = LocalDay(ordinal - days)
    fun daysTo(other: LocalDay): Int = other.ordinal - ordinal
    fun plusMonths(months: Int) = LocalDay(date.plusMonths(months.toLong()))

    override fun compareTo(other: LocalDay) = ordinal.compareTo(other.ordinal)
    override fun toString() = date.toString()

    companion object {
        private val EPOCH = LocalDate.of(2001, 1, 1).toEpochDay()

        /** Hasta esta hora de la madrugada sigue contando la noche anterior. */
        const val NIGHT_CUTOFF_HOUR = 4

        fun of(instant: Instant, zone: ZoneId) = LocalDay(instant.atZone(zone).toLocalDate())

        /** Noche a la que pertenece un momento: a las 00:30 del martes todavía es la noche del lunes. */
        fun night(instant: Instant, zone: ZoneId): LocalDay {
            val t = instant.atZone(zone)
            val day = LocalDay(t.toLocalDate())
            return if (t.hour < NIGHT_CUTOFF_HOUR) day - 1 else day
        }
    }
}
