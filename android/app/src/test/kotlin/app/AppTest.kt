package com.sharifjano.masdermrf

import android.Manifest
import android.app.AlarmManager
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import androidx.compose.ui.graphics.asAndroidBitmap
import androidx.compose.ui.test.assertIsEnabled
import androidx.compose.ui.test.assertIsNotEnabled
import androidx.compose.ui.test.captureToImage
import androidx.compose.ui.test.junit4.v2.createEmptyComposeRule
import androidx.compose.ui.test.onAllNodesWithTag
import androidx.compose.ui.test.onFirst
import androidx.compose.ui.test.onNodeWithContentDescription
import androidx.compose.ui.test.onNodeWithTag
import androidx.compose.ui.test.onNodeWithText
import androidx.compose.ui.test.onRoot
import androidx.compose.ui.test.performClick
import androidx.compose.ui.test.performScrollTo
import androidx.compose.ui.test.performTextInput
import androidx.test.core.app.ActivityScenario
import androidx.test.core.app.ApplicationProvider
import com.sharifjano.masdermrf.kit.AppData
import com.sharifjano.masdermrf.kit.LocalDay
import com.sharifjano.masdermrf.kit.PlanTemplateID
import com.sharifjano.masdermrf.kit.PlayerStage
import com.sharifjano.masdermrf.kit.RuleViolation
import com.sharifjano.masdermrf.kit.SessionRecipe
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Rule
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.time.Instant
import java.time.LocalDateTime
import java.time.ZoneId
import java.util.TimeZone

/** La app entera, pantalla a pantalla, con la hora controlada. Con `-Pcapturas=carpeta` guarda una imagen de cada una. */
@RunWith(RobolectricTestRunner::class)
@GraphicsMode(GraphicsMode.Mode.NATIVE)
@Config(sdk = [35], qualifiers = "es-rES-w393dp-h851dp-xxhdpi")
class AppTest {
    @get:Rule val ui = createEmptyComposeRule()
    private val app = ApplicationProvider.getApplicationContext<MasdermApp>()
    private val monday = LocalDay(2027, 1, 11)
    private lateinit var now: Instant
    private var scenario: ActivityScenario<MainActivity>? = null

    private fun time(day: LocalDay, hour: Int, minute: Int = 0) {
        now = LocalDateTime.of(day.date, java.time.LocalTime.of(hour, minute)).atZone(ZoneId.of("Europe/Madrid")).toInstant()
    }

    private fun pass(seconds: Long) {
        now = now.plusSeconds(seconds)
        ui.mainClock.advanceTimeBy(600)
        ui.waitForIdle()
    }

    @Before fun setUp() {
        TimeZone.setDefault(TimeZone.getTimeZone("Europe/Madrid"))
        time(monday, 20, 30)
        Clock.source = { now }
        shadowOf(app).grantPermissions(Manifest.permission.POST_NOTIFICATIONS)
    }

    @After fun tearDown() {
        scenario?.close()
        Clock.source = Instant::now
    }

    private val data get() = app.store.data.value
    private fun open(data: AppData? = null) {
        if (data != null) app.store.update { data }
        scenario = ActivityScenario.launch(MainActivity::class.java)
        ui.waitForIdle()
    }

    private fun tap(tag: String) {
        val node = ui.onAllNodesWithTag(tag).onFirst()
        runCatching { node.performScrollTo() }
        node.assertIsEnabled().performClick()
        ui.waitForIdle()
    }

