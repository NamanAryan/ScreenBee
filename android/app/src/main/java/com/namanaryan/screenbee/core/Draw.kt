package com.namanaryan.screenbee.core

import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.Canvas
import android.graphics.LinearGradient
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PathMeasure
import android.graphics.RectF
import android.graphics.Shader
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import androidx.core.content.res.ResourcesCompat
import com.namanaryan.screenbee.R
import kotlin.math.PI
import kotlin.math.cos
import kotlin.math.max
import kotlin.math.min
import kotlin.math.sin
import kotlin.random.Random
import android.graphics.Typeface as AndroidTypeface

/** Wobbly outlines, shared by widgets and the app's own cards and buttons. */
object Sketch {
    fun path(r: RectF, radius: Float, jitter: Float, rnd: Random): Path {
        val p = Path()
        if (jitter == 0f) { p.addRoundRect(r, radius, radius, Path.Direction.CW); return p }
        val base = Path().apply { addRoundRect(r, radius, radius, Path.Direction.CW) }
        val m = PathMeasure(base, true)
        val n = max(8, (m.length / 9f).toInt())
        val pos = FloatArray(2); val tan = FloatArray(2)
        var drift = 0f
        for (i in 0..n) {
            m.getPosTan(m.length * (i % n) / n, pos, tan)
            drift = (drift + (rnd.nextFloat() - 0.5f) * jitter).coerceIn(-jitter, jitter)
            val x = pos[0] - tan[1] * drift; val y = pos[1] + tan[0] * drift
            if (i == 0) p.moveTo(x, y) else p.lineTo(x, y)
        }
        p.close()
        return p
    }
}

/** The bundled fonts (shared with the iPhone app). */
object Fonts {
    private val cache = HashMap<Int, AndroidTypeface>()

    fun get(ctx: Context, res: Int): AndroidTypeface =
        cache.getOrPut(res) { runCatching { ResourcesCompat.getFont(ctx, res) }.getOrNull() ?: AndroidTypeface.DEFAULT }

    /** Display face for numbers and headlines. */
    fun paint(ctx: Context, face: FontFace, size: Float, color: Int, weight: Int = 700): TextPaint {
        val p = TextPaint(Paint.ANTI_ALIAS_FLAG)
        p.color = color
        when (face) {
            FontFace.SYSTEM -> { p.typeface = AndroidTypeface.create(AndroidTypeface.DEFAULT, if (weight >= 600) AndroidTypeface.BOLD else AndroidTypeface.NORMAL); p.textSize = size }
            FontFace.HAND -> { p.typeface = get(ctx, R.font.shantellsans); p.fontVariationSettings = "'wght' $weight, 'INFM' 100, 'BNCE' 40"; p.textSize = size }
            FontFace.PENCIL -> { p.typeface = get(ctx, R.font.gaegu_bold); p.textSize = size * 1.12f }
            FontFace.SCRIBBLE -> { p.typeface = get(ctx, R.font.caveat); p.fontVariationSettings = "'wght' 700"; p.textSize = size * 1.22f }
            FontFace.PRINT -> { p.typeface = get(ctx, R.font.patrickhand_regular); p.textSize = size * 1.08f }
            FontFace.SERIF -> { p.typeface = get(ctx, R.font.instrumentserif_regular); p.textSize = size }
            FontFace.ROUNDED -> { p.typeface = get(ctx, R.font.nunito); p.fontVariationSettings = "'wght' ${if (weight >= 600) 800 else 600}"; p.textSize = size }
            FontFace.MONO -> { p.typeface = get(ctx, R.font.jetbrainsmono_semibold); p.textSize = size }
        }
        return p
    }

    /** Serif runs small; mono runs wide. */
    fun numberScale(face: FontFace) = when (face) { FontFace.SERIF -> 1.2f; FontFace.MONO -> 0.86f; else -> 1f }

    /** Hand-lettered fonts space curly apostrophes badly, so they get straight ones. */
    fun text(face: FontFace, s: String) = if (face.playful) s.replace('’', '\'').replace('‘', '\'') else s
}

/**
 * Drawing kit for one widget render. Units are dp; the canvas is already scaled.
 * Hand-drawn shapes wobble a little, with a fixed seed so they don't jump between renders.
 */
class Pen(val ctx: Context, val canvas: Canvas, val look: WidgetLook, val w: Float, val h: Float, seed: Int = 7) {
    private val rnd = Random(seed)
    val pad get() = look.padding

    fun fill(color: Int) = Paint(Paint.ANTI_ALIAS_FLAG).apply { this.color = color; style = Paint.Style.FILL }
    fun stroke(color: Int, width: Float) = Paint(Paint.ANTI_ALIAS_FLAG).apply {
        this.color = color; style = Paint.Style.STROKE; strokeWidth = width; strokeCap = Paint.Cap.ROUND; strokeJoin = Paint.Join.ROUND
    }

