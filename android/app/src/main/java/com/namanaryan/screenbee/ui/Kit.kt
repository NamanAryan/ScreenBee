package com.namanaryan.screenbee.ui

import android.graphics.RectF
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.remember
import androidx.compose.runtime.staticCompositionLocalOf
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.asComposePath
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.drawscope.translate
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.Font
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontVariation
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.namanaryan.screenbee.R
import com.namanaryan.screenbee.core.Setup
import com.namanaryan.screenbee.core.Sketch
import com.namanaryan.screenbee.plugins.Family
import com.namanaryan.screenbee.plugins.RenderContext
import com.namanaryan.screenbee.plugins.Renderer
import kotlin.random.Random

/** App colours (light / dark), from the logo. See Design/colors.json. */
data class AppColors(
    val canvas: Color, val surface: Color, val ink: Color, val ink2: Color, val ink3: Color,
    val separator: Color, val bed: Color, val actionText: Color, val honey: Color, val shadow: Color, val onHoney: Color,
    val dark: Boolean,
)

private fun c(hex: Long) = Color(hex or 0xFF000000)

val LightColors = AppColors(c(0xFFFEFA), c(0xFFFFFF), c(0x1E1B16), c(0x5F5A50), c(0x8A8476), c(0xE6E2D8), c(0xF6F3EA), c(0x8A5F00), c(0xF6C445), c(0xF6C445), c(0x1E1B16), false)
val DarkColors = AppColors(c(0x191815), c(0x24231F), c(0xF4EFE4), c(0xB5AFA2), c(0x8C8677), c(0x3A3833), c(0x2A2925), c(0xF6C445), c(0xF6C445), c(0x8A6A14), c(0x1E1B16), true)

val LocalColors = staticCompositionLocalOf { LightColors }
val colors: AppColors @Composable get() = LocalColors.current

/** Shantell Sans, the marker hand from the logo. */
@OptIn(androidx.compose.ui.text.ExperimentalTextApi::class)
val Hand = FontFamily(
    Font(R.font.shantellsans, FontWeight.Bold, variationSettings = FontVariation.Settings(FontVariation.weight(700), FontVariation.Setting("INFM", 100f), FontVariation.Setting("BNCE", 40f))),
    Font(R.font.shantellsans, FontWeight.SemiBold, variationSettings = FontVariation.Settings(FontVariation.weight(600), FontVariation.Setting("INFM", 100f), FontVariation.Setting("BNCE", 40f))),
    Font(R.font.shantellsans, FontWeight.ExtraBold, variationSettings = FontVariation.Settings(FontVariation.weight(800), FontVariation.Setting("INFM", 100f), FontVariation.Setting("BNCE", 40f))),
)

@Composable
fun ScreenBeeTheme(content: @Composable () -> Unit) {
    val dark = isSystemInDarkTheme()
    val cs = if (dark) DarkColors else LightColors
    val m3 = if (dark) darkColorScheme(primary = cs.honey, onPrimary = cs.onHoney, background = cs.canvas, surface = cs.surface, onSurface = cs.ink)
    else lightColorScheme(primary = cs.honey, onPrimary = cs.onHoney, background = cs.canvas, surface = cs.surface, onSurface = cs.ink)
    CompositionLocalProvider(LocalColors provides cs) { MaterialTheme(colorScheme = m3, content = content) }
}

fun handStyle(size: Int, weight: FontWeight = FontWeight.Bold) = TextStyle(fontFamily = Hand, fontWeight = weight, fontSize = size.sp)

/** Ink outline that wobbles a little, with an off-register honey shadow. */
fun Modifier.sketch(radius: Dp = 18.dp, fill: Color, ink: Color, shadow: Color? = null, width: Dp = 1.8.dp, seed: Int = 3): Modifier = drawBehind {
    val r = radius.toPx()
    val off = 3.dp.toPx()
    val rnd = Random(seed)
    val rect = RectF(0f, 0f, size.width, size.height)
    if (shadow != null) translate(off, off) { drawPath(Sketch.path(rect, r, 1.2f, Random(seed + 1)).asComposePath(), shadow) }
    drawPath(Sketch.path(rect, r, 0f, rnd).asComposePath(), fill)
    drawPath(Sketch.path(rect, r, 1.2f, rnd).asComposePath(), ink, style = Stroke(width.toPx()))
}

