package com.sharifjano.masdermrf.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.selection.selectable
import androidx.compose.foundation.selection.toggleable
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.outlined.Add
import androidx.compose.material.icons.outlined.ArrowDropDown
import androidx.compose.material.icons.outlined.Remove
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DatePicker
import androidx.compose.material3.DatePickerDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.SelectableDates
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.TextButton
import androidx.compose.foundation.text.input.TextFieldLineLimits
import androidx.compose.foundation.text.input.rememberTextFieldState
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.material3.TimePicker
import androidx.compose.material3.rememberDatePickerState
import androidx.compose.material3.rememberTimePickerState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.testTag
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.sharifjano.masdermrf.kit.LocalDay
import java.time.LocalDate
import kotlinx.coroutines.flow.drop

@Composable
fun FormSection(title: String? = null, footer: String? = null, content: @Composable ColumnScope.() -> Unit) =
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        if (title != null) SectionTitle(title)
        Column(Modifier.fillMaxWidth().background(LocalBrand.current.muted).padding(horizontal = 16.dp, vertical = 6.dp), content = content)
        if (footer != null) Gray(footer, footnote = true)
    }

@Composable
fun ToggleRow(text: String, checked: Boolean, tag: String = "", style: TextStyle = Type.body, onChange: (Boolean) -> Unit) = Row(
    Modifier.fillMaxWidth().toggleable(checked, role = Role.Switch, onValueChange = onChange).testTag(tag).heightIn(min = 52.dp).padding(vertical = 6.dp),
    verticalAlignment = Alignment.CenterVertically,
) {
    Txt(text, style, Modifier.weight(1f))
    Spacer(Modifier.width(12.dp))
    val off = LocalBrand.current.gray
    Switch(
        checked, null,
        colors = SwitchDefaults.colors(uncheckedTrackColor = Color.White, uncheckedBorderColor = off, uncheckedThumbColor = off),
    )
}

@Composable
fun ValueRow(label: String, value: String, tag: String = "", onClick: (() -> Unit)? = null) = Row(
    Modifier.fillMaxWidth().then(if (onClick == null) Modifier else Modifier.clickable(role = Role.Button, onClick = onClick)).testTag(tag)
        .heightIn(min = 48.dp).padding(vertical = 8.dp),
    Arrangement.SpaceBetween, Alignment.CenterVertically,
) {
    Txt(label, Type.body)
    Spacer(Modifier.width(16.dp))
    val brand = LocalBrand.current
    Txt(value, Type.body, Modifier.weight(1f), if (onClick == null) brand.gray else brand.coral, align = TextAlign.End)
}

@Composable
fun StepperRow(text: String, value: Int, range: IntRange, onChange: (Int) -> Unit) =
    Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
        Txt(text, Type.body, Modifier.weight(1f))
        IconButton({ onChange(value - 1) }, enabled = value > range.first) { Icon(Icons.Outlined.Remove, "Menos") }
        IconButton({ onChange(value + 1) }, enabled = value < range.last) { Icon(Icons.Outlined.Add, "Más") }
    }

/** Opciones en fila: se toca una. */
@Composable
fun <T> Segments(options: List<T>, selected: T, text: (T) -> String, onSelect: (T) -> Unit) {
    val brand = LocalBrand.current
    Row(Modifier.fillMaxWidth().clip(brand.shape).background(Color(0xFFE6E6E6)).padding(2.dp)) {
        for (option in options) {
            val on = option == selected
            Box(
                Modifier.weight(1f).clip(brand.shape).background(if (on) brand.coral else Color.Transparent)
                    .selectable(on, role = Role.RadioButton) { onSelect(option) }.heightIn(min = 44.dp),
                Alignment.Center,
            ) { Txt(text(option), Type.callout, color = if (on) Color.White else brand.ink, weight = if (on) FontWeight.SemiBold else null) }
        }
    }
}

