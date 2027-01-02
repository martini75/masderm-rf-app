package com.sharifjano.masdermrf.ui

import android.media.RingtoneManager
import android.os.VibrationEffect
import android.os.Vibrator
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.HelpOutline
import androidx.compose.material.icons.outlined.CheckCircle
import androidx.compose.material.icons.outlined.Pause
import androidx.compose.material.icons.outlined.PowerSettingsNew
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.compose.LocalLifecycleOwner
import androidx.lifecycle.repeatOnLifecycle
import com.sharifjano.masdermrf.Clock
import com.sharifjano.masdermrf.Content
import com.sharifjano.masdermrf.MasdermApp
import com.sharifjano.masdermrf.kit.AppliedBlock
import com.sharifjano.masdermrf.kit.DeviceFunction
import com.sharifjano.masdermrf.kit.DeviceSpec
import com.sharifjano.masdermrf.kit.LocalDay
import com.sharifjano.masdermrf.kit.PlayerEvent
import com.sharifjano.masdermrf.kit.PlayerStage
import com.sharifjano.masdermrf.kit.ScheduledSession
import com.sharifjano.masdermrf.kit.SessionFeedback
import com.sharifjano.masdermrf.kit.SessionPlayer
import com.sharifjano.masdermrf.kit.SessionRecipe
import com.sharifjano.masdermrf.kit.SessionSnapshot
import kotlinx.coroutines.delay

/** Sesión elegida para hacer ahora, con el día del plan al que corresponde. */
class Playable(
    val recipe: SessionRecipe,
    val planDay: LocalDay? = null,
    /** Sesión guardada a medias que se retoma o, con [finishing], se registra como está. */
    val snapshot: SessionSnapshot? = null,
    val finishing: Boolean = false,
    /** Modo de práctica del tutorial: el tiempo va 20 veces más rápido y no se registra nada. */
    val demo: Boolean = false,
) {
    constructor(session: ScheduledSession) : this(session.recipe, session.day)
    constructor(snapshot: SessionSnapshot, finishing: Boolean = false) : this(snapshot.player.recipe, snapshot.planDay, snapshot, finishing)
}

fun Windows.play(session: Playable, onDone: () -> Unit = {}) = show { close ->
    val app = LocalApp.current
    val state = remember { SessionState(app, session) { close(); onDone() } }
    SessionScreen(state)
}

/** La sesión en pantalla: reloj, pasos y registro. Cada paso se guarda en el momento. */
private class SessionState(private val app: MasdermApp, val session: Playable, private val leave: () -> Unit) {
    enum class Stage { CHECKLIST, PLAYING, FEEDBACK }

    val recipe = session.recipe
    val demo = session.demo
    var stage by mutableStateOf(if (session.snapshot == null) Stage.CHECKLIST else Stage.PLAYING)
        private set
    var player by mutableStateOf(session.snapshot?.player ?: SessionPlayer(recipe))
        private set

    /** Segundo actual del reloj de la sesión, para pintarlo. */
    var time by mutableDoubleStateOf(0.0)
        private set
    var pastHalf by mutableStateOf(false)
        private set
    var askClose by mutableStateOf(false)
    var feedback by mutableStateOf(SessionFeedback(recipe.usualLevel, comfort = 4))
    var note by mutableStateOf("")
    private var startedAt = session.snapshot?.startedAt ?: Clock.now().instant

    private fun now(): Double = (Clock.now().instant.toEpochMilli() - startedAt.toEpochMilli()) / 1000.0 * (if (demo) 20 else 1)
    private val snapshot get() = SessionSnapshot(startedAt.toEpochMilli(), session.planDay, player)
    val applied: List<AppliedBlock> get() = player.appliedBlocks(now())
    val canResume: Boolean get() = demo || Clock.now().let { snapshot.canResume(it.instant, it.zone) }

    /** Vuelve a una sesión guardada: pone el reloj al día y sigue donde estaba. */
    fun resumeSaved() {
        if (stage != Stage.PLAYING || session.snapshot == null) return
        apply(player.update(now()), sound = false)
        when {
            stage != Stage.PLAYING -> {}
            session.finishing -> finishHere()
            player.stage == PlayerStage.FINISHED -> stage = Stage.FEEDBACK
            else -> showLive()
        }
    }

    fun start() {
        // Si quedaba una sesión de otra noche sin registrar, se registra antes de empezar esta.
        if (!demo) app.store.update { it.closeExpired(Clock.now()) }
        startedAt = Clock.now().instant
        stage = Stage.PLAYING
        apply(player.start(0.0))
    }

