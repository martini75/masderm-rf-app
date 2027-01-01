package com.sharifjano.masdermrf.ui

import android.graphics.BitmapFactory
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.FormatListNumbered
import androidx.compose.material.icons.automirrored.outlined.HelpOutline
import androidx.compose.material.icons.automirrored.outlined.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.outlined.MenuBook
import androidx.compose.material.icons.outlined.AutoAwesome
import androidx.compose.material.icons.outlined.AutoFixHigh
import androidx.compose.material.icons.outlined.Bolt
import androidx.compose.material.icons.outlined.Close
import androidx.compose.material.icons.outlined.GppMaybe
import androidx.compose.material.icons.outlined.GridView
import androidx.compose.material.icons.outlined.Group
import androidx.compose.material.icons.outlined.KeyboardArrowDown
import androidx.compose.material.icons.outlined.KeyboardArrowUp
import androidx.compose.material.icons.outlined.Mail
import androidx.compose.material.icons.outlined.PlayCircle
import androidx.compose.material.icons.outlined.ShoppingBag
import androidx.compose.material.icons.outlined.SmartDisplay
import androidx.compose.material.icons.outlined.WaterDrop
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.ImageBitmap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.unit.dp
import coil3.compose.AsyncImage
import com.sharifjano.masdermrf.BrandConfig
import com.sharifjano.masdermrf.Product
import com.sharifjano.masdermrf.TutorialContent
import com.sharifjano.masdermrf.kit.DeviceFunction
import com.sharifjano.masdermrf.kit.LimitGroup
import com.sharifjano.masdermrf.kit.SessionRecipe

/** El contenido nombra los iconos como en iPhone; aquí se usa el equivalente de Android. */
private fun icon(name: String): ImageVector = when (name) {
    "play.rectangle" -> Icons.Outlined.SmartDisplay
    "wand.and.rays" -> Icons.Outlined.AutoFixHigh
    "bolt" -> Icons.Outlined.Bolt
    "square.grid.2x2" -> Icons.Outlined.GridView
    "list.number" -> Icons.Outlined.FormatListNumbered
    "drop" -> Icons.Outlined.WaterDrop
    "sparkles" -> Icons.Outlined.AutoAwesome
    "exclamationmark.shield" -> Icons.Outlined.GppMaybe
    "questionmark.circle" -> Icons.AutoMirrored.Outlined.HelpOutline
    "person.2" -> Icons.Outlined.Group
    "envelope" -> Icons.Outlined.Mail
    else -> Icons.AutoMirrored.Outlined.MenuBook
}

/** Tutorial navegable basado en el manual. El contenido viene de tutorial.json y brand.json. */
@Composable
fun LearnScreen() {
    val nav = LocalNav.current
    var query by rememberSaveable { mutableStateOf("") }
    val q = query.trim().lowercase()
    val sections = LocalContent.current.tutorial.sections.filter { s ->
        val texts = listOf(s.title, s.body.orEmpty()) + s.steps.orEmpty() + s.parts.orEmpty().flatMap { listOf(it.name, it.text) }
        q.isEmpty() || texts.any { q in it.lowercase() }
    }
    Scroll(0.dp) {
        InputField(query, "Buscar en el manual", "learn.search") { query = it }
        for (s in sections) {
            ListRow(s.title, "learn.${s.id}", icon(s.icon)) { nav.push(s.title) { TutorialSection(s) } }
        }
        LegalNotice()
    }
}

@Composable
private fun ListRow(text: String, tag: String, icon: ImageVector? = null, detail: String? = null, badge: String? = null, onClick: () -> Unit) {
    val brand = LocalBrand.current
    Row(
        Modifier.fillMaxWidth().clickable(role = Role.Button, onClick = onClick).testTag(tag).heightIn(min = 54.dp).padding(vertical = 8.dp),
        Arrangement.spacedBy(12.dp), Alignment.CenterVertically,
    ) {
        if (icon != null) Icon(icon, null, tint = brand.coral)
        Txt(text, if (detail == null) Type.body else Type.headline)
        Gray(detail.orEmpty(), footnote = true, modifier = Modifier.weight(1f))
        if (badge != null) BrandTag(badge)
        Icon(Icons.AutoMirrored.Outlined.KeyboardArrowRight, null, tint = brand.gray)
    }
    Line()
}