@Composable
fun HandText(text: String, size: Int = 17, color: Color = colors.ink, modifier: Modifier = Modifier, weight: FontWeight = FontWeight.Bold, align: TextAlign? = null) =
    Text(text, style = handStyle(size, weight), color = color, modifier = modifier, textAlign = align)

@Composable
fun Body(text: String, color: Color = colors.ink2, size: Int = 14, modifier: Modifier = Modifier, align: TextAlign? = null) =
    Text(text, color = color, fontSize = size.sp, modifier = modifier, textAlign = align, lineHeight = (size * 1.35).sp)

@Composable
fun SketchButton(text: String, primary: Boolean = true, modifier: Modifier = Modifier, enabled: Boolean = true, onClick: () -> Unit) {
    val cs = colors
    Box(
        modifier
            .sketch(14.dp, if (primary) cs.honey else cs.surface, if (enabled) cs.ink else cs.ink3, if (primary && enabled) cs.ink else null)
            .clip(RoundedCornerShape(14.dp))
            .clickable(enabled = enabled, onClick = onClick)
            .padding(horizontal = 18.dp, vertical = 9.dp),
        contentAlignment = Alignment.Center,
    ) { HandText(text, 16, if (primary) cs.onHoney else cs.ink) }
}

/** Hand-drawn segmented control. */
@Composable
fun <T> Segmented(options: List<T>, selected: T, label: (T) -> String, modifier: Modifier = Modifier, onSelect: (T) -> Unit) {
    val cs = colors
    Row(modifier.fillMaxWidth().sketch(16.dp, cs.surface, cs.ink).padding(4.dp), horizontalArrangement = Arrangement.spacedBy(2.dp)) {
        options.forEach { o ->
            val on = o == selected
            Box(
                Modifier.weight(1f).then(if (on) Modifier.sketch(12.dp, cs.honey, cs.ink, seed = 9) else Modifier)
                    .clip(RoundedCornerShape(12.dp)).clickable { onSelect(o) }.padding(vertical = 8.dp),
                contentAlignment = Alignment.Center,
            ) { HandText(label(o), if (options.size > 4) 13 else 15, if (on) cs.onHoney else cs.ink2, align = TextAlign.Center) }
        }
    }
}

/** Small rounded choice chips that wrap. */
@OptIn(ExperimentalLayoutApi::class)
@Composable
fun <T> Chips(options: List<T>, selected: T?, label: (T) -> String, onSelect: (T) -> Unit) {
    val cs = colors
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        options.forEach { o ->
            val on = o == selected
            Box(
                Modifier.clip(RoundedCornerShape(12.dp))
                    .background(if (on) cs.honey.copy(alpha = 0.35f) else cs.bed)
                    .then(if (on) Modifier.border(1.4.dp, cs.ink, RoundedCornerShape(12.dp)) else Modifier)
                    .clickable { onSelect(o) }.padding(horizontal = 14.dp, vertical = 8.dp),
            ) { Text(label(o), color = cs.ink, fontSize = 14.sp) }
        }
    }
}

@Composable
fun SectionTitle(text: String) = HandText(text, 18, modifier = Modifier.padding(start = 6.dp, top = 18.dp, bottom = 8.dp))

@Composable
fun Footnote(text: String) = Body(text, colors.ink3, 13, Modifier.padding(start = 8.dp, end = 8.dp, top = 6.dp))

/** A white form card with rows. */
@Composable
fun FormCard(content: @Composable ColumnScope.() -> Unit) {
    val cs = colors
    Column(Modifier.fillMaxWidth().sketch(18.dp, cs.surface, cs.ink).padding(horizontal = 16.dp, vertical = 6.dp), content = content)
}

@Composable
fun Divider() = Box(Modifier.fillMaxWidth().height(1.dp).background(colors.separator))

