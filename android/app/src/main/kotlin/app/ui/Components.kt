package com.sharifjano.masdermrf.ui

import android.provider.Settings
import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Check
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.remember
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.Path
import androidx.compose.ui.graphics.PathEffect
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.DrawScope
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.clearAndSetSemantics
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.heading
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sharifjano.masdermrf.kit.DeviceFunction
import com.sharifjano.masdermrf.kit.LEGAL_NOTICE
import com.sharifjano.masdermrf.kit.TreatmentZone

/** Contenido de una pantalla, con desplazamiento. */
@Composable
fun Scroll(spacing: Dp = 18.dp, content: @Composable ColumnScope.() -> Unit) = Column(
    Modifier.fillMaxWidth().verticalScroll(rememberScrollState()).padding(20.dp),
    verticalArrangement = Arrangement.spacedBy(spacing), content = content,
)

@Composable
fun SectionTitle(text: String, modifier: Modifier = Modifier) {
    val type = LocalBrand.current.config.typography
    Txt(
        if (type.uppercaseSectionTitles) text.uppercase() else text,
        Type.callout.copy(letterSpacing = type.sectionTitleTracking.sp), modifier.semantics { heading() },
    )
}

/** Recuadro gris en el que va casi todo. */
@Composable
fun Card(modifier: Modifier = Modifier, spacing: Dp = 12.dp, content: @Composable ColumnScope.() -> Unit) = Column(
    modifier.fillMaxWidth().background(LocalBrand.current.muted).padding(16.dp),
    verticalArrangement = Arrangement.spacedBy(spacing), content = content,
)

@Composable
fun PrimaryButton(text: String, tag: String = "", enabled: Boolean = true, onClick: () -> Unit) {
    val brand = LocalBrand.current
    BrandButton(text, tag, enabled, null, Color.White, Modifier.background(if (enabled) brand.coral else brand.gray.copy(alpha = 0.4f)), onClick)
}

@Composable
fun SecondaryButton(text: String, tag: String = "", enabled: Boolean = true, icon: ImageVector? = null, onClick: () -> Unit) {
    val brand = LocalBrand.current
    val ink = if (enabled) brand.ink else brand.gray.copy(alpha = 0.5f)
    BrandButton(text, tag, enabled, icon, ink, Modifier.background(brand.surface).border(1.dp, ink, brand.shape), onClick)
}

@Composable
private fun BrandButton(
    text: String, tag: String, enabled: Boolean, icon: ImageVector?, color: Color, look: Modifier, onClick: () -> Unit,
) = Row(
    Modifier.fillMaxWidth().clip(LocalBrand.current.shape).then(look)
        .clickable(enabled, role = Role.Button, onClick = onClick).testTag(tag)
        .heightIn(min = 50.dp).padding(horizontal = 14.dp, vertical = 10.dp),
    Arrangement.Center, Alignment.CenterVertically,
) {
    if (icon != null) {
        Icon(icon, null, Modifier.size(18.dp), tint = color)
        Spacer(Modifier.width(8.dp))
    }
    Txt(text.uppercase(), Type.callout.copy(letterSpacing = 1.sp), color = color, weight = FontWeight.SemiBold, align = TextAlign.Center)
}

