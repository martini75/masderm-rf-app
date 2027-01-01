package com.sharifjano.masdermrf.ui

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.Immutable
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.sharifjano.masdermrf.BrandConfig
import com.sharifjano.masdermrf.Content
import com.sharifjano.masdermrf.MasdermApp
import com.sharifjano.masdermrf.kit.AppData
import com.sharifjano.masdermrf.kit.LocalDay
import com.sharifjano.masdermrf.kit.Moment
import java.time.Instant
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

/** Colores y formas de la marca. Salen de brand.json: las pantallas solo usan esto. */
@Immutable
class Brand(val config: BrandConfig) {
    private fun color(hex: String) = Color(0xFF000000 or hex.removePrefix("#").toLong(16))
    val coral = color(config.palette.brandCoral)
    val coralSoft = color(config.palette.brandCoralSoft)
    val coralDeep = color(config.palette.brandCoralDeep)
    val surface = color(config.palette.surface)
    val muted = color(config.palette.surfaceMuted)
    val ink = color(config.palette.ink)
    val gray = color(config.palette.inkSecondary)
    val shape = RoundedCornerShape(config.cornerRadius.dp)
}

val LocalApp = staticCompositionLocalOf<MasdermApp> { error("Sin app") }
val LocalContent = staticCompositionLocalOf<Content> { error("Sin contenido") }
val LocalBrand = staticCompositionLocalOf<Brand> { error("Sin marca") }

/** Los datos guardados y la hora, para todas las pantallas. Se redibujan solas cuando cambian. */
val LocalData = staticCompositionLocalOf<AppData> { error("Sin datos") }
val LocalMoment = staticCompositionLocalOf<Moment> { error("Sin hora") }

object Type {
    private fun style(size: Int, line: Int, weight: FontWeight = FontWeight.Normal) =
        TextStyle(fontSize = size.sp, lineHeight = line.sp, fontWeight = weight)

    val large = style(32, 39, FontWeight.Light)
    val title = style(27, 33, FontWeight.Light)
    val title2 = style(21, 27, FontWeight.SemiBold)
    val headline = style(17, 23, FontWeight.SemiBold)
    val body = style(16, 23)
    val callout = style(15, 21)
    val footnote = style(13, 18)
    val caption = style(12, 16)
    val caption2 = style(11, 14)
}

@Composable
fun BrandTheme(config: BrandConfig, content: @Composable () -> Unit) {
    val brand = remember(config) { Brand(config) }
    val colors = lightColorScheme(
        primary = brand.coral, onPrimary = Color.White,
        primaryContainer = brand.coral, onPrimaryContainer = Color.White,
        secondaryContainer = brand.coral.copy(alpha = 0.15f).over(brand.surface), onSecondaryContainer = brand.ink,
        tertiaryContainer = brand.coral.copy(alpha = 0.15f).over(brand.surface), onTertiaryContainer = brand.ink,
        background = brand.surface, onBackground = brand.ink,
        surface = brand.surface, onSurface = brand.ink, onSurfaceVariant = brand.gray,
        surfaceVariant = brand.muted,
        surfaceContainerLowest = brand.surface, surfaceContainerLow = brand.surface, surfaceContainer = brand.surface,
        surfaceContainerHigh = brand.surface, surfaceContainerHighest = brand.muted,
        outline = brand.gray, outlineVariant = Color(0xFFDDDDDD),
        error = brand.coralDeep,
    )
    MaterialTheme(colorScheme = colors) { CompositionLocalProvider(LocalBrand provides brand, content = content) }
}

private fun Color.over(back: Color) = Color(
    red * alpha + back.red * (1 - alpha), green * alpha + back.green * (1 - alpha), blue * alpha + back.blue * (1 - alpha),
)

@Composable
fun Txt(
    text: String,
    style: TextStyle = Type.body,
    modifier: Modifier = Modifier,
    color: Color = LocalBrand.current.ink,
    weight: FontWeight? = null,
    align: TextAlign? = null,
    maxLines: Int = Int.MAX_VALUE,
) = Text(text, modifier, color, style = style, fontWeight = weight, textAlign = align, maxLines = maxLines, overflow = TextOverflow.Ellipsis)

// Fechas y horas, siempre en español.

private val spanish: Locale = Locale.forLanguageTag("es-ES")
private fun LocalDay.format(pattern: String) = date.format(DateTimeFormatter.ofPattern(pattern, spanish))

/** «lunes». */
val LocalDay.weekdayText get() = format("EEEE")

/** «lunes, 21 de diciembre». */
val LocalDay.longText get() = format("EEEE, d 'de' MMMM")

/** «21 de diciembre». */
val LocalDay.dayMonthText get() = format("d 'de' MMMM")

/** «21 dic». */
val LocalDay.shortText get() = format("d MMM").removeSuffix(".")

/** «21 dic 2026». */
val LocalDay.dateText get() = format("d MMM yyyy")
val LocalDay.monthShort get() = format("MMM").removeSuffix(".")
val LocalDay.monthYear get() = format("MMMM yyyy").capitalized
val LocalDay.weekdayDay get() = format("EEEE d").capitalized

fun Instant.timeText(zone: ZoneId): String = atZone(zone).format(DateTimeFormatter.ofPattern("H:mm"))
fun clockText(hour: Int, minute: Int): String = "%d:%02d".format(hour, minute)

/** «4:00», redondeando hacia arriba. */
fun timeString(seconds: Double): String {
    val total = kotlin.math.ceil(seconds).toInt()
    return "%d:%02d".format(total / 60, total % 60)
}

/** Primera letra en mayúscula, el resto igual. */
val String.capitalized get() = replaceFirstChar { it.titlecase(spanish) }