    fun tick(sound: Boolean = true) {
        if (stage != Stage.PLAYING) return
        time = now()
        apply(player.update(time), sound)
    }

    fun confirm() = apply(player.confirmNextFunction(now()))
    fun pause() = apply(player.pause(now()))
    fun resume() = apply(player.resume(now()))
    fun deviceOff() = apply(player.interrupt(now()))

    private fun apply(step: SessionPlayer.Step, sound: Boolean = true) {
        player = step.player
        time = now()
        if (step.events.isEmpty()) return
        keep()
        showLive()
        for (event in step.events) {
            pastHalf = event is PlayerEvent.HalfwayBeep
            if (sound) app.signal(event, demo)
        }
        if (PlayerEvent.SessionFinished in step.events) if (demo) close() else stage = Stage.FEEDBACK
    }

    private fun keep() {
        if (!demo) app.store.update { it.copy(openSession = snapshot) }
    }

    fun showLive() {
        if (!demo && stage == Stage.PLAYING) app.alarms.showLive(snapshot)
    }

    fun closeTapped() = when (stage) {
        Stage.CHECKLIST -> close()
        Stage.PLAYING -> if (demo) close() else askClose = true
        Stage.FEEDBACK -> save()
    }

    /** Guarda la sesión tal y como está para retomarla después. */
    fun keepForLater() {
        apply(player.interrupt(now()), sound = false)
        // Si justo ha acabado la última función, ya se está pidiendo el registro.
        if (stage == Stage.PLAYING) close()
    }

    fun finishHere() {
        player = player.finish(now())
        keep()
        app.alarms.hideLive()
        stage = Stage.FEEDBACK
    }

    fun discard() {
        app.store.update { it.copy(openSession = null) }
        close()
    }

    fun save() {
        val blocks = applied
        app.store.update {
            it.record(recipe, blocks, startedAt, session.planDay, feedback, note.trim(), Clock.now().zone).copy(openSession = null)
        }
        close()
    }

    private fun close() {
        if (!demo) app.alarms.hideLive()
        leave()
    }
}

/** Con la app delante, el aviso es un sonido y una vibración: la pantalla ya dice lo que toca. */
private fun MasdermApp.signal(event: PlayerEvent, demo: Boolean) {
    getSystemService(Vibrator::class.java)?.vibrate(VibrationEffect.createOneShot(120, VibrationEffect.DEFAULT_AMPLITUDE))
    val sounds = event is PlayerEvent.HalfwayBeep || event is PlayerEvent.FunctionFinished ||
        event == PlayerEvent.DeviceAutoOff || event == PlayerEvent.SessionFinished
    if (sounds && !demo) runCatching {
        RingtoneManager.getRingtone(this, RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION))?.play()
    }
}

/** La pantalla estrella: comprobaciones, reproductor sincronizado con el aparato y registro en 15 s. */
@Composable
private fun SessionScreen(state: SessionState) {
    val app = LocalApp.current
    val windows = LocalWindows.current
    val view = LocalView.current
    val lifecycle = LocalLifecycleOwner.current.lifecycle
    DisposableEffect(Unit) {
        if (!state.demo) app.playing = true
        onDispose { if (!state.demo) app.playing = false }
    }
    DisposableEffect(state.stage) {
        view.keepScreenOn = state.stage == SessionState.Stage.PLAYING
        onDispose { view.keepScreenOn = false }
    }
    LaunchedEffect(Unit) {
        state.resumeSaved()
        // Solo con la app delante: detrás avisan las alarmas, y al volver el reloj se pone al día de golpe.
        lifecycle.repeatOnLifecycle(Lifecycle.State.STARTED) {
            state.tick(sound = false)
            while (true) {
                delay(if (state.demo) 50 else 250)
                state.tick()
            }
        }
    }
    BackHandler { state.closeTapped() }

    Column(Modifier.readable().statusBarsPadding().navigationBarsPadding()) {
        val function = state.player.currentBlock?.function
        TopBar(
            if (state.demo) "Práctica" else state.recipe.name,
            right = {
                if (function != null && state.stage != SessionState.Stage.FEEDBACK) {
                    IconButton({ windows.sheet(function.displayName) { FunctionDetail(function) } }) {
                        Icon(Icons.AutoMirrored.Outlined.HelpOutline, "Ayuda sobre ${function.displayName}", tint = LocalBrand.current.coral)
                    }
                }
            },
        ) { BarAction("Cerrar", "session.close", state::closeTapped) }
        when (state.stage) {
            SessionState.Stage.CHECKLIST -> Checklist(state)
            SessionState.Stage.PLAYING -> Player(state)
            SessionState.Stage.FEEDBACK -> Register(state)
        }
    }
    if (state.askClose) CloseDialog(state)
}

