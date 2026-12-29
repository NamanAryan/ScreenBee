package com.namanaryan.screenbee.plugins

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.RectF
import android.text.Layout
import com.namanaryan.screenbee.core.CalendarSource
import com.namanaryan.screenbee.core.Colors
import com.namanaryan.screenbee.core.Condition
import com.namanaryan.screenbee.core.Dates
import com.namanaryan.screenbee.core.Fonts
import com.namanaryan.screenbee.core.Palette
import com.namanaryan.screenbee.core.Pen
import com.namanaryan.screenbee.core.PhotoStore
import com.namanaryan.screenbee.core.Setup
import com.namanaryan.screenbee.core.StepsStore
import com.namanaryan.screenbee.core.WeatherStore
import com.namanaryan.screenbee.core.WidgetLook
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.TimeZone
import kotlin.math.abs
import kotlin.math.cos
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sin

/** What a render shows besides the setup itself. */
data class RenderContext(
    val now: Long = System.currentTimeMillis(),
    val night: Boolean = false,
    /** Gallery and editor previews use sample data when there's nothing real yet. */
    val preview: Boolean = false,
    /** Steps: show the refresh button. */
    val revealed: Boolean = false,
    /** Manual rotations: how many times the widget was tapped. */
    val taps: Int = 0,
)

/** Draws any widget into a bitmap. Sizes are in dp; `scale` is pixels per dp. */
object Renderer {
    const val RADIUS = 22f
    const val INSET = 1.5f

    fun render(ctx: Context, setup: Setup, family: Family, wDp: Float = family.w, hDp: Float = family.h, scale: Float, rc: RenderContext): Bitmap {
        val bmp = Bitmap.createBitmap((wDp * scale).roundToInt().coerceAtLeast(1), (hDp * scale).roundToInt().coerceAtLeast(1), Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp)
        c.scale(scale, scale)
        val info = Plugins.info(setup.kind)
        val look = WidgetLook.make(setup.style, rc.night, allowPhoto = info?.photoBackground != false)
        val pen = Pen(ctx, c, look, wDp, hDp, seed = setup.id.hashCode())
        runCatching {
            when (setup.kind) {
                "countdown" -> countdown(pen, setup, family, rc)
                "quote" -> quote(pen, setup, family, rc)
                "photos" -> photos(pen, setup, family, rc)
                "clock" -> clock(pen, setup, family, rc)
                "weather" -> weather(pen, setup, family, rc)
                "calendar" -> calendar(pen, setup, family, rc)
                "steps" -> steps(pen, setup, family, rc)
                else -> message(pen, "Update ScreenBee to show this widget")
            }
        }.onFailure { message(pen, "Couldn't draw this widget") }
        return bmp
    }

    fun placeholder(ctx: Context, kind: String, text: String, wDp: Float, hDp: Float, scale: Float, night: Boolean): Bitmap {
        val bmp = Bitmap.createBitmap((wDp * scale).roundToInt().coerceAtLeast(1), (hDp * scale).roundToInt().coerceAtLeast(1), Bitmap.Config.ARGB_8888)
        val c = Canvas(bmp); c.scale(scale, scale)
        message(Pen(ctx, c, WidgetLook.make(Plugins.newSetup(kind).style, night), wDp, hDp), text)
        return bmp
    }

    /** A placeholder widget with a short message. */
    fun message(pen: Pen, text: String) {
        pen.background(RADIUS, INSET)
        val m = 18f
        pen.fitted(text, m, pen.h / 2 - 30, pen.w - 2 * m, 60f, 16f, color = pen.look.ink2, weight = 600, align = Layout.Alignment.ALIGN_CENTER)
    }

    private fun inner(pen: Pen) = RectF(pen.pad + 2, pen.pad + 2, pen.w - pen.pad - 2, pen.h - pen.pad - 2)

    private fun shortDate(ms: Long, pattern: String, zone: TimeZone = TimeZone.getDefault()) =
        SimpleDateFormat(pattern, Locale.getDefault()).apply { timeZone = zone }.format(ms)

    // MARK: Countdown

    private data class Count(val number: String, val caption: String, val progress: Float, val target: Long)

