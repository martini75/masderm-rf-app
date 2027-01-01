package com.sharifjano.masdermrf.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.outlined.ArrowBack
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveableStateHolder
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.layout.wrapContentWidth

/** Una pantalla dentro de una pila: su título y lo que enseña. */
class Page(val title: String, val content: @Composable () -> Unit)

/** Pila de pantallas de una pestaña o de una ventana. */
class Nav(root: Page) {
    val pages = mutableStateListOf(root)
    fun push(title: String, content: @Composable () -> Unit) { pages += Page(title, content) }
    fun pop() { if (pages.size > 1) pages.removeAt(pages.lastIndex) }
}

/** Ventanas a pantalla completa por encima de las pestañas: la sesión, posponer, valorar la piel… */
class Windows {
    val open = mutableStateListOf<@Composable (close: () -> Unit) -> Unit>()

    fun show(content: @Composable (close: () -> Unit) -> Unit) { open += content }

    /** Ventana con barra, título y botón de salir. */
    fun sheet(title: String, exit: String = "Cerrar", content: @Composable (close: () -> Unit) -> Unit) = show { close ->
        val nav = remember { Nav(Page(title) { content(close) }) }
        NavHost(nav, exit, close)
    }
}

val LocalNav = staticCompositionLocalOf<Nav> { error("Sin navegación") }
val LocalWindows = staticCompositionLocalOf<Windows> { error("Sin ventanas") }

/** Lo tapado por una ventana tampoco existe para el lector de pantalla. */
fun Modifier.hiddenWhen(covered: Boolean) = if (covered) clearAndSetSemantics {} else this

@Composable
fun WindowHost(windows: Windows) {
    windows.open.forEachIndexed { i, window ->
        androidx.compose.runtime.key(i) {
            val close: () -> Unit = remember(window) { { windows.open.remove(window) } }
            Box(
                Modifier.fillMaxSize().hiddenWhen(i < windows.open.lastIndex).background(LocalBrand.current.surface)
                    // Lo que hay debajo no se puede tocar.
                    .pointerInput(Unit) {},
            ) { window(close) }
        }
    }
}

/** En una tablet el contenido va centrado y no se estira de lado a lado. En un teléfono no cambia nada. */
fun Modifier.readable() = fillMaxSize().wrapContentWidth().widthIn(max = 640.dp).fillMaxWidth()

/** Enseña la última pantalla de la pila con su barra. Conserva por dónde iba cada una. */
@Composable
fun NavHost(nav: Nav, exit: String? = null, onExit: () -> Unit = {}) {
    val saved = rememberSaveableStateHolder()
    val depth = nav.pages.size
    BackHandler(enabled = depth > 1 || exit != null) { if (nav.pages.size > 1) nav.pop() else onExit() }
    androidx.compose.runtime.CompositionLocalProvider(LocalNav provides nav) {
        Column(Modifier.readable().statusBarsPadding().then(if (exit != null) Modifier.navigationBarsPadding() else Modifier).imePadding()) {
            TopBar(nav.pages.last().title, large = depth == 1 && exit == null) {
                if (depth > 1) BackArrow(nav::pop) else if (exit != null) BarAction(exit, "window.exit", onExit)
            }
            val page = nav.pages.last()
            saved.SaveableStateProvider("$depth-${page.title}") { page.content() }
        }
    }
}

@Composable
private fun BackArrow(onClick: () -> Unit) = IconButton(onClick, Modifier.testTag("nav.back")) {
    Icon(Icons.AutoMirrored.Outlined.ArrowBack, "Atrás", tint = LocalBrand.current.coral)
}

@Composable
fun BarAction(text: String, tag: String, onClick: () -> Unit) = Txt(
    text, Type.body,
    Modifier.clickable(role = Role.Button, onClick = onClick).testTag(tag).padding(horizontal = 16.dp, vertical = 13.dp), LocalBrand.current.coral,
)

@Composable
fun TopBar(title: String, large: Boolean = false, right: @Composable () -> Unit = {}, left: @Composable () -> Unit = {}) =
    Box(Modifier.fillMaxWidth().heightIn(min = 52.dp)) {
        if (large) {
            Txt(title, Type.title2, Modifier.align(Alignment.CenterStart).padding(horizontal = 20.dp).semantics { heading() })
        } else {
            Txt(
                title, Type.headline, Modifier.align(Alignment.Center).padding(horizontal = 92.dp).semantics { heading() },
                weight = FontWeight.SemiBold, align = TextAlign.Center, maxLines = 2,
            )
        }
        Box(Modifier.align(Alignment.CenterStart)) { left() }
        Box(Modifier.align(Alignment.CenterEnd)) { right() }
    }