/** Lista desplegable. */
@Composable
fun <T> Dropdown(options: List<T>, selected: T, tag: String = "", text: (T) -> String, onSelect: (T) -> Unit) {
    var open by remember { mutableStateOf(false) }
    val brand = LocalBrand.current
    Box {
        Row(
            Modifier.clickable(role = Role.DropdownList) { open = true }.testTag(tag).heightIn(min = 48.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Txt(text(selected), Type.body, Modifier.weight(1f, fill = false), brand.coral)
            Icon(Icons.Outlined.ArrowDropDown, null, tint = brand.coral)
        }
        DropdownMenu(open, { open = false }) {
            for (option in options) DropdownMenuItem(
                { Txt(text(option), Type.body, weight = if (option == selected) FontWeight.SemiBold else null) },
                { open = false; onSelect(option) },
            )
        }
    }
}

/** El campo guarda lo escrito y avisa de los cambios. Si dependiera de [value] en cada letra, al escribir rápido se repetirían. */
@Composable
fun InputField(value: String, hint: String, tag: String = "", onChange: (String) -> Unit) {
    val brand = LocalBrand.current
    val state = rememberTextFieldState(value)
    val change by rememberUpdatedState(onChange)
    LaunchedEffect(state) { snapshotFlow { state.text.toString() }.drop(1).collect { change(it) } }
    TextField(
        state, Modifier.fillMaxWidth().testTag(tag), textStyle = Type.body.copy(color = brand.ink),
        placeholder = { Txt(hint, Type.body, color = brand.gray) }, lineLimits = TextFieldLineLimits.SingleLine, shape = brand.shape,
        colors = TextFieldDefaults.colors(
            focusedContainerColor = brand.muted, unfocusedContainerColor = brand.muted,
            focusedIndicatorColor = brand.coral, unfocusedIndicatorColor = Color.Transparent,
        ),
    )
}

/** Fila con una hora: al tocarla se abre el reloj. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun TimeRow(label: String, hour: Int, minute: Int, tag: String = "", onChange: (Int, Int) -> Unit) {
    var open by remember { mutableStateOf(false) }
    ValueRow(label, clockText(hour, minute), tag) { open = true }
    if (open) {
        val state = rememberTimePickerState(hour, minute, is24Hour = true)
        AlertDialog(
            { open = false },
            confirmButton = { TextButton({ open = false; onChange(state.hour, state.minute) }) { Txt("Aceptar", color = LocalBrand.current.coral) } },
            dismissButton = { TextButton({ open = false }) { Txt("Cancelar", color = LocalBrand.current.coral) } },
            text = { TimePicker(state) },
        )
    }
}

/** Fila con una fecha: al tocarla se abre el calendario, solo con los días posibles. */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun DateRow(label: String, day: LocalDay?, from: LocalDay? = null, to: LocalDay? = null, tag: String = "", onChange: (LocalDay) -> Unit) {
    var open by remember { mutableStateOf(false) }
    ValueRow(label, day?.dateText ?: "Elegir", tag) { open = true }
    if (open) {
        fun LocalDay.utc() = date.toEpochDay() * 86_400_000
        fun day(millis: Long) = LocalDay(LocalDate.ofEpochDay(Math.floorDiv(millis, 86_400_000L)))
        val state = rememberDatePickerState(
            initialSelectedDateMillis = day?.utc(), initialDisplayedMonthMillis = (day ?: to ?: from)?.utc(),
            selectableDates = object : SelectableDates {
                override fun isSelectableDate(utcTimeMillis: Long): Boolean =
                    day(utcTimeMillis).let { (from == null || it >= from) && (to == null || it <= to) }
            },
        )
        DatePickerDialog(
            { open = false },
            confirmButton = {
                TextButton({ open = false; state.selectedDateMillis?.let { onChange(day(it)) } }) { Txt("Aceptar", color = LocalBrand.current.coral) }
            },
            dismissButton = { TextButton({ open = false }) { Txt("Cancelar", color = LocalBrand.current.coral) } },
        ) { DatePicker(state, title = null, showModeToggle = false) }
    }
}