    private fun count(cfg: CountdownConfig, setup: Setup, now: Long): Count {
        val day = 86_400_000.0
        val today = Calendar.getInstance().apply { timeInMillis = now; set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0) }
        val t = Calendar.getInstance().apply { timeInMillis = Dates.toMillis(cfg.date); set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0) }
        if (cfg.repeatYearly) {
            t.set(Calendar.YEAR, today.get(Calendar.YEAR))
            if (t.before(today)) t.add(Calendar.YEAR, 1)
        }
        val days = ((t.timeInMillis - today.timeInMillis) / day).roundToInt()
        val n = abs(days)
        val (value, unit) = when (cfg.unit) {
            CountdownConfig.Unit.DAYS -> n to if (n == 1) "day" else "days"
            CountdownConfig.Unit.WEEKS -> (n / 7) to if (n / 7 == 1) "week" else "weeks"
            CountdownConfig.Unit.MONTHS -> {
                val a = if (days >= 0) today else t; val b = if (days >= 0) t else today
                var m = (b.get(Calendar.YEAR) - a.get(Calendar.YEAR)) * 12 + b.get(Calendar.MONTH) - a.get(Calendar.MONTH)
                if (b.get(Calendar.DAY_OF_MONTH) < a.get(Calendar.DAY_OF_MONTH)) m -= 1
                m.coerceAtLeast(0) to if (m == 1) "month" else "months"
            }
        }
        val caption = cfg.label.ifBlank { if (days == 0) "Today!" else if (days > 0) "$unit to go" else "$unit since" }
        val start = cfg.startDate?.let { Dates.toMillis(it) } ?: Dates.toMillis(setup.createdAt)
        val progress = if (t.timeInMillis <= start) 1f else ((now - start).toFloat() / (t.timeInMillis - start)).coerceIn(0f, 1f)
        return Count(if (days == 0) "0" else value.toString(), caption, progress, t.timeInMillis)
    }

    private fun countdown(pen: Pen, setup: Setup, family: Family, rc: RenderContext) {
        val cfg = setup.countdown()
        val look = pen.look
        pen.background(RADIUS, INSET)
        val r = inner(pen)
        val k = count(cfg, setup, rc.now)
        val center = cfg.align == CountdownConfig.Align.CENTER
        val dateText = shortDate(k.target, "EEEE, d MMMM")
        var top = r.top

        fun head(x: Float, y: Float, maxW: Float, alignCenter: Boolean = false): Float {
            if (!cfg.showHead) return y
            val p = pen.words(13f, look.ink, 700)
            val text = "${cfg.emoji} ${cfg.title}".trim()
            return if (alignCenter) pen.textTop(text, x + maxW / 2, y, p, maxW, Paint.Align.CENTER) else pen.textTop(text, x, y, p, maxW)
        }

        fun bigNumber(x: Float, y: Float, maxW: Float, maxH: Float, alignCenter: Boolean): Float {
            var size = maxH * 0.95f * Fonts.numberScale(look.face)
            var p = pen.font(size, look.ink, 800)
            while (pen.width(k.number, p) > maxW && size > 16) { size *= 0.9f; p = pen.font(size, look.ink, 800) }
            val fm = p.fontMetrics
            val base = y - fm.ascent * 0.82f
            if (alignCenter) pen.text(k.number, x + maxW / 2, base, p, maxW, Paint.Align.CENTER) else pen.text(k.number, x, base, p, maxW)
            val nw = pen.width(k.number, p)
            val ux = if (alignCenter) x + maxW / 2 - nw / 2 else x
            pen.squiggle(ux + 2, base + 6, min(nw, 70f), look.ink, 3.2f)
            return base + 10
        }

        fun caption(x: Float, y: Float, maxW: Float, alignCenter: Boolean, size: Float = 14f): Float {
            val p = pen.words(size, look.ink2, 600)
            return if (alignCenter) pen.textTop(k.caption, x + maxW / 2, y, p, maxW, Paint.Align.CENTER) else pen.textTop(k.caption, x, y, p, maxW)
        }

        fun progressBar(y: Float, x1: Float, x2: Float) {
            if (!cfg.showProgress) return
            pen.bar(RectF(x1, y, x2, y + 5), k.progress, look.line, look.accent)
            val p = pen.plain(9f, look.ink2)
            pen.text("Elapsed", x1, y + 16, p)
            pen.text("${(k.progress * 100).roundToInt()}%", x2, y + 16, p, align = Paint.Align.RIGHT)
        }

        when (cfg.layout) {
            CountdownConfig.Layout.NUMBER, CountdownConfig.Layout.JOURNEY -> {
                val journey = cfg.layout == CountdownConfig.Layout.JOURNEY
                when (family) {
                    Family.SMALL -> {
                        top = head(r.left, top, r.width(), center) + 4
                        val bottomRoom = if (journey) 26f else 0f
                        val after = bigNumber(r.left, top, r.width(), (r.bottom - top - 26 - bottomRoom).coerceAtLeast(20f), center)
                        caption(r.left, after + 2, r.width(), center)
                        if (journey) journeyTrack(pen, cfg, k, r.left, r.right, r.bottom - 8)
                    }
                    Family.MEDIUM -> {
                        val split = if (cfg.showDate) r.left + r.width() * 0.62f else r.right
                        top = head(r.left, top, split - r.left - 8) + 4
                        val after = bigNumber(r.left, top, split - r.left - 8, r.bottom - top - (if (journey) 52 else 28), false)
                        caption(r.left, after + 2, split - r.left - 8, false)
                        if (journey) journeyTrack(pen, cfg, k, r.left, r.right, r.bottom - 6)
                        if (cfg.showDate) {
                            val p1 = pen.plain(10f, look.ink2, true)
                            pen.text(shortDate(k.target, "MMM").uppercase(), r.right, r.top + 10, p1, align = Paint.Align.RIGHT)
                            val p2 = pen.font(30f * Fonts.numberScale(look.face), look.ink, 800)
                            pen.text(shortDate(k.target, "d"), r.right, r.top + 44, p2, align = Paint.Align.RIGHT)
                            pen.text(shortDate(k.target, "EEEE"), r.right, r.top + 60, pen.plain(10f, look.ink2), align = Paint.Align.RIGHT)
                        }
                    }
                    Family.LARGE -> {
                        top = head(r.left, top, r.width(), center) + 8
                        val after = bigNumber(r.left, top, r.width(), (r.height() * 0.55f), center)
                        caption(r.left, after + 4, r.width(), center, 17f)
                        if (journey) journeyTrack(pen, cfg, k, r.left, r.right, r.bottom - 52)
                        if (cfg.showDate) pen.text(dateText, r.left, r.bottom - 30, pen.words(12f, look.ink, 700))
                        progressBar(r.bottom - 20, r.left, r.right)
                    }
                }
            }
            CountdownConfig.Layout.RING -> {
                val ringIn = { cx: Float, cy: Float, rad: Float ->
                    pen.ring(cx, cy, rad, rad * 0.16f, k.progress, look.line, look.accent)
                    val p = pen.font(rad * 0.62f * Fonts.numberScale(look.face), look.ink, 800)
                    pen.text(k.number, cx, cy + rad * 0.16f, p, rad * 1.5f, Paint.Align.CENTER)
                    pen.text(k.caption, cx, cy + rad * 0.48f, pen.words(rad * 0.17f, look.ink2), rad * 1.4f, Paint.Align.CENTER)
                }
                when (family) {
                    Family.SMALL -> {
                        val rad = min(r.width(), r.height()) / 2 - 6
                        ringIn(r.centerX(), r.centerY(), rad)
                    }
                    Family.MEDIUM -> {
                        val rad = r.height() / 2 - 6
                        ringIn(r.left + rad + 4, r.centerY(), rad)
                        val x = r.left + rad * 2 + 22
                        var y = head(x, r.top + 14, r.right - x) + 8
                        if (cfg.showDate) y = pen.textTop(dateText, x, y, pen.words(12f, look.ink, 700), r.right - x) + 4
                        if (cfg.showProgress) pen.textTop("${(k.progress * 100).roundToInt()}% of the way", x, y, pen.plain(11f, look.ink2), r.right - x)
                    }
                    Family.LARGE -> {
                        val y0 = head(r.left, r.top, r.width()) + 8
                        val rad = min(r.width(), r.bottom - y0 - 40) / 2 - 6
                        ringIn(r.centerX(), y0 + rad + 6, rad)
                        if (cfg.showDate) pen.text(dateText, r.centerX(), r.bottom - 6, pen.words(13f, look.ink, 700), r.width(), Paint.Align.CENTER)
                    }
                }
            }
            CountdownConfig.Layout.PAGE -> {
                fun page(box: RectF) {
                    pen.card(box, 10f, if (look.dark) Colors.alpha(-1, 0.1) else -1, look.ink, Palette.honey)
                    val band = RectF(box.left, box.top, box.right, box.top + box.height() * 0.24f)
                    pen.canvas.save()
                    pen.canvas.clipPath(Path().apply { addRoundRect(box, 10f, 10f, Path.Direction.CW) })
                    pen.canvas.drawRect(band, pen.fill(look.accent))
                    pen.canvas.restore()
                    if (look.sketch) pen.line(box.left, band.bottom, box.right, band.bottom, look.ink, 1.4f)
                    pen.text(shortDate(k.target, "MMM").uppercase(), box.centerX(), band.centerY() + band.height() * 0.22f,
                        pen.font(band.height() * 0.55f, look.onAccent, 800), box.width(), Paint.Align.CENTER)
                    val dayInk = if (look.dark) look.ink else Palette.ink
                    pen.text(shortDate(k.target, "d"), box.centerX(), band.bottom + (box.bottom - band.bottom) * 0.66f,
                        pen.font((box.bottom - band.bottom) * 0.62f * Fonts.numberScale(look.face), dayInk, 800), box.width(), Paint.Align.CENTER)
                    pen.text(shortDate(k.target, "EEEE"), box.centerX(), box.bottom - 7, pen.plain(box.height() * 0.08f, Colors.alpha(dayInk, 0.6f.toDouble())), box.width(), Paint.Align.CENTER)
                }
                when (family) {
                    Family.SMALL -> {
                        val y = head(r.left, r.top, r.width(), center) + 4
                        val box = RectF(r.left + 10, y, r.right - 10, r.bottom - 22)
                        page(box)
                        pen.text("${k.number} ${k.caption}", r.centerX(), r.bottom - 4, pen.words(12f, look.ink2), r.width(), Paint.Align.CENTER)
                    }
                    Family.MEDIUM -> {
                        val box = RectF(r.left, r.top, r.left + r.height() * 0.86f, r.bottom)
                        page(box)
                        val x = box.right + 18
                        var y = head(x, r.top + 6, r.right - x) + 2
                        y = bigNumber(x, y, r.right - x, r.height() * 0.45f, false)
                        caption(x, y + 2, r.right - x, false)
                    }
                    Family.LARGE -> {
                        val y = head(r.left, r.top, r.width()) + 8
                        val bw = r.width() * 0.62f
                        val box = RectF(r.centerX() - bw / 2, y, r.centerX() + bw / 2, y + bw * 0.95f)
                        page(box)
                        val p = pen.font(30f * Fonts.numberScale(look.face), look.ink, 800)
                        pen.text(k.number, r.left, r.bottom - 26, p)
                        pen.text(k.caption, r.left + pen.width(k.number, p) + 8, r.bottom - 28, pen.words(14f, look.ink2))
                        progressBar(r.bottom - 14, r.left, r.right)
                    }
                }
            }
        }
    }

    private fun journeyTrack(pen: Pen, cfg: CountdownConfig, k: Count, x1: Float, x2: Float, y: Float) {
        val look = pen.look
        pen.bar(RectF(x1, y - 2.5f, x2, y + 2.5f), k.progress, look.line, look.accent)
        val mx = x1 + (x2 - x1) * k.progress
        val p = Fonts.paint(pen.ctx, com.namanaryan.screenbee.core.FontFace.SYSTEM, 15f, look.ink)
        p.textAlign = Paint.Align.CENTER
        pen.canvas.drawText(cfg.emoji.ifEmpty { "●" }, mx.coerceIn(x1 + 8, x2 - 8), y + 5, p)
    }

    // MARK: Quote

    private fun quote(pen: Pen, setup: Setup, family: Family, rc: RenderContext) {
        val cfg = setup.quote()
        val look = pen.look
        pen.background(RADIUS, INSET)
        val r = inner(pen)
        val list = if (cfg.source == QuoteConfig.Source.RANDOM) QuoteConfig.builtIn else cfg.nonEmpty.ifEmpty { listOf(QuoteConfig.FALLBACK) }
        val rotation = if (cfg.source == QuoteConfig.Source.RANDOM)
            Rotation(minutes = cfg.every.minutes, order = Rotation.Order.SHUFFLED) else cfg.rotation
        val (i, _) = rotation.pick(list.size, rc.now, setup.id.hashCode().toLong(), rc.taps)
        val q = list[i.coerceIn(0, list.size - 1)]
        // The quote mark: two accent drops.
        for (j in 0..1) {
            val cx = r.left + 6 + j * 11f
            pen.circle(cx, r.top + 7, 5.2f, pen.fill(look.accent))
            val tail = Path().apply { moveTo(cx - 4.2f, r.top + 9); quadTo(cx - 5f, r.top + 17, cx - 1f, r.top + 19); quadTo(cx + 2f, r.top + 14, cx + 4.6f, r.top + 9); close() }
            pen.canvas.drawPath(tail, pen.fill(look.accent))
            if (look.sketch) pen.circle(cx, r.top + 7, 5.2f, pen.stroke(look.ink, 1f))
        }
        val top = r.top + 26
        val footer = 22f
        val start = when (family) { Family.SMALL -> 26f; Family.MEDIUM -> 30f; Family.LARGE -> 46f }
        pen.fitted(q.text, r.left, top, r.width(), r.bottom - top - footer, start, color = look.ink, weight = 700, lineSpacing = 1.05f)
        val by = q.author.ifBlank { setup.name }
        pen.squiggle(r.left, r.bottom - 5, 16f, look.accent, 2.4f)
        pen.text(by, r.left + 22, r.bottom - 1, pen.words(12f, look.ink2), r.width() - 22)
    }

    // MARK: Photos

    private fun photos(pen: Pen, setup: Setup, family: Family, rc: RenderContext) {
        val cfg = setup.photos()
        val look = pen.look
        val r = RectF(Renderer.INSET, Renderer.INSET, pen.w - Renderer.INSET, pen.h - Renderer.INSET)
        if (cfg.photos.isEmpty()) {
            pen.background(RADIUS, INSET)
            val c = r.centerY()
            pen.text("🌼", r.centerX(), c - 6, Fonts.paint(pen.ctx, com.namanaryan.screenbee.core.FontFace.SYSTEM, 30f, look.ink), align = Paint.Align.CENTER)
            pen.text("Add photos in ScreenBee", r.centerX(), c + 24, pen.words(13f, look.ink2), r.width() - 20, Paint.Align.CENTER)
            return
        }
        val (i, _) = cfg.rotation.pick(cfg.photos.size, rc.now, setup.id.hashCode().toLong(), rc.taps)
        val bmp = PhotoStore.load(pen.ctx, cfg.photos[i.coerceIn(0, cfg.photos.size - 1)], if (family == Family.SMALL) 700 else 1100)
        if (bmp == null) { message(pen, "This photo is missing. Pick it again in ScreenBee."); return }
        if (!cfg.fill) pen.canvas.drawPath(pen.shape(r, RADIUS, 0f), pen.fill(look.solid))
        val dst = if (cfg.fill) r else {
            val s = min(r.width() / bmp.width, r.height() / bmp.height)
            val w = bmp.width * s; val h = bmp.height * s
            RectF(r.centerX() - w / 2, r.centerY() - h / 2, r.centerX() + w / 2, r.centerY() + h / 2)
        }
        pen.image(bmp, dst, if (cfg.fill) RADIUS else 6f, cover = cfg.fill)
        if (cfg.showName) {
            val p = pen.words(13f, -1, 700)
            p.setShadowLayer(4f, 0f, 1f, Colors.alpha(0, 0.6))
            pen.text("▣ ${setup.name}", r.left + 14, r.bottom - 14, p, r.width() - 28)
        }
        if (look.sketch) pen.canvas.drawPath(pen.shape(r, RADIUS), pen.stroke(Palette.ink, 2.2f))
    }

    // MARK: Clock

    private val hourWords = listOf("twelve", "one", "two", "three", "four", "five", "six", "seven", "eight", "nine", "ten", "eleven")

    private fun words(h24: Int, m: Int): String {
        val m5 = ((m + 2) / 5) * 5
        val h = (if (m5 > 30) h24 + 1 else h24) % 12
        val name = hourWords[h]
        return when (m5) {
            0, 60 -> "$name o'clock"
            15 -> "quarter past $name"
            30 -> "half past $name"
            45 -> "quarter to $name"
            in 5..25 -> "${listOf("", "five", "ten", "quarter", "twenty", "twenty-five")[m5 / 5]} past $name"
            else -> "${listOf("", "five", "ten", "quarter", "twenty", "twenty-five")[(60 - m5) / 5]} to $name"
        }
    }

    private fun clock(pen: Pen, setup: Setup, family: Family, rc: RenderContext) {
        val cfg = setup.clock()
        val look = pen.look
        pen.background(RADIUS, INSET)
        val r = inner(pen)
        val zone = cfg.zone
        val cal = Calendar.getInstance(zone).apply { timeInMillis = rc.now }
        val h = cal.get(Calendar.HOUR_OF_DAY); val m = cal.get(Calendar.MINUTE)
        val uses24 = when (cfg.hours) {
            ClockConfig.Hours.H24 -> true; ClockConfig.Hours.H12 -> false
            ClockConfig.Hours.PHONE -> android.text.format.DateFormat.is24HourFormat(pen.ctx)
        }
        val timeText = if (uses24) String.format(Locale.US, "%02d:%02d", h, m) else String.format(Locale.US, "%d:%02d", if (h % 12 == 0) 12 else h % 12, m)
        val dateText = shortDate(rc.now, if (family == Family.SMALL) "EEE, d MMM" else "EEEE, d MMMM", zone)

        // Extras below the face.
        val extras = mutableListOf<String>()
        if (cfg.showGreeting) {
            val g = when (h) { in 5..11 -> "Good morning"; in 12..16 -> "Good afternoon"; in 17..21 -> "Good evening"; else -> "Good night" }
            extras.add(if (cfg.greetingName.isBlank()) g else "$g, ${cfg.greetingName.trim()}")
        }
        if (cfg.showWeather) {
            val place = WeatherStore.resolve(pen.ctx, cfg.weather)
            val rep = place?.let { WeatherStore.report(pen.ctx, it) }
            if (rep != null) extras.add("${WeatherStore.temp(rep.temp, cfg.units.fahrenheit())} ${Condition.of(rep.code).let { if (rep.isDay) it.day else it.night }}")
        }
        if (cfg.showEvent) {
            val ev = CalendarSource.events(pen.ctx, rc.now, rc.now + 2 * 86_400_000, emptyList(), allDay = false).firstOrNull { it.end > rc.now }
            if (ev != null) extras.add("${shortDate(ev.begin, if (uses24) "HH:mm" else "h:mm a", zone)} ${ev.title}")
        }

        fun dial(cx: Float, cy: Float, rad: Float) {
            when (cfg.face) {
                ClockConfig.Face.FLOWER -> {
                    for (i in 0 until 12) {
                        val a = Math.toRadians(i * 30.0 - 90)
                        val px = cx + cos(a).toFloat() * rad * 0.8f; val py = cy + sin(a).toFloat() * rad * 0.8f
                        pen.circle(px, py, rad * 0.2f, pen.fill(Colors.mix(look.accent, -1, 0.45)))
                        if (look.sketch) pen.circle(px, py, rad * 0.2f, pen.stroke(look.ink, 1.1f))
                    }
                    pen.circle(cx, cy, rad * 0.64f, pen.fill(if (look.dark) Colors.mix(look.solid, -1, 0.08) else -1))
                    pen.circle(cx, cy, rad * 0.64f, pen.stroke(look.ink, if (look.sketch) 1.4f else 0.8f))
                }
                else -> {
                    val face = if (look.dark) Colors.mix(look.solid, -1, 0.07) else -1
                    pen.circle(cx, cy, rad, pen.fill(face))
                    pen.circle(cx, cy, rad, pen.stroke(look.ink, if (look.sketch) 2f else 1.2f))
                    if (cfg.face == ClockConfig.Face.BEE) pen.circle(cx, cy, rad * 0.86f, pen.stroke(Colors.alpha(look.accent, 0.6), rad * 0.07f))
                }
            }
            val numR = if (cfg.face == ClockConfig.Face.FLOWER) rad * 0.8f else rad * 0.78f
            for (i in 0 until 12) {
                val a = Math.toRadians(i * 30.0 - 90)
                val show = when (cfg.numerals) { ClockConfig.Numerals.ALL -> true; ClockConfig.Numerals.QUARTERS -> i % 3 == 0; ClockConfig.Numerals.NONE -> false }
                val x = cx + cos(a).toFloat() * numR; val y = cy + sin(a).toFloat() * numR
                if (show) {
                    val p = pen.font(rad * (if (cfg.numerals == ClockConfig.Numerals.ALL) 0.2f else 0.24f), look.ink, 800)
                    pen.text(if (i == 0) "12" else "$i", x, y + p.textSize * 0.36f, p, rad, Paint.Align.CENTER)
                } else if (cfg.face != ClockConfig.Face.FLOWER) {
                    val o = rad * 0.92f; val ii = rad * (if (i % 3 == 0) 0.8f else 0.86f)
                    pen.line(cx + cos(a).toFloat() * ii, cy + sin(a).toFloat() * ii, cx + cos(a).toFloat() * o, cy + sin(a).toFloat() * o, look.ink2, 1.4f)
                }
            }
            // Hands.
            val ha = Math.toRadians((h % 12 + m / 60.0) * 30 - 90); val ma = Math.toRadians(m * 6.0 - 90)
            pen.line(cx, cy, cx + cos(ha).toFloat() * rad * 0.48f, cy + sin(ha).toFloat() * rad * 0.48f, look.ink, rad * 0.09f)
            pen.line(cx, cy, cx + cos(ma).toFloat() * rad * 0.7f, cy + sin(ma).toFloat() * rad * 0.7f, look.ink, rad * 0.055f)
            if (cfg.face == ClockConfig.Face.BEE) {
                val bee = pen.bee()
                val bh = rad * 0.34f; val bw = bh * bee.width / bee.height
                val bx = cx + cos(ma).toFloat() * rad * 0.7f; val by = cy + sin(ma).toFloat() * rad * 0.7f
                pen.image(bee, RectF(bx - bw / 2, by - bh / 2, bx + bw / 2, by + bh / 2), cover = false)
            }
            pen.circle(cx, cy, rad * 0.06f, pen.fill(look.accent))
        }

        fun timeBlock(x: Float, y: Float, maxW: Float, maxH: Float, alignCenter: Boolean): Float {
            return if (cfg.face == ClockConfig.Face.WORDS) {
                y + pen.fitted(words(h, m), x, y, maxW, maxH, 30f, color = look.ink, weight = 800,
                    align = if (alignCenter) Layout.Alignment.ALIGN_CENTER else Layout.Alignment.ALIGN_NORMAL)
            } else {
                val lines = if (cfg.stacked) listOf(timeText.substringBefore(':'), timeText.substringAfter(':')) else listOf(timeText)
                var size = maxH / lines.size * 0.95f * Fonts.numberScale(look.face)
                var p = pen.font(size, look.ink, 800)
                while (lines.maxOf { pen.width(it, p) } > maxW && size > 12) { size *= 0.92f; p = pen.font(size, look.ink, 800) }
                var yy = y
                for (l in lines) {
                    val fm = p.fontMetrics
                    yy -= fm.ascent * 0.8f
                    pen.text(l, if (alignCenter) x + maxW / 2 else x, yy, p, maxW, if (alignCenter) Paint.Align.CENTER else Paint.Align.LEFT)
                    yy += fm.descent * 0.6f
                }
                yy + 4
            }
        }

        fun cities(x: Float, y: Float, maxW: Float, rowH: Float) {
            var yy = y
            for (c in cfg.cities.take(if (family == Family.LARGE) 4 else 3)) {
                val tz = TimeZone.getTimeZone(c.zone)
                val t = shortDate(rc.now, if (uses24) "HH:mm" else "h:mm", tz)
                val diffH = (tz.getOffset(rc.now) - zone.getOffset(rc.now)) / 3_600_000.0
                val diff = if (diffH == 0.0) "same time" else (if (diffH > 0) "+" else "") + (if (diffH % 1 == 0.0) diffH.toInt().toString() else diffH.toString()) + "h"
                pen.text(c.name, x, yy + rowH * 0.62f, pen.words(13f, look.ink, 700), maxW * 0.5f)
                pen.text(diff, x + maxW * 0.52f, yy + rowH * 0.62f, pen.plain(10f, look.ink2), maxW * 0.22f)
                pen.text(t, x + maxW, yy + rowH * 0.62f, pen.font(15f, look.ink, 800), maxW * 0.3f, Paint.Align.RIGHT)
                yy += rowH
                if (look.sketch) pen.line(x, yy, x + maxW, yy, look.line, 1f) else pen.canvas.drawLine(x, yy, x + maxW, yy, pen.stroke(look.line, 0.7f))
            }
        }

        fun extrasAt(x: Float, y: Float, maxW: Float, center: Boolean, limit: Int) {
            var yy = y
            for (e in extras.take(limit)) {
                yy = pen.textTop(e, if (center) x + maxW / 2 else x, yy, pen.plain(11f, look.ink2), maxW, if (center) Paint.Align.CENTER else Paint.Align.LEFT) + 1
            }
        }

        fun dayProgress(x1: Float, x2: Float, y: Float) {
            if (!cfg.showProgress) return
            pen.bar(RectF(x1, y, x2, y + 4), (h * 60 + m) / 1440f, look.line, look.accent)
        }

        when (family) {
            Family.SMALL -> {
                if (cfg.face.isDial) {
                    val bottom = if (cfg.showDate) 18f else 0f
                    val rad = min(r.width(), r.height() - bottom) / 2
                    dial(r.centerX(), r.top + rad, rad)
                    if (cfg.showDate) pen.text(dateText, r.centerX(), r.bottom, pen.words(12f, look.ink, 700), r.width(), Paint.Align.CENTER)
                } else {
                    var y = r.top
                    if (cfg.showDate) y = pen.textTop(dateText, r.left, y, pen.words(12f, look.ink2, 700), r.width()) + 4
                    y = timeBlock(r.left, y, r.width(), (r.bottom - y - 14f * extras.size.coerceAtMost(2) - 8).coerceAtLeast(30f), false)
                    extrasAt(r.left, y, r.width(), false, 2)
                    dayProgress(r.left, r.right, r.bottom - 4)
                }
            }
            Family.MEDIUM -> {
                var x = r.left
                if (cfg.face.isDial) {
                    val rad = r.height() / 2
                    dial(r.left + rad, r.centerY(), rad)
                    x = r.left + rad * 2 + 16
                } else {
                    val tw = if (cfg.cities.isEmpty()) r.width() else r.width() * 0.5f
                    var y = r.top
                    if (cfg.showDate) y = pen.textTop(dateText, r.left, y, pen.words(12f, look.ink2, 700), tw) + 2
                    timeBlock(r.left, y, tw - 8, r.bottom - y - 22, false)
                    x = r.left + tw + 8
                    if (cfg.cities.isEmpty()) { extrasAt(r.left, r.bottom - 14, r.width(), false, 1); dayProgress(r.left, r.right, r.bottom - 2); return }
                }
                val w = r.right - x
                if (cfg.cities.isNotEmpty()) cities(x, r.top + 2, w, (r.height() - 4) / 3)
                else {
                    var y = r.top + 8
                    if (cfg.showDate) y = pen.textTop(dateText, x, y, pen.words(14f, look.ink, 700), w) + 4
                    if (cfg.face.isDial) y = pen.textTop(timeText, x, y, pen.font(30f, look.ink, 800), w) + 4
                    extrasAt(x, y, w, false, 3)
                    dayProgress(x, r.right, r.bottom - 4)
                }
            }
            Family.LARGE -> {
                var y = r.top
                if (cfg.face.isDial) {
                    val citiesH = if (cfg.cities.isEmpty()) 0f else 34f * cfg.cities.size.coerceAtMost(4)
                    val rad = min(r.width(), r.height() - citiesH - 40) / 2
                    dial(r.centerX(), y + rad, rad)
                    y += rad * 2 + 8
                } else {
                    if (cfg.showDate) y = pen.textTop(dateText, r.left, y, pen.words(15f, look.ink2, 700), r.width()) + 4
                    y = timeBlock(r.left, y, r.width(), r.height() * 0.42f, false)
                }
                if (cfg.face.isDial && cfg.showDate) y = pen.textTop(dateText, r.centerX(), y, pen.words(14f, look.ink, 700), r.width(), Paint.Align.CENTER) + 4
                extrasAt(r.left, y, r.width(), cfg.face.isDial, 3)
                if (cfg.cities.isNotEmpty()) cities(r.left, r.bottom - 34f * cfg.cities.size.coerceAtMost(4) - 4, r.width(), 34f)
                else dayProgress(r.left, r.right, r.bottom - 4)
            }
        }
    }

    // MARK: Weather

    /** A small drawing of the weather. */
    fun weatherArt(pen: Pen, cond: Condition, day: Boolean, cx: Float, cy: Float, s: Float) {
        val look = pen.look
        val sun = Colors.hex("#F6C445")
        val cloud = if (look.dark) Colors.hex("#E9E6DF") else -1
        val inkLine = Palette.ink
        fun sunAt(x: Float, y: Float, r: Float) {
            if (day) {
                for (i in 0 until 8) {
                    val a = Math.toRadians(i * 45.0)
                    pen.line(x + cos(a).toFloat() * r * 1.35f, y + sin(a).toFloat() * r * 1.35f, x + cos(a).toFloat() * r * 1.7f, y + sin(a).toFloat() * r * 1.7f, inkLine, s * 0.035f)
                }
                pen.circle(x, y, r, pen.fill(sun))
            } else {
                pen.circle(x, y, r, pen.fill(Colors.hex("#F4EFE4")))
                pen.circle(x + r * 0.45f, y - r * 0.3f, r * 0.85f, pen.fill(if (look.dark) look.solid else Colors.hex("#C9D6E8")))
            }
            pen.circle(x, y, r, pen.stroke(inkLine, s * 0.035f))
        }
        fun cloudAt(x: Float, y: Float, w: Float, color: Int = cloud) {
            val p = Path()
            p.addCircle(x - w * 0.22f, y, w * 0.22f, Path.Direction.CW)
            p.addCircle(x + w * 0.05f, y - w * 0.12f, w * 0.28f, Path.Direction.CW)
            p.addCircle(x + w * 0.3f, y + w * 0.02f, w * 0.2f, Path.Direction.CW)
            p.addRoundRect(RectF(x - w * 0.44f, y, x + w * 0.5f, y + w * 0.22f), w * 0.11f, w * 0.11f, Path.Direction.CW)
            p.op(Path(), Path.Op.UNION)
            pen.canvas.drawPath(p, pen.fill(color))
            pen.canvas.drawPath(p, pen.stroke(inkLine, s * 0.035f))
        }
        when (cond) {
            Condition.CLEAR -> sunAt(cx, cy, s * 0.26f)
            Condition.PARTLY -> { sunAt(cx + s * 0.14f, cy - s * 0.14f, s * 0.2f); cloudAt(cx - s * 0.06f, cy + s * 0.08f, s * 0.62f) }
            Condition.CLOUDY, Condition.FOG -> {
                cloudAt(cx + s * 0.1f, cy - s * 0.1f, s * 0.5f, Colors.hex("#D9D6CF")); cloudAt(cx - s * 0.05f, cy + s * 0.06f, s * 0.66f)
                if (cond == Condition.FOG) for (i in 0..1) pen.line(cx - s * 0.35f, cy + s * (0.32f + i * 0.1f), cx + s * 0.35f, cy + s * (0.32f + i * 0.1f), look.ink2, s * 0.04f)
            }
            Condition.DRIZZLE, Condition.RAIN, Condition.STORM, Condition.SNOW -> {
                cloudAt(cx, cy - s * 0.08f, s * 0.68f)
                for (i in -1..1) {
                    val x = cx + i * s * 0.18f; val y = cy + s * 0.28f
                    when (cond) {
                        Condition.SNOW -> pen.canvas.drawText("*", x - s * 0.04f, y + s * 0.12f, pen.font(s * 0.24f, Colors.hex("#7FB7E6"), 800))
                        else -> pen.line(x, y, x - s * 0.05f, y + s * (if (cond == Condition.DRIZZLE) 0.08f else 0.15f), Colors.hex("#3D7BD8"), s * 0.05f)
                    }
                }
                if (cond == Condition.STORM) {
                    val b = Path().apply { moveTo(cx + s * 0.05f, cy + s * 0.08f); lineTo(cx - s * 0.06f, cy + s * 0.26f); lineTo(cx + s * 0.03f, cy + s * 0.26f); lineTo(cx - s * 0.05f, cy + s * 0.44f); lineTo(cx + s * 0.14f, cy + s * 0.2f); lineTo(cx + s * 0.04f, cy + s * 0.2f); close() }
                    pen.canvas.drawPath(b, pen.fill(sun)); pen.canvas.drawPath(b, pen.stroke(inkLine, s * 0.025f))
                }
            }
        }
    }

    private fun weather(pen: Pen, setup: Setup, family: Family, rc: RenderContext) {
        val cfg = setup.weather()
        val look = pen.look
        pen.background(RADIUS, INSET)
        val r = inner(pen)
        val place = WeatherStore.resolve(pen.ctx, cfg.spot)
        var rep = place?.let { WeatherStore.report(pen.ctx, it) }
        val f = cfg.units.fahrenheit()
        val name = place?.name ?: if (rc.preview) setup.name else null
        if (rep == null && rc.preview) {
            // A believable sample until real weather arrives.
            val now = rc.now
            rep = com.namanaryan.screenbee.core.WeatherReport(now, 24.0, 26.0, true, 2,
                (0 until 24).map { com.namanaryan.screenbee.core.WeatherHour(now + it * 3_600_000L, 24.0 - it % 6, 20, if (it % 4 == 0) 2 else 1, true) },
                (0 until 7).map { com.namanaryan.screenbee.core.WeatherDay(now + it * 86_400_000L, listOf(2, 1, 61, 3, 0, 2, 80)[it], 26.0 - it % 3, 17.0 + it % 2, 20) })
        }
        if (rep == null) {
            message(pen, if (!cfg.spot.isSet) "Pick a place in ScreenBee" else if (cfg.spot.here && place == null) "Open ScreenBee once to find where you are" else "Getting the weather…")
            return
        }
        val cond = Condition.of(rep.code)
        val condText = if (rep.isDay) cond.day else cond.night
        val today = rep.days.firstOrNull()
        val range = if (cfg.showRange && today != null) "${WeatherStore.temp(today.max, f)} / ${WeatherStore.temp(today.min, f)}" else null
        val rainText = if (cfg.showRain && today != null) "Rain ${today.rain}%" else null
        val details = listOfNotNull(range, rainText, if (cfg.showFeels) "Feels ${WeatherStore.temp(rep.feels, f)}" else null).joinToString(" · ")

        fun now(x: Float, y: Float, maxW: Float, big: Float): Float {
            var yy = pen.textTop(name ?: "Here", x, y, pen.words(13f, look.ink, 700), maxW) + 2
            val tp = pen.font(big * Fonts.numberScale(look.face), look.ink, 800)
            yy = pen.textTop(WeatherStore.temp(rep.temp, f), x, yy - big * 0.12f, tp, maxW)
            yy = pen.textTop(condText, x, yy - 4, pen.words(14f, look.ink, 700), maxW) + 1
            if (details.isNotEmpty()) yy = pen.textTop(details, x, yy, pen.plain(10.5f, look.ink2), maxW)
            return yy
        }

        val zone = TimeZone.getDefault()
        fun strip(x1: Float, x2: Float, y: Float, hgt: Float, days: Boolean, count: Int) {
            val items: List<Triple<String, Int, String>> = if (!days) {
                rep.hours.filter { it.time >= rc.now - 3_600_000 }.take(count).mapIndexed { i, hr ->
                    Triple(if (i == 0) "Now" else shortDate(hr.time, if (android.text.format.DateFormat.is24HourFormat(pen.ctx)) "HH" else "ha", zone).lowercase(), hr.code, WeatherStore.temp(hr.temp, f))
                }
            } else rep.days.take(count).mapIndexed { i, d -> Triple(if (i == 0) "Today" else shortDate(d.time, "EEE", zone), d.code, WeatherStore.temp(d.max, f)) }
            if (items.isEmpty()) return
            val cw = (x2 - x1) / items.size
            items.forEachIndexed { i, (label, code, t) ->
                val cx = x1 + cw * i + cw / 2
                pen.text(label, cx, y + 11, pen.plain(10f, look.ink2), cw, Paint.Align.CENTER)
                weatherArt(pen, Condition.of(code), true, cx, y + hgt * 0.5f, min(cw * 0.72f, hgt * 0.36f))
                pen.text(t, cx, y + hgt - 2, pen.font(13f, look.ink, 800), cw, Paint.Align.CENTER)
            }
        }

        when (family) {
            Family.SMALL -> {
                now(r.left, r.top, r.width(), 44f)
                weatherArt(pen, cond, rep.isDay, r.right - 20, r.top + 46, 44f)
            }
            Family.MEDIUM -> {
                val lw = r.width() * 0.42f
                now(r.left, r.top, lw, 44f)
                weatherArt(pen, cond, rep.isDay, r.left + lw - 16, r.top + 42, 44f)
                strip(r.left + lw + 6, r.right, r.top + 18, r.height() - 30, cfg.strip == WeatherConfig.Strip.DAYS, 5)
            }
            Family.LARGE -> {
                now(r.left, r.top, r.width(), 56f)
                weatherArt(pen, cond, rep.isDay, r.right - 40, r.top + 46, 84f)
                strip(r.left, r.right, r.top + 136, 78f, false, 6)
                // Days list.
                var y = r.top + 226
                for (d in rep.days.take(4)) {
                    pen.text(shortDate(d.time, "EEEE", zone), r.left, y + 16, pen.words(13f, look.ink, 700), r.width() * 0.4f)
                    weatherArt(pen, Condition.of(d.code), true, r.left + r.width() * 0.5f, y + 10, 26f)
                    pen.text("${WeatherStore.temp(d.max, f)}  ${WeatherStore.temp(d.min, f)}", r.right, y + 16, pen.font(13f, look.ink, 700), r.width() * 0.3f, Paint.Align.RIGHT)
                    y += 34
                }
            }
        }
        if (cfg.showBee && family != Family.SMALL) {
            val bee = pen.bee(); val bh = 26f; val bw = bh * bee.width / bee.height
            if (family == Family.MEDIUM) pen.image(bee, RectF(r.left + r.width() * 0.42f - bw, r.bottom - bh, r.left + r.width() * 0.42f, r.bottom), cover = false)
        }
    }

    // MARK: Calendar

    private fun calendar(pen: Pen, setup: Setup, family: Family, rc: RenderContext) {
        val cfg = setup.calendar()
        val look = pen.look
        pen.background(RADIUS, INSET)
        val r = inner(pen)
        val cal = Calendar.getInstance().apply { timeInMillis = rc.now }
        val todayDay = cal.get(Calendar.DAY_OF_MONTH)
        val month = cal.get(Calendar.MONTH)
        val first = (cal.clone() as Calendar).apply { set(Calendar.DAY_OF_MONTH, 1); set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0) }
        val start = (first.clone() as Calendar).apply { while (get(Calendar.DAY_OF_WEEK) != firstDayOfWeek) add(Calendar.DAY_OF_YEAR, -1) }
        val weeks = run {
            val last = (first.clone() as Calendar).apply { add(Calendar.MONTH, 1); add(Calendar.DAY_OF_YEAR, -1) }
            var n = 0; val c = start.clone() as Calendar
            while (!c.after(last)) { c.add(Calendar.DAY_OF_YEAR, 7); n++ }
            n
        }
        val events = CalendarSource.events(pen.ctx, start.timeInMillis, start.timeInMillis + weeks * 7L * 86_400_000, cfg.calendarIDs, cfg.showAllDay)
        val allowed = CalendarSource.allowed(pen.ctx)

        fun grid(box: RectF, chips: Boolean) {
            val headH = if (family == Family.SMALL) 20f else 24f
            pen.text(shortDate(rc.now, "MMMM"), box.left, box.top + headH * 0.72f, pen.font(headH * 0.68f, look.ink, 800), box.width() * 0.7f)
            pen.text(shortDate(rc.now, "yyyy"), box.right, box.top + headH * 0.68f, pen.plain(headH * 0.42f, look.ink2), align = Paint.Align.RIGHT)
            val dowH = headH * 0.6f
            val top = box.top + headH + dowH
            val cw = box.width() / 7; val ch = (box.bottom - top) / weeks
            val dows = (0 until 7).map { i -> shortDate((start.clone() as Calendar).apply { add(Calendar.DAY_OF_YEAR, i) }.timeInMillis, "EEEEE") }
            dows.forEachIndexed { i, d -> pen.text(d, box.left + cw * i + cw / 2, top - 3, pen.plain(headH * 0.36f, look.ink2, true), cw, Paint.Align.CENTER) }
            val line = Colors.alpha(look.ink, 0.25)
            val c = start.clone() as Calendar
            for (wk in 0 until weeks) {
                for (d in 0 until 7) {
                    val cell = RectF(box.left + cw * d, top + ch * wk, box.left + cw * (d + 1), top + ch * (wk + 1))
                    val inMonth = c.get(Calendar.MONTH) == month
                    val isToday = inMonth && c.get(Calendar.DAY_OF_MONTH) == todayDay
                    if (cfg.lines == "full") pen.canvas.drawRect(cell, pen.stroke(line, if (look.sketch) 0.9f else 0.5f))
                    val numSize = min(ch * (if (chips) 0.34f else 0.5f), cw * 0.5f)
                    val ny = if (chips) cell.top + numSize + 2 else cell.centerY() + numSize * 0.36f
                    if (isToday) {
                        pen.circle(cell.centerX(), ny - numSize * 0.36f, numSize * 0.78f, pen.fill(look.accent))
                        if (look.sketch) pen.circle(cell.centerX(), ny - numSize * 0.36f, numSize * 0.78f, pen.stroke(look.ink, 1.1f))
                    }
                    pen.text("${c.get(Calendar.DAY_OF_MONTH)}", cell.centerX(), ny,
                        pen.font(numSize, if (isToday) look.onAccent else if (inMonth) look.ink else Colors.alpha(look.ink, 0.3), if (isToday) 800 else 600),
                        cw, Paint.Align.CENTER)
                    val dayStart = c.timeInMillis; val dayEnd = dayStart + 86_400_000
                    val todays = events.filter { it.begin < dayEnd && it.end > dayStart }
                    if (todays.isNotEmpty() && inMonth) {
                        if (chips && cfg.events == "chips") {
                            todays.take(2).forEachIndexed { i, e ->
                                val y = cell.top + numSize + 5 + i * (ch * 0.26f)
                                val chip = RectF(cell.left + 1.5f, y, cell.right - 1.5f, y + ch * 0.23f)
                                pen.canvas.drawRoundRect(chip, 3f, 3f, pen.fill(Colors.alpha(e.color, 0.3)))
                                pen.text(e.title, chip.left + 2, chip.bottom - chip.height() * 0.25f, pen.plain(chip.height() * 0.7f, look.ink), chip.width() - 3)
                            }
                        } else if (cfg.events == "bars" && chips) {
                            pen.canvas.drawRoundRect(RectF(cell.left + 3, cell.bottom - 5, cell.right - 3, cell.bottom - 2.5f), 1.5f, 1.5f, pen.fill(todays[0].color))
                        } else {
                            pen.canvas.drawCircle(cell.centerX(), ny + numSize * 0.35f, 1.8f, pen.fill(if (isToday) look.ink else todays[0].color))
                        }
                    }
                    c.add(Calendar.DAY_OF_YEAR, 1)
                }
                if (cfg.lines == "weeks" && wk > 0) pen.line(box.left, top + ch * wk, box.right, top + ch * wk, line, 0.9f)
            }
        }

        fun upcoming(box: RectF) {
            pen.textTop("Up next", box.left, box.top, pen.words(13f, look.ink, 800), box.width())
            val list = CalendarSource.events(pen.ctx, rc.now, rc.now + 30L * 86_400_000, cfg.calendarIDs, cfg.showAllDay).filter { it.end > rc.now }
            var y = box.top + 24
            if (!allowed) { pen.fitted("Allow calendars in ScreenBee to see your events", box.left, y, box.width(), 50f, 11f, color = look.ink2, weight = 600); return }
            if (list.isEmpty()) { pen.textTop("Nothing coming up", box.left, y, pen.plain(11f, look.ink2), box.width()); return }
            for (e in list) {
                if (y + 30 > box.bottom) break
                pen.canvas.drawRoundRect(RectF(box.left, y + 2, box.left + 3, y + 26), 1.5f, 1.5f, pen.fill(e.color))
                pen.textTop(e.title, box.left + 8, y, pen.plain(11.5f, look.ink, true), box.width() - 8)
                val whenText = if (e.allDay) shortDate(e.begin, "EEE d MMM") + " · all day" else shortDate(e.begin, "EEE d · " + if (android.text.format.DateFormat.is24HourFormat(pen.ctx)) "HH:mm" else "h:mm a")
                pen.textTop(whenText, box.left + 8, y + 14, pen.plain(10f, look.ink2), box.width() - 8)
                y += 32
            }
        }

        when (family) {
            Family.SMALL -> grid(r, false)
            Family.MEDIUM -> {
                val gw = r.width() * 0.5f
                grid(RectF(r.left, r.top, r.left + gw, r.bottom), false)
                upcoming(RectF(r.left + gw + 16, r.top + 2, r.right, r.bottom))
            }
            Family.LARGE -> grid(r, true)
        }
    }

    // MARK: Steps

    /** Like the iPhone: the full number below 10,000, then "12.3k". */
    fun shortNumber(n: Int): String =
        if (n < 10_000) String.format(Locale.getDefault(), "%,d", n)
        else java.text.DecimalFormat("0.#").format(n / 1000.0) + "k"

    private fun steps(pen: Pen, setup: Setup, family: Family, rc: RenderContext) {
        val cfg = setup.steps()
        val look = pen.look
        pen.background(RADIUS, INSET, transparent = cfg.transparent)
        val r = inner(pen)
        val reading = StepsStore.reading(pen.ctx)
        val steps = if (rc.preview && reading.at == 0L) cfg.sample ?: 6_240 else reading.steps
        val week = if (rc.preview && reading.at == 0L) listOf(8_200, 11_400, 5_300, 9_800, 12_100, 7_400, steps) else reading.week
        val progress = steps / cfg.goal.toFloat()
        val left = cfg.goal - steps
        val caption = if (left <= 0) "Goal reached!" else "${String.format(Locale.getDefault(), "%,d", left)} to go"

        fun ringAt(cx: Float, cy: Float, rad: Float) {
            pen.ring(cx, cy, rad, rad * 0.15f, progress, look.line, look.accent)
            pen.text("👣", cx, cy - rad * 0.3f, Fonts.paint(pen.ctx, com.namanaryan.screenbee.core.FontFace.SYSTEM, rad * 0.22f, look.ink), align = Paint.Align.CENTER)
            val n = String.format(Locale.getDefault(), "%,d", steps)
            var size = rad * 0.46f * Fonts.numberScale(look.face)
            var p = pen.font(size, look.ink, 800)
            while (pen.width(n, p) > rad * 1.45f && size > 10) { size *= 0.92f; p = pen.font(size, look.ink, 800) }
            pen.text(n, cx, cy + rad * 0.14f, p, rad * 1.6f, Paint.Align.CENTER)
            pen.text("of ${shortNumber(cfg.goal)}", cx, cy + rad * 0.44f, pen.words(rad * 0.17f, look.ink2), rad * 1.4f, Paint.Align.CENTER)
        }

        when (family) {
            Family.SMALL, Family.LARGE -> {
                val rad = min(r.width(), r.height() - 20) / 2 - 4
                ringAt(r.centerX(), r.top + rad + 2, rad)
                pen.text(caption, r.centerX(), r.bottom, pen.words(12f, look.ink2), r.width(), Paint.Align.CENTER)
            }
            Family.MEDIUM -> {
                val rad = r.height() / 2 - 2
                ringAt(r.left + rad, r.centerY(), rad)
                val x = r.left + rad * 2 + 18
                pen.textTop(caption, x, r.top, pen.words(13f, look.ink, 700), r.right - x)
                // Seven days of bars with the goal as a dashed line.
                val top = r.top + 24; val bottom = r.bottom - 14
                val maxV = maxOf(cfg.goal, week.maxOrNull() ?: 0).toFloat() * 1.05f
                val bw = (r.right - x) / 7
                val goalY = bottom - (bottom - top) * cfg.goal / maxV
                pen.canvas.drawLine(x, goalY, r.right, goalY, Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = Colors.alpha(look.ink, 0.45); style = Paint.Style.STROKE; strokeWidth = 1f
                    pathEffect = android.graphics.DashPathEffect(floatArrayOf(3f, 3f), 0f)
                })
                val dayCal = Calendar.getInstance().apply { timeInMillis = rc.now; add(Calendar.DAY_OF_YEAR, -6) }
                week.takeLast(7).forEachIndexed { i, v ->
                    val bx = x + bw * i
                    val bh = (bottom - top) * v / maxV
                    val bar = RectF(bx + bw * 0.2f, bottom - bh.coerceAtLeast(2f), bx + bw * 0.8f, bottom)
                    pen.canvas.drawRoundRect(bar, 3f, 3f, pen.fill(if (v >= cfg.goal) look.accent else Colors.alpha(look.accent, 0.45)))
                    if (look.sketch && bh > 4) pen.canvas.drawRoundRect(bar, 3f, 3f, pen.stroke(look.ink, 1f))
                    pen.text(shortDate(dayCal.timeInMillis, "EEEEE"), bx + bw / 2, r.bottom, pen.plain(9f, if (i == 6) look.ink else look.ink2, i == 6), bw, Paint.Align.CENTER)
                    dayCal.add(Calendar.DAY_OF_YEAR, 1)
                }
            }
        }
        if (rc.revealed) {
            val cx = pen.w - 24f; val cy = 24f
            pen.circle(cx, cy, 13f, pen.fill(look.accent))
            pen.circle(cx, cy, 13f, pen.stroke(look.ink, 1.4f))
            pen.text("↻", cx, cy + 6, Fonts.paint(pen.ctx, com.namanaryan.screenbee.core.FontFace.SYSTEM, 17f, look.onAccent, 800), align = Paint.Align.CENTER)
        }
    }
}