@Composable
private fun CloseDialog(state: SessionState) {
    fun then(action: () -> Unit): () -> Unit = { state.askClose = false; action() }
    AlertDialog(
        { state.askClose = false },
        title = { Txt("¿Qué hacemos con esta sesión?", Type.title2) },
        text = {
            Column {
                Gray("Puedes retomarla esta misma noche. Lo que ya has hecho cuenta para el descanso.")
                LinkButton("Guardar y seguir más tarde", "close.keep", onClick = then(state::keepForLater))
                LinkButton("Terminar aquí y registrarla", "close.finish", onClick = then(state::finishHere))
                LinkButton("Borrarla, no he usado el aparato", "close.discard", onClick = then(state::discard))
                LinkButton("Volver a la sesión", "close.back", onClick = then {})
            }
        },
        confirmButton = {},
    )
}

private fun Content.productName(f: DeviceFunction) = product(f)?.name ?: "—"

@Composable
private fun Checklist(state: SessionState) {
    val content = LocalContent.current
    val ask = rememberAskNotifications()
    val first = state.recipe.blocks.first().function
    val items = listOf(
        "Aparato cargado (no se puede usar mientras carga)",
        "Cara limpia",
        "Producto para empezar: ${if (first.recommendedProductID == null) "opcional" else content.productName(first)}",
        "Hoy no he usado productos muy irritantes",
    )
    Column(Modifier.fillMaxSize()) {
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(20.dp), Arrangement.spacedBy(18.dp)) {
            SectionTitle(state.recipe.name)
            Gray(state.recipe.functionsSummary)
            Txt("Antes de empezar", Type.headline)
            for (item in items) Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Icon(Icons.Outlined.CheckCircle, null, Modifier.size(22.dp), tint = LocalBrand.current.coral)
                Txt(item)
            }
        }
        Column(Modifier.padding(20.dp), Arrangement.spacedBy(12.dp)) {
            Gray("Pulsa «Todo listo» a la vez que enciendes el aparato.", footnote = true)
            PrimaryButton("Todo listo, empezar", "session.start") {
                state.start()
                // La primera vez pide permiso para avisar con el teléfono bloqueado; la cuenta ya está en marcha.
                if (!state.demo) ask { allowed -> if (allowed) state.showLive() }
            }
        }
    }
}

@Composable
private fun Player(state: SessionState) {
    val content = LocalContent.current
    val player = state.player
    val block = player.currentBlock ?: return
    val function = block.function
    val guide = content.tutorial.movementGuide(function)
    Column(
        Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(20.dp),
        Arrangement.spacedBy(16.dp), Alignment.CenterHorizontally,
    ) {
        Row(Modifier.fillMaxWidth(), Arrangement.SpaceBetween, Alignment.CenterVertically) {
            Gray("Función ${player.index + 1} de ${state.recipe.blocks.size}", footnote = true, modifier = Modifier.testTag("session.index"))
            block.level?.let { BrandTag("Nivel $it") }
        }
        Txt(function.displayName, Type.large.copy(fontSize = 44.sp, lineHeight = 50.sp, letterSpacing = 4.sp), Modifier.testTag("session.function"))
        Box(Modifier.size(220.dp), Alignment.Center) {
            CoralRing(player.progress(state.time), Modifier.size(196.dp), glow = function != DeviceFunction.COOL)
            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                Txt(
                    timeString(player.remaining(state.time)),
                    Type.large.copy(fontSize = 48.sp, lineHeight = 54.sp, fontFeatureSettings = "tnum"), Modifier.testTag("session.time"),
                )
                Gray(
                    when (player.stage) {
                        PlayerStage.AWAITING_BUTTON -> "para el apagado automático"
                        PlayerStage.DEVICE_OFF -> "aparato apagado"
                        PlayerStage.PAUSED -> "en pausa"
                        else -> if (state.pastHalf) "pasada la mitad" else "restante"
                    },
                    footnote = true,
                )
            }
        }
        // La foto de la guía de movimientos ya enseña la zona.
        if (movementPhoto(guide?.image) == null) FaceZone(function, Modifier.height(110.dp))
        Txt(
            if (function.recommendedProductID == null) "Producto opcional: RF Eyemas o Sérum Trifásico" else "Producto: ${content.productName(function)}",
            Type.callout, align = TextAlign.Center,
        )
        Actions(state)
        if (player.stage == PlayerStage.RUNNING) MovementGuideCard(function, guide, compact = true)
    }
}