    fun font(size: Float, color: Int = look.ink, weight: Int = 700, face: FontFace = look.face) = Fonts.paint(ctx, face, size, color, weight)
    /** Small words (labels, dates): Marker at a lighter weight, other faces as they are. */
    fun words(size: Float, color: Int = look.ink2, weight: Int = 600) = font(size, color, weight)
    /** Plain small print for clean details. */
    fun plain(size: Float, color: Int = look.ink2, bold: Boolean = false) = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
        this.color = color; textSize = size
        typeface = AndroidTypeface.create(AndroidTypeface.DEFAULT, if (bold) AndroidTypeface.BOLD else AndroidTypeface.NORMAL)
    }

    /** Single line, ellipsized to `maxW`. `y` is the baseline. */
    fun text(s: String, x: Float, y: Float, p: TextPaint, maxW: Float = w, align: Paint.Align = Paint.Align.LEFT) {
        val t = TextUtils.ellipsize(Fonts.text(look.face, s), p, maxW, TextUtils.TruncateAt.END).toString()
        p.textAlign = align
        canvas.drawText(t, x, y, p)
        p.textAlign = Paint.Align.LEFT
    }

    /** Top of the text box at `top`; returns the bottom. */
    fun textTop(s: String, x: Float, top: Float, p: TextPaint, maxW: Float = w, align: Paint.Align = Paint.Align.LEFT): Float {
        val fm = p.fontMetrics
        text(s, x, top - fm.ascent, p, maxW, align)
        return top - fm.ascent + fm.descent
    }

    fun width(s: String, p: TextPaint) = p.measureText(Fonts.text(look.face, s))

    /** Wrapped text that shrinks until it fits the box. Returns the laid-out height. */
    fun fitted(s: String, x: Float, top: Float, maxW: Float, maxH: Float, start: Float, minSize: Float = 9f,
               color: Int = look.ink, weight: Int = 700, align: Layout.Alignment = Layout.Alignment.ALIGN_NORMAL,
               face: FontFace = look.face, lineSpacing: Float = 1f): Float {
        val text = Fonts.text(face, s)
        var size = start
        var layout: StaticLayout
        while (true) {
            val p = Fonts.paint(ctx, face, size, color, weight)
            layout = StaticLayout.Builder.obtain(text, 0, text.length, p, max(1, maxW.toInt()))
                .setAlignment(align).setLineSpacing(0f, lineSpacing).setIncludePad(false).build()
            val widest = (0 until layout.lineCount).maxOfOrNull { layout.getLineWidth(it) } ?: 0f
            if ((layout.height <= maxH && widest <= maxW + 0.5f) || size <= minSize) break
            size *= 0.92f
        }
        if (layout.height > maxH) {
            // Still too long at the smallest size: cut lines off with an ellipsis.
            val p = Fonts.paint(ctx, face, size, color, weight)
            val lines = max(1, (maxH / (layout.height.toFloat() / layout.lineCount)).toInt())
            layout = StaticLayout.Builder.obtain(text, 0, text.length, p, max(1, maxW.toInt()))
                .setAlignment(align).setLineSpacing(0f, lineSpacing).setIncludePad(false)
                .setMaxLines(lines).setEllipsize(TextUtils.TruncateAt.END).build()
        }
        canvas.save(); canvas.translate(x, top); layout.draw(canvas); canvas.restore()
        return layout.height.toFloat()
    }

    // MARK: shapes

    /** A rounded rect whose sides wobble when the look is hand-drawn. */
    fun shape(r: RectF, radius: Float, jitter: Float = if (look.sketch) 0.9f else 0f): Path = Sketch.path(r, radius, jitter, rnd)

    /** A card: fill, then an ink outline and an off-register honey shadow when hand-drawn. */
    fun card(r: RectF, radius: Float, fillColor: Int, outline: Int = look.ink, shadow: Int? = null, width: Float = 1.6f) {
        if (look.sketch && shadow != null) canvas.drawPath(shape(RectF(r.left + 2.5f, r.top + 3f, r.right + 2.5f, r.bottom + 3f), radius), fill(shadow))
        canvas.drawPath(shape(r, radius), fill(fillColor))
        if (look.sketch) canvas.drawPath(shape(r, radius), stroke(outline, width))
    }

    /** A line that wobbles when hand-drawn. */
    fun line(x1: Float, y1: Float, x2: Float, y2: Float, color: Int, width: Float) {
        val p = Path(); p.moveTo(x1, y1)
        if (look.sketch) {
            val mx = (x1 + x2) / 2 + (rnd.nextFloat() - 0.5f) * 1.5f
            val my = (y1 + y2) / 2 + (rnd.nextFloat() - 0.5f) * 1.8f
            p.quadTo(mx, my, x2, y2)
        } else p.lineTo(x2, y2)
        canvas.drawPath(p, stroke(color, width))
    }

    /** A circle, a little off-round when hand-drawn. */
    fun circle(cx: Float, cy: Float, r: Float, paint: Paint) {
        if (!look.sketch) { canvas.drawCircle(cx, cy, r, paint); return }
        val p = Path()
        val n = 36
        val wob = r * 0.025f
        val o = rnd.nextFloat() * 6f
        for (i in 0..n) {
            val a = 2 * PI * i / n
            val rr = r + sin(a * 3 + o).toFloat() * wob
            val x = cx + cos(a).toFloat() * rr; val y = cy + sin(a).toFloat() * rr
            if (i == 0) p.moveTo(x, y) else p.lineTo(x, y)
        }
        p.close()
        canvas.drawPath(p, paint)
    }

    /** Progress ring from 12 o'clock. */
    fun ring(cx: Float, cy: Float, r: Float, width: Float, progress: Float, track: Int, fillColor: Int) {
        circle(cx, cy, r, stroke(track, width))
        if (progress > 0f) {
            val oval = RectF(cx - r, cy - r, cx + r, cy + r)
            canvas.drawArc(oval, -90f, 360f * min(1f, progress), false, stroke(fillColor, width))
        }
        if (look.sketch) {
            circle(cx, cy, r + width / 2 + 0.6f, stroke(Colors.alpha(look.ink, 0.55), 1f))
            circle(cx, cy, r - width / 2 - 0.6f, stroke(Colors.alpha(look.ink, 0.55), 1f))
        }
    }

    /** Rounded bar, track then fill. */
    fun bar(r: RectF, value: Float, track: Int, fillColor: Int) {
        val rad = r.height() / 2
        canvas.drawRoundRect(r, rad, rad, fill(track))
        if (value > 0) canvas.drawRoundRect(RectF(r.left, r.top, r.left + max(r.height(), r.width() * min(1f, value)), r.bottom), rad, rad, fill(fillColor))
    }

    /** A short hand-drawn underline. */
    fun squiggle(x: Float, y: Float, len: Float, color: Int, width: Float = 3f) {
        val p = Path(); p.moveTo(x, y)
        if (look.sketch) p.cubicTo(x + len * 0.3f, y - 1.6f, x + len * 0.65f, y + 1.8f, x + len, y - 0.6f) else p.lineTo(x + len, y)
        canvas.drawPath(p, stroke(color, width))
    }

    fun image(b: Bitmap, dst: RectF, radius: Float = 0f, cover: Boolean = true) {
        val src = if (cover) {
            val s = max(dst.width() / b.width, dst.height() / b.height)
            val sw = dst.width() / s; val sh = dst.height() / s
            android.graphics.Rect(((b.width - sw) / 2).toInt(), ((b.height - sh) / 2).toInt(), ((b.width + sw) / 2).toInt(), ((b.height + sh) / 2).toInt())
        } else null
        canvas.save()
        if (radius > 0) canvas.clipPath(Path().apply { addRoundRect(dst, radius, radius, Path.Direction.CW) })
        canvas.drawBitmap(b, src, dst, Paint(Paint.FILTER_BITMAP_FLAG or Paint.ANTI_ALIAS_FLAG))
        canvas.restore()
    }

    fun bee(): Bitmap = BitmapFactory.decodeResource(ctx.resources, R.drawable.bee)

    /** Background fill of the whole widget, inside its rounded card. */
    fun background(radius: Float, inset: Float, transparent: Boolean = false) {
        val r = RectF(inset, inset, w - inset, h - inset)
        if (transparent) return
        val photo = look.photo?.let { PhotoStore.load(ctx, it, 1100) }
        if (photo != null) {
            image(photo, r, radius)
            val scrim = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                shader = LinearGradient(0f, r.top + r.height() * 0.4f, 0f, r.bottom, 0, Colors.alpha(0, 0.5), Shader.TileMode.CLAMP)
            }
            canvas.drawPath(Path().apply { addRoundRect(r, radius, radius, Path.Direction.CW) }, scrim)
            if (look.sketch) canvas.drawPath(shape(r, radius), stroke(Palette.ink, 2f))
            return
        }
        val p = if (look.useGradient) Paint(Paint.ANTI_ALIAS_FLAG).apply {
            shader = LinearGradient(r.left, r.top, r.right, r.bottom, look.gradient[0], look.gradient[1], Shader.TileMode.CLAMP)
        } else fill(look.solid)
        if (look.sketch) {
            canvas.drawPath(shape(r, radius), p)
            canvas.drawPath(shape(r, radius), stroke(if (look.dark) Colors.alpha(-1, 0.85) else Palette.ink, 2f))
        } else canvas.drawRoundRect(r, radius, radius, p)
    }
}
