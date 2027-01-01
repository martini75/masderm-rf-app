package com.sharifjano.masdermrf

import android.Manifest
import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import com.sharifjano.masdermrf.kit.AppData
import com.sharifjano.masdermrf.kit.LaterReminder
import com.sharifjano.masdermrf.kit.LocalDay
import com.sharifjano.masdermrf.kit.Moment
import com.sharifjano.masdermrf.kit.PlayerStage
import com.sharifjano.masdermrf.kit.ReminderPlanner
import com.sharifjano.masdermrf.kit.ReminderRequest
import com.sharifjano.masdermrf.kit.ScheduledSession
import com.sharifjano.masdermrf.kit.SessionAlert
import com.sharifjano.masdermrf.kit.SessionSnapshot
import java.time.Instant

/**
 * Recordatorios y avisos de la sesión en curso.
 *
 * Las alarmas salen siempre de los datos guardados: [sync] deja programado exactamente lo que toca y nada más.
 * Al sonar se vuelve a mirar el plan, así nunca se avisa de una sesión que ya se ha hecho o se ha movido.
 */
class Alarms(private val context: Context) {
    private val manager = context.getSystemService(AlarmManager::class.java)
    private val notifications = NotificationManagerCompat.from(context)

    init {
        val system = context.getSystemService(NotificationManager::class.java)
        system.createNotificationChannel(channel(REMINDERS, "Recordatorios", "Los días que toca sesión.", NotificationManager.IMPORTANCE_HIGH))
        system.createNotificationChannel(
            channel(ALERTS, "Avisos de la sesión", "A los 2 minutos y cuando toca pulsar el botón.", NotificationManager.IMPORTANCE_HIGH))
        system.createNotificationChannel(
            channel(LIVE, "Cuenta atrás de la sesión", "La función en marcha y el tiempo que queda.", NotificationManager.IMPORTANCE_LOW))
    }

    private fun channel(id: String, name: String, about: String, importance: Int) = NotificationChannel(id, name, importance).apply {
        description = about
        lockscreenVisibility = NotificationCompat.VISIBILITY_PUBLIC
        enableVibration(importance == NotificationManager.IMPORTANCE_HIGH)
    }