/** Acción escrita en coral, como un enlace. */
@Composable
fun LinkButton(text: String, tag: String = "", label: String? = null, enabled: Boolean = true, icon: ImageVector? = null, onClick: () -> Unit) {
    val color = if (enabled) LocalBrand.current.coral else LocalBrand.current.gray.copy(alpha = 0.5f)
    Row(
        Modifier.clickable(enabled, role = Role.Button, onClick = onClick).testTag(tag)
            .then(if (label == null) Modifier else Modifier.semantics { contentDescription = label })
            .heightIn(min = 44.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (icon != null) {
            Icon(icon, null, Modifier.size(18.dp), tint = color)
            Spacer(Modifier.width(6.dp))
        }
        Txt(text, Type.callout, color = color, weight = FontWeight.SemiBold)
    }
}

/** Etiqueta pequeña coral con texto blanco. */
@Composable
fun BrandTag(text: String) = Txt(
    text.uppercase(), Type.caption2.copy(letterSpacing = 0.8.sp),
    Modifier.background(LocalBrand.current.coralDeep).padding(horizontal = 6.dp, vertical = 3.dp), Color.White, FontWeight.SemiBold,
)

@Composable
fun Gray(text: String, footnote: Boolean = false, modifier: Modifier = Modifier) =
    Txt(text, if (footnote) Type.footnote else Type.callout, modifier, LocalBrand.current.gray)

@Composable
fun Notice(text: String) {
    val coral = LocalBrand.current.coral
    Txt(
        text, Type.callout,
        Modifier.fillMaxWidth().background(coral.copy(alpha = 0.1f))
            .drawBehind { drawRect(coral, size = Size(3.dp.toPx(), size.height)) }.padding(12.dp),
    )
}

@Composable
fun Line() = Box(Modifier.fillMaxWidth().height(1.dp).background(Color(0xFFE2E2E2)))

/** Fila de cajas con la misma altura: todas crecen hasta la más alta, también con letra grande. */
@Composable
fun StatRow(content: @Composable RowScope.() -> Unit) =
    Row(Modifier.fillMaxWidth().height(IntrinsicSize.Max), Arrangement.spacedBy(12.dp), content = content)

@Composable
fun RowScope.StatBox(value: String, label: String) = Column(
    Modifier.weight(1f).fillMaxHeight().background(LocalBrand.current.muted).padding(12.dp)
        .clearAndSetSemantics { contentDescription = "$value $label" },
) {
    Txt(value, Type.title)
    Txt(label, Type.caption, color = LocalBrand.current.gray)
}

@Composable
fun LegalNotice() {
    val brand = LocalBrand.current
    if (!brand.config.isOfficial) {
        Txt(LEGAL_NOTICE, Type.caption2, Modifier.fillMaxWidth().padding(vertical = 8.dp), brand.gray, align = TextAlign.Center)
    }
}

@Composable
fun DayKindLegend() {
    val brand = LocalBrand.current
    val kinds = listOf(
        brand.coral to "Sesión", brand.coralSoft.copy(alpha = 0.35f) to "Solo COOL", brand.ink to "Hecha",
        brand.gray.copy(alpha = 0.3f) to "Aplazada",
    )
    FlowRow(horizontalArrangement = Arrangement.spacedBy(14.dp), verticalArrangement = Arrangement.spacedBy(4.dp)) {
        for ((color, text) in kinds) Row(verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.size(10.dp).background(color))
            Spacer(Modifier.width(4.dp))
            Txt(text, Type.caption)
        }
    }
}

// Anillos

@Composable
fun CoralRing(progress: Float, modifier: Modifier = Modifier, glow: Boolean = false, width: Dp = 14.dp, track: Color = LocalBrand.current.muted) {
    val coral = LocalBrand.current.coral
    val shown by animateFloatAsState(progress, tween(500, easing = LinearEasing), label = "anillo")
    Canvas(modifier) {
        ring(track, 0f, 1f, width)
        // El brillo recuerda a la luz LED roja del aparato.
        if (glow) for (i in 1..4) ring(coral.copy(alpha = 0.07f), 0f, shown, width + (i * 5).dp, width)
        ring(coral, 0f, shown, width)
    }
}

/** Trozo de anillo, de 0 a 1 empezando arriba. */
private fun DrawScope.ring(color: Color, from: Float, to: Float, width: Dp, inset: Dp = width) {
    val w = inset.toPx()
    drawArc(
        color, -90 + 360 * from, 360 * (to - from), false, Offset(w / 2, w / 2),
        Size(size.width - w, size.height - w), style = Stroke(width.toPx()),
    )
}

/** Anillo partido en tramos, uno por sesión de la semana. */
@Composable
fun SegmentRing(done: Int, total: Int, modifier: Modifier = Modifier) {
    val brand = LocalBrand.current
    Canvas(modifier) {
        val gap = if (total > 1) 0.012f else 0f
        for (i in 0 until total) {
            ring(if (i < done) brand.coral else brand.coralSoft.copy(alpha = 0.3f), i / total.toFloat() + gap, (i + 1) / total.toFloat() - gap, 9.dp)
        }
    }
}