@Composable
private fun Actions(state: SessionState) {
    val player = state.player
    val name = player.currentBlock?.function?.displayName.orEmpty()
    when (player.stage) {
        PlayerStage.AWAITING_BUTTON -> {
            Txt(player.instruction, Type.callout, weight = FontWeight.SemiBold, align = TextAlign.Center)
            PrimaryButton("Ya he pulsado", "session.confirm") { state.confirm() }
            SecondaryButton("Pausa", "session.pause", icon = Icons.Outlined.Pause) { state.pause() }
        }
        PlayerStage.DEVICE_OFF -> {
            Txt(player.instruction, Type.callout, align = TextAlign.Center)
            PrimaryButton("Continuar", "session.confirm") { state.confirm() }
            SecondaryButton("Pausa", "session.pause", icon = Icons.Outlined.Pause) { state.pause() }
        }
        PlayerStage.PAUSED -> {
            Txt("Sesión en pausa", Type.headline)
            Txt(
                if (player.appliedSeconds(player.index, 0.0) > 0) {
                    "Progreso guardado: te quedan ${timeString(player.remaining(0.0))} de $name. Si es la batería, cárgalo; no se puede usar " +
                        "mientras carga. Para seguir, enciéndelo, elige $name y pulsa «Seguir». El aparato volverá a contar 4 minutos: " +
                        "apágalo cuando la app te avise."
                } else {
                    "Apaga el aparato manteniendo pulsado el botón. Cuando puedas seguir, enciéndelo, elige $name y pulsa «Seguir»."
                },
                Type.callout, align = TextAlign.Center,
            )
            PrimaryButton("Seguir", "session.resume", state.canResume) { state.resume() }
            if (!state.demo) SecondaryButton("Terminar aquí y registrarla", "session.finish") { state.finishHere() }
        }
        PlayerStage.RUNNING -> {
            if (player.mustTurnOffAfterCurrentBlock) {
                Txt("Apaga el aparato cuando la cuenta llegue a cero.", Type.callout, weight = FontWeight.SemiBold, align = TextAlign.Center)
            }
            SecondaryButton("El aparato se ha apagado", "session.deviceOff", icon = Icons.Outlined.PowerSettingsNew) { state.deviceOff() }
        }
        PlayerStage.READY, PlayerStage.FINISHED -> {}
    }
}

@Composable
private fun Register(state: SessionState) {
    val applied = remember { state.applied }
    Scroll(24.dp) {
        if (applied.sumOf { it.seconds } < state.recipe.totalSeconds) {
            FormSection("Sesión parcial") { for (b in applied) ValueRow(b.function.displayName, timeString(b.seconds.toDouble())) }
        }
        FeedbackSection(state.feedback, { state.feedback = it }, state.note, applied.any { it.function.hasLevels }) { state.note = it }
        PrimaryButton("Guardar", "session.save") { state.save() }
        Gray("Mañana, protección solar. Limpia el cabezal con un paño húmedo.", footnote = true)
    }
}

private val ratings = listOf("😣" to "Incómoda", "🙁" to "Algo incómoda", "😐" to "Normal", "🙂" to "Agradable", "😊" to "Muy agradable")

/**
 * Preguntas de después de la sesión (menos de 15 s). El nivel es lo que marcaba el aparato; la valoración, lo que ha
 * notado la usuaria. Van en apartados distintos, y la valoración sin números, para no confundirlos.
 * COOL no tiene niveles: si es lo único que se ha hecho, [asksLevel] es falso y no se pregunta.
 */