    /** Se pueden enseñar avisos de sesión y recordatorios. */
    val allowed: Boolean
        get() = notifications.areNotificationsEnabled() &&
            (Build.VERSION.SDK_INT < 33 ||
                context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) == PackageManager.PERMISSION_GRANTED)

    // Programar

    /** Los recordatorios ya puestos. */
    private var reminders: List<ReminderRequest>? = null

    @Synchronized
    fun sync(data: AppData, at: Moment = Clock.now()) {
        val next = data.reminders(at)
        val due = reminders?.firstOrNull()?.fireAt?.let { it <= at.instant && it > at.instant.minusSeconds(60) } == true
        // El de esta noche puede estar sonando ahora mismo: volver a ponerlos lo borraría antes de enseñarse.
        if (next != reminders && !(due && reminders?.drop(1).let { it == next.take(it?.size ?: 0) })) {
            for (slot in 0 until ReminderPlanner.MAX_PENDING) {
                val r = next.getOrNull(slot)
                set(slot, r?.fireAt, intent(REMINDER).putExtra(DAY, r?.day?.ordinal ?: 0))
            }
            reminders = next
        }
        set(SLOT_LATER, data.pendingLater(at), intent(REMINDER).putExtra(DAY, at.tonight.ordinal).putExtra(IS_LATER, true))
        set(SLOT_PAUSE, data.pauseEndReminder(at), intent(PAUSE_END))
        syncSession(data, at)
    }

    /** Solo los avisos de la sesión en curso: es lo único que cambia mientras se usa el aparato. */
    fun syncSession(data: AppData, at: Moment = Clock.now()) {
        val open = data.openSession
        if (open != null) hideReminder() // Ya se está haciendo: el «Hoy toca» sobra
        val alerts = open?.player?.upcomingAlerts(open.seconds(at.instant)).orEmpty().associateBy { it.kind }
        for (kind in SessionAlert.Kind.entries) {
            val alert = alerts[kind]
            set(
                SLOT_SESSION + kind.ordinal, alert?.let { open?.instant(it.at) },
                intent(SESSION).putExtra(KIND, kind.name).putExtra(TITLE, alert?.title).putExtra(BODY, alert?.body),
            )
        }
    }

    /** Un aviso dentro de un minuto, para comprobar que este teléfono los deja pasar con la app cerrada. */
    fun test(at: Moment = Clock.now()) = set(SLOT_TEST, at.instant.plusSeconds(60), intent(TEST))

    fun showTest() = show(ID_TEST, base(REMINDERS, "Los avisos te llegan bien", "Era una prueba. No tienes que hacer nada.").setAutoCancel(true))

    private fun intent(action: String) = Intent(context, AlarmReceiver::class.java).setAction(action)

    private fun set(slot: Int, at: Instant?, intent: Intent) {
        if (at == null) {
            PendingIntent.getBroadcast(context, slot, intent, PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE)?.let {
                manager.cancel(it)
                it.cancel()
            }
            return
        }
        val pending = PendingIntent.getBroadcast(context, slot, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE)
        if (Build.VERSION.SDK_INT < 31 || manager.canScheduleExactAlarms()) {
            manager.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at.toEpochMilli(), pending)
        } else {
            manager.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at.toEpochMilli(), pending)
        }
    }

    // Enseñar

    fun showReminder(session: ScheduledSession) {
        val (title, body) = ReminderPlanner.text(session.recipe)
        val builder = base(REMINDERS, title, body).setCategory(NotificationCompat.CATEGORY_REMINDER).setAutoCancel(true)
        for ((i, snooze) in listOf("Posponer 30 min" to 30, "Posponer 1 h" to 60).withIndex()) {
            val intent = intent(SNOOZE).putExtra(DAY, session.day.ordinal).putExtra(MINUTES, snooze.second)
            builder.addAction(
                0, snooze.first,
                PendingIntent.getBroadcast(context, SLOT_SNOOZE + i, intent, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE),
            )
        }
        show(ID_REMINDER, builder)
    }

    fun showPauseEnd() =
        show(ID_PAUSE, base(REMINDERS, "Hoy termina tu pausa", "Entra y elige cómo quieres seguir.").setAutoCancel(true))

    fun showAlert(title: String, body: String) = show(
        ID_ALERT, base(ALERTS, title, body).setCategory(NotificationCompat.CATEGORY_ALARM).setAutoCancel(true),
    )

    /** Cuenta atrás fija en la pantalla bloqueada. La pinta Android, así que sigue bien aunque la app no esté abierta. */
    fun showLive(snapshot: SessionSnapshot, at: Moment = Clock.now()) {
        val now = snapshot.updated(at.instant)
        val p = now.player
        val block = p.currentBlock
        if (block == null || p.stage == PlayerStage.READY || p.stage == PlayerStage.FINISHED) return hideLive()
        val level = block.level?.let { " · Nivel $it" }.orEmpty()
        val title = when (p.stage) {
            PlayerStage.RUNNING -> block.function.displayName + level
            PlayerStage.AWAITING_BUTTON -> "Pulsa para ${block.function.displayName}"
            PlayerStage.DEVICE_OFF -> "Aparato apagado"
            else -> "Sesión en pausa"
        }
        val builder = base(LIVE, title, p.instruction)
            .setSubText("Función ${p.index + 1} de ${p.recipe.blocks.size}")
            .setOngoing(true).setOnlyAlertOnce(true).setSilent(true)
            .setCategory(NotificationCompat.CATEGORY_STOPWATCH)
        p.countdownEnd?.let {
            builder.setUsesChronometer(true).setChronometerCountDown(true).setShowWhen(true).setWhen(now.instant(it).toEpochMilli())
        }
        show(ID_LIVE, builder)
    }

    fun hideLive() = notifications.cancel(ID_LIVE)
    fun hideAlert() = notifications.cancel(ID_ALERT)
    fun hideReminder() = notifications.cancel(ID_REMINDER)

    private fun base(channel: String, title: String, body: String) = NotificationCompat.Builder(context, channel)
        .setSmallIcon(R.drawable.aviso)
        .setColor(0xFFD6595D.toInt())
        .setContentTitle(title)
        .setContentText(body)
        .setStyle(NotificationCompat.BigTextStyle().bigText(body))
        .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
        .setPriority(if (channel == LIVE) NotificationCompat.PRIORITY_LOW else NotificationCompat.PRIORITY_HIGH)
        .setContentIntent(
            PendingIntent.getActivity(
                context, 0, Intent(context, MainActivity::class.java), PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))

    @SuppressLint("MissingPermission")
    private fun show(id: Int, builder: NotificationCompat.Builder) {
        if (allowed) notifications.notify(id, builder.build())
    }

    companion object {
        const val REMINDERS = "recordatorios"
        const val ALERTS = "sesion-avisos"
        const val LIVE = "sesion-en-curso"

        const val REMINDER = "recordatorio"
        const val PAUSE_END = "fin-de-pausa"
        const val SESSION = "sesion"
        const val SNOOZE = "posponer"
        const val TEST = "prueba"
        const val DAY = "dia"
        const val IS_LATER = "mas-tarde"
        const val MINUTES = "minutos"
        const val KIND = "tipo"
        const val TITLE = "titulo"
        const val BODY = "texto"

        private const val SLOT_LATER = 100
        private const val SLOT_PAUSE = 101
        private const val SLOT_TEST = 102
        private const val SLOT_SESSION = 200
        private const val SLOT_SNOOZE = 300

        const val ID_REMINDER = 1
        const val ID_PAUSE = 2
        const val ID_ALERT = 3
        const val ID_LIVE = 4
        const val ID_TEST = 5
    }
}

/** Suena una alarma o se pulsa un botón del recordatorio. */
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext as MasdermApp
        val at = Clock.now()
        val data = app.store.data.value
        val day = LocalDay(intent.getIntExtra(Alarms.DAY, 0))
        when (intent.action) {
            Alarms.REMINDER -> {
                val session = data.plan?.session(day)?.takeIf { it.isPlanned && day == at.tonight }
                // Empezada y a medias: ya sabe que le toca.
                if (session != null && data.openSession?.planDay != day) app.alarms.showReminder(session)
                app.alarms.sync(data, at)
            }
            Alarms.PAUSE_END -> app.alarms.showPauseEnd()
            Alarms.TEST -> app.alarms.showTest()
            // Con la app delante, la pantalla ya lo enseña y suena ella.
            Alarms.SESSION -> if (!app.visible) {
                app.alarms.showAlert(intent.getStringExtra(Alarms.TITLE).orEmpty(), intent.getStringExtra(Alarms.BODY).orEmpty())
                data.openSession?.let { app.alarms.showLive(it, at) }
            }
            Alarms.SNOOZE -> {
                app.alarms.hideReminder()
                val fire = at.instant.plusSeconds(intent.getIntExtra(Alarms.MINUTES, 30) * 60L)
                if (day == at.tonight) app.store.update { it.copy(later = LaterReminder(day, fire.toEpochMilli())) }
            }
        }
    }
}

/** Android borra las alarmas al reiniciar o al actualizar la app, y las horas cambian al viajar: se vuelven a poner. */
class SystemReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext as MasdermApp
        app.alarms.sync(app.store.data.value)
    }
}