@Composable
fun RingCheck(size: Dp) = Icon(Icons.Outlined.Check, null, Modifier.size(size), tint = LocalBrand.current.coral)

// Rostro con la zona de la función

private val DeviceFunction.zoneLabel get() = "Zona: ${zone.displayName}. Movimientos ascendentes y circulares."

/** La persona ha quitado las animaciones en los ajustes del teléfono. */
@Composable
fun reduceMotion(): Boolean {
    val resolver = LocalContext.current.contentResolver
    return remember { Settings.Global.getFloat(resolver, Settings.Global.ANIMATOR_DURATION_SCALE, 1f) == 0f }
}

/** Ilustración de rostro con la zona en coral, las trayectorias en movimiento y las zonas prohibidas sombreadas. */
@Composable
fun FaceZone(function: DeviceFunction, modifier: Modifier = Modifier) {
    val brand = LocalBrand.current
    val phase = if (reduceMotion()) 0f else {
        val value by rememberInfiniteTransition(label = "rostro")
            .animateFloat(0f, 1f, infiniteRepeatable(tween(1570), RepeatMode.Reverse), label = "fase")
        value
    }
    Canvas(modifier.aspectRatio(0.8f).semantics { contentDescription = function.zoneLabel }) {
        val w = size.width
        val h = size.height
        fun oval(color: Color, x: Float, y: Float, ow: Float, oh: Float, style: androidx.compose.ui.graphics.drawscope.DrawStyle = androidx.compose.ui.graphics.drawscope.Fill) =
            drawOval(color, Offset(w * x, h * y), Size(w * ow, h * oh), style = style)

        val soft = brand.coral.copy(alpha = 0.18f)
        when (function.zone) {
            TreatmentZone.EYE_CONTOUR -> {
                oval(soft, 0.30f, 0.33f, 0.16f, 0.08f)
                oval(soft, 0.54f, 0.33f, 0.16f, 0.08f)
            }
            TreatmentZone.NECK_AND_JAW ->
                drawRoundRect(soft, Offset(w * 0.25f, h * 0.55f), Size(w * 0.5f, h * 0.42f), CornerRadius(w * 0.13f))
            else -> {
                oval(soft, 0.22f, 0.06f, 0.56f, 0.72f)
                if (function.zone == TreatmentZone.FACE_AND_NECK) drawRect(soft, Offset(w * 0.36f, h * 0.74f), Size(w * 0.28f, h * 0.24f))
            }
        }
        // Zonas prohibidas: boca, ojos y nuez.
        val forbidden = brand.ink.copy(alpha = 0.25f)
        oval(forbidden, 0.42f, 0.58f, 0.16f, 0.05f)
        oval(forbidden, 0.33f, 0.34f, 0.10f, 0.04f)
        oval(forbidden, 0.57f, 0.34f, 0.10f, 0.04f)
        oval(forbidden, 0.46f, 0.84f, 0.08f, 0.05f)

        val thin = 1.dp.toPx()
        oval(brand.ink, 0.22f, 0.06f, 0.56f, 0.72f, Stroke(thin))
        drawLine(brand.ink, Offset(w * 0.38f, h * 0.74f), Offset(w * 0.36f, h * 0.98f), thin)
        drawLine(brand.ink, Offset(w * 0.62f, h * 0.74f), Offset(w * 0.64f, h * 0.98f), thin)

        val dash = 4.dp.toPx()
        for ((x, side) in listOf(0.32f to -1, 0.68f to 1)) {
            val y0 = h * (0.62f - 0.05f * phase)
            val y1 = h * (0.30f - 0.05f * phase)
            val path = Path().apply {
                moveTo(w * x, y0)
                quadraticTo(w * (x + side * 0.08f), (y0 + y1) / 2, w * (x + side * 0.04f), y1)
            }
            drawPath(path, brand.coral, style = Stroke(2.dp.toPx(), cap = StrokeCap.Round, pathEffect = PathEffect.dashPathEffect(floatArrayOf(dash, dash))))
        }
    }
}