@Composable
private fun TutorialSection(section: TutorialContent.Section) {
    val brand = LocalBrand.current
    val content = LocalContent.current
    val nav = LocalNav.current
    val windows = LocalWindows.current
    var part by remember { mutableStateOf<TutorialContent.Part?>(null) }
    Scroll {
        brand.config.videos.firstOrNull { it.id == section.videoID }?.let { VideoCard(it) }
        section.body?.let { Txt(it) }
        section.parts?.let { parts -> Column { for (p in parts) ListRow(p.name, "learn.part") { part = p } } }
        section.steps?.forEachIndexed { i, step ->
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                Txt("${i + 1}", Type.headline, color = brand.coral)
                Txt(step)
            }
        }
        when (section.id) {
            "functions" -> Column {
                for (f in DeviceFunction.entries) {
                    ListRow(f.displayName, "learn.function.${f.name}", detail = f.zone.displayName, badge = "RF".takeIf { f.usesRadiofrequency }) {
                        nav.push(f.displayName) { FunctionDetail(f) }
                    }
                }
            }
            "products" -> for (p in content.products) Column {
                ProductImage(p)
                Txt(p.name, Type.headline, Modifier.padding(top = 8.dp))
                Gray(p.subtitle, footnote = true)
                BuyLink(p)
            }
            "faq" -> Column { for (f in content.tutorial.faq) Question(f) }
            "real-experiences" -> for (v in brand.config.videos.filter { "real-experiences" in it.placement }) VideoCard(v)
            "how-to-session" -> PrimaryButton("Practicar ahora", "learn.practice") { windows.play(Playable(SessionRecipe.officialA, demo = true)) }
        }
    }
    part?.let {
        AlertDialog(
            { part = null }, title = { SectionTitle(it.name) }, text = { Txt(it.text) },
            confirmButton = { TextButton({ part = null }) { Txt("Cerrar", color = brand.coral) } },
        )
    }
}

@Composable
private fun Question(f: TutorialContent.Faq) {
    var open by rememberSaveable { mutableStateOf(false) }
    Row(
        Modifier.fillMaxWidth().clickable(role = Role.Button) { open = !open }.padding(vertical = 12.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Txt(f.q, Type.body, Modifier.weight(1f), weight = FontWeight.SemiBold)
        Icon(if (open) Icons.Outlined.KeyboardArrowUp else Icons.Outlined.KeyboardArrowDown, if (open) "Cerrar" else "Abrir", tint = LocalBrand.current.coral)
    }
    if (open) Txt(f.a, Type.callout, Modifier.padding(bottom = 12.dp))
    Line()
}

@Composable
fun FunctionDetail(function: DeviceFunction) {
    val content = LocalContent.current
    Scroll(16.dp) {
        Box(Modifier.fillMaxWidth(), Alignment.Center) { FaceZone(function, Modifier.height(220.dp)) }
        SectionTitle("Tecnologías")
        Txt(function.technologies.joinToString(" · "))
        SectionTitle("Zona")
        Txt(function.zone.displayName)
        SectionTitle("Producto")
        val product = content.product(function)
        Txt(product?.name ?: "Opcional: RF Eyemas o Sérum Trifásico")
        product?.let { BuyLink(it) }
        function.usageNote?.let { Gray(it) }
        SectionTitle("Movimientos")
        MovementGuideCard(function, content.tutorial.movementGuide(function))
        SectionTitle("Límite")
        Txt(
            when (function.limitGroup) {
                LimitGroup.RADIOFREQUENCY -> "Con RF: máximo 8 minutos por sesión sumando CLEAN, IMPORT, RF y EYE. Noches alternas."
                LimitGroup.NON_RADIOFREQUENCY -> "Sin RF: máximo 8 minutos por sesión sumando EMS y JAW. Noches alternas."
                LimitGroup.COOL -> "Puede ser diario, máximo 4 minutos."
            },
        )
    }
}

/** Foto de la guía de movimientos, de las que trae la app. */
@Composable
fun movementPhoto(name: String?): ImageBitmap? {
    val assets = LocalContext.current.assets
    return remember(name) {
        name?.let { runCatching { assets.open("movimientos/$it.jpg").use(BitmapFactory::decodeStream).asImageBitmap() }.getOrNull() }
    }
}

/** Foto con las flechas, movimiento y zonas. En la sesión ([compact]) la foto es más pequeña y se amplía al tocarla. */
@Composable
fun MovementGuideCard(function: DeviceFunction, guide: TutorialContent.MovementGuide?, compact: Boolean = false) {
    val brand = LocalBrand.current
    val windows = LocalWindows.current
    val photo = movementPhoto(guide?.image)
    Card(spacing = 8.dp) {
        if (photo != null) {
            Image(
                photo, "Movimientos de ${function.displayName}. Toca para ampliar.",
                Modifier.fillMaxWidth().heightIn(max = if (compact) 190.dp else 420.dp).clip(brand.shape)
                    .clickable(role = Role.Button) { windows.show { close -> Zoom(photo, close) } },
                contentScale = ContentScale.Fit,
            )
        }
        Txt("Movimientos · ${function.displayName}", Type.footnote, color = brand.coral, weight = FontWeight.SemiBold)
        if (guide == null) Txt("Desliza despacio, hacia arriba y en círculos. Evita la nuez.", Type.callout) else {
            Txt(guide.movement, Type.callout, weight = FontWeight.SemiBold)
            for (step in guide.steps) Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Box(Modifier.padding(top = 8.dp).size(5.dp).clip(CircleShape).background(brand.coral))
                // «Frente: círculos…»: la zona en negrita.
                val cut = step.indexOf(':') + 1
                androidx.compose.material3.Text(
                    buildAnnotatedString {
                        withStyle(SpanStyle(fontWeight = FontWeight.Bold)) { append(step.take(cut)) }
                        append(step.drop(cut))
                    },
                    color = brand.ink, style = Type.callout,
                )
            }
            guide.note?.let { Gray(it, footnote = true) }
        }
    }
}