    private fun shot(name: String) {
        val dir = System.getProperty("capturas").orEmpty().ifEmpty { return }
        ui.mainClock.advanceTimeBy(700)
        val image = ui.onRoot().captureToImage().asAndroidBitmap()
        File(dir).mkdirs()
        File(dir, "$name.png").outputStream().use { image.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    private val alarms get() = shadowOf(app.getSystemService(Context.ALARM_SERVICE) as AlarmManager).scheduledAlarms
    private val notes get() = shadowOf(app.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager)
    private fun title(id: Int) = notes.getNotification(id)?.extras?.getString("android.title")
    private fun fire(action: String, set: Intent.() -> Unit = {}) =
        AlarmReceiver().onReceive(app, Intent(action).apply(set))

    @Test fun bienvenidaYPrimeraSesionEntera() {
        open()
        ui.onNodeWithTag("onboarding.next").assertIsNotEnabled()
        ui.onNodeWithTag("onboarding.name").performTextInput("Prueba")
        shot("01-bienvenida")
        tap("onboarding.next")
        tap("goal.firmness")
        shot("02-objetivos")
        tap("onboarding.next")
        shot("03-seguridad")
        tap("onboarding.next")
        tap("onboarding.next")
        tap("onboarding.next")
        shot("04-elegir-plan")
        tap("onboarding.plan.firmness")
        shot("05-ficha-plan")
        tap("plan.choose")
        tap("onboarding.next")
        assertEquals(PlanTemplateID.FIRMNESS, data.plan?.templateID)
        shot("06-hoy")

        tap("today.start")
        shot("07-antes-de-empezar")
        tap("session.start")
        pass(65)
        shot("08-sesion")
        val blocks = data.plan!!.session(monday)!!.recipe.blocks
        assertEquals(PlayerStage.RUNNING, data.openSession?.player?.stage)
        assertNotNull(notes.getNotification(Alarms.ID_LIVE))
        pass(180)
        assertEquals(PlayerStage.AWAITING_BUTTON, data.openSession?.player?.stage)
        shot("09-pulsa-el-boton")
        for (i in 1 until blocks.size) {
            tap("session.confirm")
            pass(241)
        }
        // El nivel del aparato y la valoración se preguntan por separado, y la valoración no lleva números.
        ui.onNodeWithText("Nivel del aparato", ignoreCase = true).assertExists()
        ui.onNodeWithText("Nivel 1").assertExists()
        ui.onNodeWithContentDescription("Muy agradable").assertExists()
        ui.onNodeWithText("5").assertDoesNotExist()
        tap("feedback.comfort.5")
        shot("10-registro")
        tap("session.save")
        assertNull(data.openSession)
        assertNull(notes.getNotification(Alarms.ID_LIVE))
        assertEquals(1200, data.logs.single().totalSeconds)
        assertEquals(5, data.logs.single().feedback.comfort)
        assertEquals(1, data.logs.single().feedback.level)
        assertEquals(monday, data.plan?.startedOn)
        ui.onNodeWithText("Sesión de hoy hecha").assertExists()
        // Una al día, y mañana descanso de radiofrecuencia.
        assertEquals(RuleViolation.MoreThanOneSessionPerDay(monday), data.violation(SessionRecipe.coolOnly, Clock.now()))
        time(monday + 1, 21)
        assertNotNull(data.violation(SessionRecipe.officialA, Clock.now()))
    }

    @Test fun cerrarAMediasYRetomar() {
        open(Sample.newPlan(Clock.now()))
        tap("today.start")
        tap("session.start")
        pass(90)
        tap("session.close")
        ui.onNodeWithTag("close.keep").performClick()
        ui.waitForIdle()
        assertEquals(PlayerStage.PAUSED, data.openSession?.player?.stage)
        shot("11-a-medias")
        pass(600)
        tap("today.resume")
        shot("12-en-pausa")
        tap("session.resume")
        pass(151)
        // Solo faltaban 2:30: la función ya está completa.
        assertEquals(240.0, data.openSession!!.player.appliedSeconds(0, 0.0).toDouble(), 1.0)
        tap("session.close")
        ui.onNodeWithTag("close.finish").performClick()
        ui.waitForIdle()
        tap("session.save")
        assertTrue(data.logs.single().isPartial)
        assertEquals(240, data.logs.single().totalSeconds)
    }

    @Test fun avisosDeLaSesionConLaAppDetras() {
        open(Sample.newPlan(Clock.now()))
        tap("today.start")
        tap("session.start")
        pass(5)
        // Mitad, fin de función y apagado automático.
        assertEquals(3, alarms.count { it.triggerAtMs in now.toEpochMilli()..now.toEpochMilli() + 301_000 })
        app.visible = false
        now = now.plusSeconds(236)
        fire(Alarms.SESSION) { putExtra(Alarms.TITLE, "fin").putExtra(Alarms.BODY, "pulsa") }
        assertEquals("fin", title(Alarms.ID_ALERT))
        assertEquals("Pulsa para ${data.plan!!.session(monday)!!.recipe.blocks[1].function.displayName}", title(Alarms.ID_LIVE))
    }

    @Test fun recordatorioYPosponerDesdeElAviso() {
        val start = Sample.newPlan(Clock.now())
        open(start.copy(profile = start.profile!!.copy(remindersEnabled = true)))
        assertEquals(data.reminders(Clock.now()).map { it.fireAt.toEpochMilli() }, alarms.map { it.triggerAtMs }.sorted())
        time(monday, 21)
        fire(Alarms.REMINDER) { putExtra(Alarms.DAY, monday.ordinal) }
        assertEquals("Hoy toca la ${data.plan!!.session(monday)!!.recipe.name}", title(Alarms.ID_REMINDER))
        fire(Alarms.SNOOZE) { putExtra(Alarms.DAY, monday.ordinal).putExtra(Alarms.MINUTES, 30) }
        assertNull(title(Alarms.ID_REMINDER))
        // El que acaba de sonar ya no está en un teléfono de verdad; aquí se ha simulado.
        assertEquals(now.plusSeconds(1800).toEpochMilli(), alarms.map { it.triggerAtMs }.filter { it > now.toEpochMilli() }.min())
        // Si la sesión ya no toca, el aviso no sale.
        app.store.update { it.postpone(monday, monday + 1, Clock.now()) }
        fire(Alarms.REMINDER) { putExtra(Alarms.DAY, monday.ordinal) }
        assertNull(title(Alarms.ID_REMINDER))
        app.store.update { it.copy(profile = it.profile!!.copy(remindersEnabled = false)) }
        assertTrue(alarms.isEmpty())
    }

    @Test fun posponerYCalendario() {
        open(Sample.newPlan(Clock.now()))
        tap("today.postpone")
        shot("13-posponer")
        tap("postpone.pick")
        shot("14-elegir-otro-dia")
        tap("nav.back")
        tap("postpone.tomorrow")
        ui.onNodeWithText("Sesión aplazada").assertExists()
        tap("postpone.undo")
        tap("today.alreadyDone")
        ui.onNodeWithText("Nivel del aparato", ignoreCase = true).assertExists()
        shot("15-ya-la-he-hecho")
        // Solo con COOL no hay nivel que preguntar.
        val blocks = data.plan!!.session(monday)!!.recipe.blocks
        blocks.indices.filter { blocks[it].function.hasLevels }.forEach { tap("past.function.$it") }
        ui.onNodeWithText("Nivel del aparato", ignoreCase = true).assertDoesNotExist()
        tap("past.save")
        assertEquals(1, data.logs.size)
    }

    @Test fun planEnMarcha() {
        open(Sample.weekEight(Clock.now()))
        shot("16-hoy-semana-8")
        tap("today.skin")
        shot("17-valorar-piel")
        tap("skin.firmness.4")
        tap("skin.radiance.3")
        tap("skin.save")
        ui.onNodeWithTag("skin.result").assertExists()
        shot("18-antes-y-ahora")
        tap("window.exit")
        tap("tab.calendar")
        ui.onAllNodesWithTag("calendar.session").onFirst().performClick()
        shot("19-calendario")
        tap("calendar.changePlan")
        shot("20-planes")
        tap("plan.row.official")
        tap("plan.choose")
        assertEquals(PlanTemplateID.OFFICIAL, data.plan?.templateID)
        tap("tab.progress")
        shot("21-progreso")
        ui.onNodeWithTag("progress.minutes").performScrollTo()
        shot("22-progreso-abajo")
        tap("tab.profile")
        tap("profile.reminders")
        assertTrue(data.profile!!.remindersEnabled)
        shot("23-perfil")
    }

    @Test fun planAcabado() {
        open(Sample.finished(Clock.now(), 36))
        shot("24-plan-completado")
        tap("closing.result")
        shot("25-resultado")
        tap("closing.next")
        tap("next.pause")
        shot("26-siguiente-paso")
        tap("next.confirm")
        assertEquals(monday + 14, data.current?.pausedUntil)
    }

    @Test fun faltanSesiones() {
        open(Sample.finished(Clock.now(), 31))
        shot("27-faltan-sesiones")
        tap("closing.continue")
        assertTrue(data.plan!!.end > monday)
    }

    @Test fun tocarLaAppMientrasSuenaElRecordatorioNoLoBorra() {
        val start = Sample.newPlan(Clock.now())
        open(start.copy(profile = start.profile!!.copy(remindersEnabled = true)))
        val tonight = alarms.minOf { it.triggerAtMs }
        now = Instant.ofEpochMilli(tonight + 100)
        app.store.update { it.copy(device = it.device.copy(serialNumber = "1")) }
        assertEquals(tonight, alarms.minOf { it.triggerAtMs })
        now = now.plusSeconds(120)
        app.store.update { it.copy(device = it.device.copy(serialNumber = "12")) }
        assertTrue(alarms.minOf { it.triggerAtMs } > tonight)
    }

    @Test fun ayudaYPruebaDeAvisosEnXiaomi() {
        org.robolectric.shadows.ShadowBuild.setManufacturer("Xiaomi")
        val start = Sample.newPlan(Clock.now())
        open(start.copy(profile = start.profile!!.copy(remindersEnabled = true)))
        tap("tab.profile")
        tap("profile.test")
        assertEquals(now.plusSeconds(60).toEpochMilli(), alarms.minOf { it.triggerAtMs })
        fire(Alarms.TEST)
        assertEquals("Los avisos te llegan bien", title(Alarms.ID_TEST))
        runCatching { ui.onNodeWithTag("profile.battery").performScrollTo() }
        shot("31-xiaomi")
        tap("profile.autostart")
    }

    @Config(qualifiers = "es-rES-w800dp-h1280dp-xhdpi")
    @Test fun tabletVertical() = tablet("32-tablet-vertical")

    @Config(qualifiers = "es-rES-w1280dp-h800dp-land-xhdpi")
    @Test fun tabletHorizontal() = tablet("33-tablet-horizontal")

    private fun tablet(name: String) {
        open()
        ui.onNodeWithTag("onboarding.name").performTextInput("Prueba")
        shot("$name-bienvenida")
        app.store.update { Sample.weekEight(Clock.now()) }
        ui.waitForIdle()
        shot("$name-hoy")
        tap("tab.calendar")
        shot("$name-calendario")
        tap("tab.progress")
        shot("$name-progreso")
        tap("tab.today")
        tap("today.start")
        tap("session.start")
        pass(65)
        shot("$name-sesion")
    }

    @Test fun aprende() {
        open(Sample.newPlan(Clock.now()))
        tap("tab.learn")
        shot("28-aprende")
        for (s in app.content.content.value.tutorial.sections) {
            tap("learn.${s.id}")
            shot("29-manual-${s.id}")
            tap("nav.back")
        }
        tap("learn.functions")
        tap("learn.function.RF")
        shot("30-funcion")
        tap("nav.back")
        tap("nav.back")
        tap("learn.how-to-session")
        tap("learn.practice")
        tap("session.start")
        pass(13)
        // La práctica no guarda nada.
        assertNull(data.openSession)
        assertNull(title(Alarms.ID_LIVE))
        tap("session.close")
    }
}