@Composable
fun FeedbackSection(
    feedback: SessionFeedback, onChange: (SessionFeedback) -> Unit, note: String, asksLevel: Boolean, onNote: (String) -> Unit,
) = Column(verticalArrangement = Arrangement.spacedBy(18.dp)) {
    if (asksLevel) {
        FormSection("Nivel del aparato", "El que has usado en la sesión, del 1 al 3.") {
            StepperRow("Nivel ${feedback.level}", feedback.level, DeviceSpec.levels) { onChange(feedback.copy(level = it)) }
        }
    }
    FormSection("¿Qué tal ha ido la sesión?") {
        Row(Modifier.fillMaxWidth().padding(top = 8.dp), Arrangement.spacedBy(8.dp)) {
            for (value in 1..5) RatingButton(value, feedback.comfort == value, Modifier.weight(1f)) { onChange(feedback.copy(comfort = value)) }
        }
        Txt(
            ratings[feedback.comfort - 1].second, Type.callout,
            Modifier.fillMaxWidth().padding(vertical = 8.dp).clearAndSetSemantics {}, weight = FontWeight.SemiBold, align = TextAlign.Center,
        )
    }
    FormSection("¿Has notado algo en la piel?") {
        ToggleRow("Rojez", feedback.redness, "feedback.redness") { onChange(feedback.copy(redness = it)) }
        ToggleRow("Calor", feedback.heat, "feedback.heat") { onChange(feedback.copy(heat = it)) }
        ToggleRow("Picor", feedback.itching, "feedback.itching") { onChange(feedback.copy(itching = it)) }
    }
    InputField(note, "Nota (opcional)", "feedback.note", onNote)
}

@Composable
private fun RatingButton(value: Int, selected: Boolean, modifier: Modifier, onClick: () -> Unit) {
    val brand = LocalBrand.current
    val (face, text) = ratings[value - 1]
    Box(
        modifier.clip(brand.shape).background(if (selected) brand.coral.copy(alpha = 0.15f) else Color.White)
            .border(if (selected) 2.dp else 1.dp, if (selected) brand.coral else brand.gray.copy(alpha = 0.3f), brand.shape)
            .selectable(selected, role = Role.RadioButton, onClick = onClick).testTag("feedback.comfort.$value")
            .semantics { contentDescription = text }.heightIn(min = 48.dp),
        Alignment.Center,
    ) { Txt(face, Type.title2, Modifier.alpha(if (selected) 1f else 0.55f).clearAndSetSemantics {}) }
}

// «Ya la he hecho»

fun Windows.logPast(session: ScheduledSession, onDone: () -> Unit = {}) =
    sheet("Ya la he hecho", "Cancelar") { close -> PastSession(session) { close(); onDone() } }

/** Apunta una sesión hecha sin el temporizador de la app. */
@Composable
private fun PastSession(session: ScheduledSession, close: () -> Unit) {
    val store = LocalApp.current.store
    val data = LocalData.current
    val at = LocalMoment.current
    val tonight = at.tonight
    // Desde la noche que tocaba hasta la de hoy.
    val nights = (0..maxOf(0, session.day.daysTo(tonight))).map { session.day + it }
    var night by remember { mutableStateOf(session.day) }
    var done by remember { mutableStateOf(session.recipe.blocks.indices.toSet()) }
    var feedback by remember { mutableStateOf(SessionFeedback(session.recipe.usualLevel, comfort = 4)) }
    var note by remember { mutableStateOf("") }
    val taken = data.performed(at).any { it.night == night }
    Scroll(24.dp) {
        FormSection(session.recipe.name) {
            if (nights.size > 1) {
                Txt("Noche en que la hiciste", Type.footnote, Modifier.padding(top = 8.dp), LocalBrand.current.gray)
                Dropdown(nights, night, "past.night", { it.longText.capitalized }) { night = it }
            } else {
                ValueRow("Noche", night.longText.capitalized)
            }
            if (taken) {
                Txt("Esa noche ya tiene una sesión registrada. El manual permite 1 al día.", Type.footnote, color = LocalBrand.current.coralDeep)
            }
        }
        FormSection("Funciones que hiciste", "Marca también la que se quedó casi terminada. Cada una cuenta 4 minutos.") {
            session.recipe.blocks.forEachIndexed { i, block ->
                ToggleRow(block.function.displayName, i in done, "past.function.$i") { done = if (it) done + i else done - i }
            }
        }
        FeedbackSection(feedback, { feedback = it }, note, done.any { session.recipe.blocks[it].function.hasLevels }) { note = it }
        PrimaryButton("Guardar", "past.save", done.isNotEmpty() && !taken) {
            val blocks = done.sorted().map { i -> session.recipe.blocks[i].let { AppliedBlock(it.function, it.seconds) } }
            // La hora exacta no se sabe: las 21:00 caen siempre dentro de esa noche.
            val date = if (night == tonight) Clock.now().instant else night.date.atTime(21, 0).atZone(at.zone).toInstant()
            store.update { it.record(session.recipe, blocks, date, session.day, feedback, note.trim(), at.zone) }
            close()
        }
    }
}