@Composable
private fun Zoom(photo: ImageBitmap, close: () -> Unit) {
    BackHandler(onBack = close)
    Box(Modifier.fillMaxSize().background(Color.Black)) {
        Image(photo, null, Modifier.fillMaxSize(), contentScale = ContentScale.Fit)
        IconButton(close, Modifier.align(Alignment.TopEnd).statusBarsPadding().padding(8.dp)) { Icon(Icons.Outlined.Close, "Cerrar", tint = Color.White) }
    }
}

/** Vídeo oficial: se ve la portada y al tocarla se abre a pantalla completa. */
@Composable
private fun VideoCard(video: BrandConfig.Video) {
    val windows = LocalWindows.current
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Box(
            Modifier.fillMaxWidth().aspectRatio(16 / 9f).background(Color(0xFF3A3A3A))
                .clickable(role = Role.Button) { windows.show { close -> FullScreenVideo(video.url, close) } }
                .semantics { contentDescription = "Reproducir ${video.title}" },
            Alignment.Center,
        ) {
            AsyncImage(video.poster, null, Modifier.fillMaxSize(), contentScale = ContentScale.Crop)
            Icon(Icons.Outlined.PlayCircle, null, Modifier.size(60.dp), tint = Color.White)
        }
        Gray(video.title, footnote = true)
    }
}

/** Foto del producto de la tienda; mientras carga o si no hay red, el icono de siempre. */
@Composable
private fun ProductImage(product: Product) {
    var loaded by remember { mutableStateOf(false) }
    Box(Modifier.fillMaxWidth().height(160.dp), Alignment.Center) {
        if (!loaded) Icon(Icons.Outlined.WaterDrop, null, Modifier.size(40.dp), tint = LocalBrand.current.coral)
        AsyncImage(product.imageURL, product.name, Modifier.fillMaxSize().padding(8.dp), contentScale = ContentScale.Fit, onSuccess = { loaded = true })
    }
}

@Composable
private fun BuyLink(product: Product) {
    val context = LocalContext.current
    val url = product.url ?: return
    LinkButton("Comprar ${product.name}", icon = Icons.Outlined.ShoppingBag) { context.openLink(url) }
}
