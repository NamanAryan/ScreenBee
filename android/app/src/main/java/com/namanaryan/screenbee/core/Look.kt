package com.namanaryan.screenbee.core

import android.content.Context
import android.content.res.Configuration
import kotlin.math.pow

/** sRGB colour maths: mixing and contrast (same as the iPhone app). Colours are ARGB ints. */
object Colors {
    fun hex(s: String, fallback: Int = 0xFFF5B700.toInt()): Int {
        val h = s.trim().removePrefix("#")
        if (h.length != 6) return fallback
        return h.toLongOrNull(16)?.let { (0xFF000000 or it).toInt() } ?: fallback
    }

    fun r(c: Int) = ((c shr 16) and 0xFF) / 255.0
    fun g(c: Int) = ((c shr 8) and 0xFF) / 255.0
    fun b(c: Int) = (c and 0xFF) / 255.0
    fun rgb(r: Double, g: Double, b: Double, a: Double = 1.0): Int {
        fun ch(x: Double) = (x.coerceIn(0.0, 1.0) * 255).toInt()
        return (ch(a) shl 24) or (ch(r) shl 16) or (ch(g) shl 8) or ch(b)
    }

    fun mix(a: Int, b: Int, t: Double) = rgb(r(a) + (r(b) - r(a)) * t, g(a) + (g(b) - g(a)) * t, b(a) + (b(b) - b(a)) * t)
    fun alpha(c: Int, a: Double) = (c and 0x00FFFFFF) or ((a.coerceIn(0.0, 1.0) * 255).toInt() shl 24)

    fun luminance(c: Int): Double {
        fun lin(x: Double) = if (x <= 0.03928) x / 12.92 else ((x + 0.055) / 1.055).pow(2.4)
        return 0.2126 * lin(r(c)) + 0.7152 * lin(g(c)) + 0.0722 * lin(b(c))
    }

    fun contrast(a: Int, b: Int): Double {
        val x = luminance(a); val y = luminance(b)
        return (maxOf(x, y) + 0.05) / (minOf(x, y) + 0.05)
    }

    fun toHex(c: Int) = String.format("#%06X", c and 0xFFFFFF)
}

/** App chrome colours, from the logo (light, dark). See Design/colors.json. */
object Palette {
    val ink = 0xFF1E1B16.toInt()
    val honey = 0xFFF6C445.toInt()
    val swatches = listOf(
        "Honey" to "#F5B700", "Coral" to "#E8553D", "Lavender" to "#B9A6E8",
        "Sage" to "#9DC3A5", "Sky" to "#7FB7E6", "Ink" to "#1E1B16",
    )

    fun isDark(ctx: Context) =
        (ctx.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK) == Configuration.UI_MODE_NIGHT_YES
}

/** Resolved colours and type for one widget, from its style. */
data class WidgetLook(
    val solid: Int,
    val gradient: List<Int>,
    val useGradient: Boolean,
    val ink: Int,
    val ink2: Int,
    val accent: Int,
    val onAccent: Int,
    val well: Int,
    val line: Int,
    val photo: String?,
    val face: FontFace,
    val padding: Float,
    val sketch: Boolean,
    val dark: Boolean,
) {
    private data class ThemeColors(val solid: String, val ink: String, val ink2: String, val well: Int, val line: Int, val dark: Boolean)

    companion object {
        private val inkLine = Colors.hex("#1E1B16")
        private fun light(solid: String, ink: String, ink2: String) =
            ThemeColors(solid, ink, ink2, Colors.alpha(-1, 0.55), Colors.alpha(Colors.hex(ink), 0.14), false)
        private fun dark(solid: String, ink: String, ink2: String) =
            ThemeColors(solid, ink, ink2, Colors.alpha(-1, 0.12), Colors.alpha(-1, 0.18), true)

        private fun colors(t: Theme): ThemeColors = when (t) {
            Theme.HONEY -> ThemeColors("#F6C445", "#1E1B16", "#5A4410", Colors.alpha(-1, 0.5), Colors.alpha(inkLine, 0.18), false)
            Theme.AUTO, Theme.PAPER -> ThemeColors("#FFFEFA", "#1E1B16", "#635E54", Colors.alpha(inkLine, 0.06), Colors.alpha(inkLine, 0.13), false)
            Theme.INK -> ThemeColors("#1F1E1B", "#F4EFE4", "#ABA597", Colors.alpha(-1, 0.09), Colors.alpha(-1, 0.15), true)
            Theme.SAGE -> ThemeColors("#E3EDDD", "#1F2A22", "#52625A", Colors.alpha(-1, 0.55), Colors.alpha(Colors.hex("#1F2A22"), 0.15), false)
            Theme.MIST -> ThemeColors("#E8EFF4", "#1B2128", "#5A6571", Colors.alpha(-1, 0.55), Colors.alpha(Colors.hex("#1B2128"), 0.13), false)
            Theme.PEACH -> light("#FFE3CF", "#2B1A10", "#77482A")
            Theme.LILAC -> light("#E9E0FA", "#221A33", "#5B4D77")
            Theme.SKY -> light("#DCEBFB", "#13233A", "#475C77")
            Theme.MINT -> light("#D8F3E6", "#12291F", "#40665A")
            Theme.BUBBLEGUM -> light("#FFD6E8", "#331423", "#7A4460")
            Theme.CHERRY -> dark("#A82830", "#FFFFFF", "#FFEAEA")
            Theme.NAVY -> dark("#1C2541", "#F1F4FA", "#A9B4CC")
            Theme.COCOA -> dark("#3B2A22", "#F6EDE6", "#D6C4B8")
        }

        /** `nightMode` resolves Auto. `allowPhoto` is false for widget types that never take a photo background. */
        fun make(style: SetupStyle, nightMode: Boolean, allowPhoto: Boolean = true): WidgetLook {
            val a = Colors.hex(style.accentHex)
            val photo = if (allowPhoto) style.backgroundPhoto else null
            val darkInk = Colors.hex("#1E1B16")
            // Honey on honey disappears: use ink instead.
            val accent = if (style.theme == Theme.HONEY && photo == null &&
                style.accentHex.equals(SetupStyle.DEFAULT_ACCENT, true)) darkInk else a
            val onAccent = if (Colors.contrast(accent, darkInk) >= 4.5) darkInk else -1
            val theme = if (style.theme == Theme.AUTO) (if (nightMode) Theme.INK else Theme.PAPER) else style.theme
            val c = colors(theme)
            val base = Colors.hex(c.solid)
            val top = if (c.dark) Colors.mix(base, -1, 0.07) else Colors.mix(base, -1, 0.6)
            val bottom = Colors.mix(base, a, if (c.dark) 0.22 else 0.3)
            var look = WidgetLook(
                solid = base, gradient = listOf(top, bottom), useGradient = style.background != Background.SOLID,
                ink = Colors.hex(c.ink), ink2 = Colors.hex(c.ink2), accent = accent, onAccent = onAccent,
                well = c.well, line = c.line, photo = photo, face = style.typeface, padding = style.padding.toFloat(),
                sketch = style.finish == Finish.SKETCH, dark = c.dark,
            )
            if (photo != null) look = look.copy(ink = -1, ink2 = Colors.alpha(-1, 0.85), well = Colors.alpha(-1, 0.22),
                line = Colors.alpha(-1, 0.35), dark = true)
            return look
        }
    }
}