@Composable
fun ToggleRow(label: String, checked: Boolean, sub: String? = null, onChange: (Boolean) -> Unit) {
    val cs = colors
    Row(Modifier.fillMaxWidth().clickable { onChange(!checked) }.padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
        Column(Modifier.weight(1f)) {
            Text(label, color = cs.ink, fontSize = 16.sp)
            if (sub != null) Text(sub, color = cs.ink3, fontSize = 12.sp)
        }
        Switch(checked, onChange, colors = SwitchDefaults.colors(checkedTrackColor = cs.honey, checkedThumbColor = cs.surface, checkedBorderColor = cs.ink))
    }
}

@Composable
fun FieldRow(label: String, value: String, placeholder: String = "", number: Boolean = false, onChange: (String) -> Unit) {
    val cs = colors
    Row(Modifier.fillMaxWidth().padding(vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(label, color = cs.ink, fontSize = 16.sp)
        Spacer(Modifier.width(12.dp))
        Box(Modifier.weight(1f), contentAlignment = Alignment.CenterEnd) {
            if (value.isEmpty()) Text(placeholder, color = cs.ink3, fontSize = 16.sp, textAlign = TextAlign.End)
            BasicTextField(value, onChange, singleLine = true,
                textStyle = TextStyle(color = cs.ink2, fontSize = 16.sp, textAlign = TextAlign.End),
                cursorBrush = SolidColor(cs.ink),
                keyboardOptions = if (number) KeyboardOptions(keyboardType = KeyboardType.Number) else KeyboardOptions.Default,
                modifier = Modifier.fillMaxWidth())
        }
    }
}

@Composable
fun ValueRow(label: String, value: String, onClick: () -> Unit) {
    val cs = colors
    Row(Modifier.fillMaxWidth().clickable(onClick = onClick).padding(vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
        Text(label, color = cs.ink, fontSize = 16.sp, modifier = Modifier.weight(1f))
        Text(value, color = cs.actionText, fontSize = 16.sp)
    }
}

@Composable
fun Swatch(color: Color, on: Boolean, label: String? = null, split: Color? = null, onClick: () -> Unit) {
    val cs = colors
    Column(horizontalAlignment = Alignment.CenterHorizontally, modifier = Modifier.clickable(onClick = onClick)) {
        Box(
            Modifier.size(42.dp).clip(RoundedCornerShape(11.dp)).background(color)
                .then(if (split != null) Modifier.drawBehind {
                    val p = androidx.compose.ui.graphics.Path().apply { moveTo(size.width, 0f); lineTo(size.width, size.height); lineTo(0f, size.height); close() }
                    drawPath(p, split)
                } else Modifier)
                .border(if (on) 2.6.dp else 1.2.dp, cs.ink, RoundedCornerShape(11.dp)),
        )
        if (label != null) Text(label, color = if (on) cs.ink else cs.ink3, fontSize = 11.sp, fontWeight = if (on) FontWeight.Bold else null)
    }
}

@Composable
fun Dot(color: Color, on: Boolean, onClick: () -> Unit) {
    val cs = colors
    Box(Modifier.size(38.dp).clip(CircleShape).border(if (on) 2.dp else 0.dp, if (on) cs.ink else Color.Transparent, CircleShape).padding(4.dp).clip(CircleShape).background(color).clickable(onClick = onClick))
}

/** A rendered widget, the same picture the home screen gets. */
@Composable
fun WidgetPicture(setup: Setup, family: Family, width: Dp, modifier: Modifier = Modifier, revision: Any? = null) {
    val ctx = LocalContext.current
    val density = LocalDensity.current.density
    val dark = colors.dark
    val bmp = remember(setup, family, width, dark, revision) {
        val scale = width.value / family.w * density
        Renderer.render(ctx, setup, family, scale = scale.coerceAtMost(3.5f), rc = RenderContext(night = dark, preview = true)).asImageBitmap()
    }
    Image(bmp, setup.name, modifier.size(width, width * family.h / family.w), contentScale = ContentScale.FillBounds)
}
