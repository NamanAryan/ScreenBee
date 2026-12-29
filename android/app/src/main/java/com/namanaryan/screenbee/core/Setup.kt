package com.namanaryan.screenbee.core

import android.util.Base64
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

/**
 * One saved widget setup, e.g. "Goa trip countdown". Same JSON shape as the iPhone app:
 * `payload` is the widget's own settings as base64 JSON, dates are seconds since 2001-01-01.
 * Unknown fields are kept, so files from a newer or older app still round-trip.
 */
data class Setup(
    val id: String = UUID.randomUUID().toString().uppercase(),
    val kind: String,
    val name: String,
    val style: SetupStyle = SetupStyle(),
    /** The widget's own settings (decoded payload). */
    val config: JSONObject = JSONObject(),
    val createdAt: Double = Dates.nowRef(),
    val updatedAt: Double = Dates.nowRef(),
    private val extra: JSONObject = JSONObject(),
) {
    fun toJson(): JSONObject {
        val o = JSONObject(extra.toString())
        o.put("id", id)
        o.put("kind", kind)
        o.put("name", name)
        o.put("style", style.toJson())
        o.put("payload", Base64.encodeToString(config.toString().toByteArray(), Base64.NO_WRAP))
        o.put("createdAt", createdAt)
        o.put("updatedAt", updatedAt)
        return o
    }

    companion object {
        /** Lenient: only id, kind and name are required. */
        fun from(o: JSONObject): Setup? {
            val id = o.optString("id").takeIf { it.isNotEmpty() } ?: return null
            val kind = o.optString("kind").takeIf { it.isNotEmpty() } ?: return null
            if (!o.has("name")) return null
            val config = runCatching {
                JSONObject(String(Base64.decode(o.optString("payload"), Base64.DEFAULT)))
            }.getOrElse { JSONObject() }
            val now = Dates.nowRef()
            return Setup(
                id = id, kind = kind, name = o.optString("name"),
                style = o.optJSONObject("style")?.let { SetupStyle.from(it) } ?: SetupStyle(),
                config = config,
                createdAt = o.optDouble("createdAt").takeUnless { it.isNaN() } ?: now,
                updatedAt = o.optDouble("updatedAt").takeUnless { it.isNaN() } ?: now,
                extra = o,
            )
        }
    }
}

/** Stored raw values match the iPhone app: never rename them. */
enum class Theme(val raw: String, val label: String) {
    AUTO("auto", "Auto"), PAPER("paper", "Light"), INK("ink", "Dark"), HONEY("honey", "Honey"),
    SAGE("sage", "Sage"), MIST("mist", "Mist"), PEACH("peach", "Peach"), LILAC("lilac", "Lilac"),
    SKY("sky", "Sky"), MINT("mint", "Mint"), BUBBLEGUM("bubblegum", "Candy"), CHERRY("cherry", "Cherry"),
    NAVY("navy", "Night"), COCOA("cocoa", "Cocoa");

    companion object {
        fun of(raw: String?): Theme = when (raw) {
            "accent" -> HONEY
            "dark" -> INK
            "light" -> PAPER
            else -> entries.firstOrNull { it.raw == raw } ?: AUTO
        }
    }
}

enum class Background(val raw: String, val label: String) {
    SOLID("solid", "Solid"), GRADIENT("gradient", "Gradient"), PHOTO("photo", "Photo");
    companion object { fun of(raw: String?) = entries.firstOrNull { it.raw == raw } }
}

enum class FontFace(val raw: String, val label: String, val playful: Boolean) {
    HAND("hand", "Marker", true), PENCIL("pencil", "Pencil", true), SCRIBBLE("scribble", "Scribble", true),
    PRINT("print", "Print", true), SYSTEM("system", "Roboto", false), ROUNDED("rounded", "Rounded", false),
    SERIF("serif", "Serif", false), MONO("mono", "Mono", false);

    companion object {
        fun of(raw: String?) = entries.firstOrNull { it.raw == raw }
        fun options(finish: Finish) = entries.filter { it.playful == (finish == Finish.SKETCH) }
    }
}

enum class Finish(val raw: String, val label: String) {
    SKETCH("sketch", "Hand-drawn"), CLEAN("clean", "Clean");
    companion object { fun of(raw: String?) = entries.firstOrNull { it.raw == raw } }
}

data class SetupStyle(
    val theme: Theme = Theme.PAPER,
    val finish: Finish = Finish.SKETCH,
    val accentHex: String = DEFAULT_ACCENT,
    val background: Background = Background.SOLID,
    val photo: String? = null,
    val typeface: FontFace = FontFace.HAND,
    val padding: Double = 16.0,
) {
    val backgroundPhoto: String? get() = if (background == Background.PHOTO) photo else null

    fun toJson(): JSONObject = JSONObject().apply {
        put("theme", theme.raw)
        put("finish", finish.raw)
        put("accentHex", accentHex)
        put("background", background.raw)
        photo?.let { put("photo", it) }
        put("typeface", typeface.raw)
        put("padding", padding)
    }

    companion object {
        const val DEFAULT_ACCENT = "#F5B700"

        fun from(o: JSONObject) = SetupStyle(
            theme = if (o.has("theme")) Theme.of(o.optString("theme")) else Theme.PAPER,
            // Setups saved before finishes existed keep their plain look.
            finish = Finish.of(o.optString("finish")) ?: Finish.CLEAN,
            accentHex = o.optString("accentHex").ifEmpty { DEFAULT_ACCENT },
            background = Background.of(o.optString("background")) ?: Background.SOLID,
            photo = o.optString("photo").ifEmpty { null },
            typeface = FontFace.of(o.optString("typeface")) ?: FontFace.SYSTEM,
            padding = o.optDouble("padding", 16.0).let { if (it.isNaN()) 16.0 else it }.coerceIn(10.0, 24.0),
        )
    }
}

/** Swift's default date encoding: seconds since 2001-01-01 UTC. */
object Dates {
    private const val REF = 978_307_200L
    fun nowRef(): Double = System.currentTimeMillis() / 1000.0 - REF
    fun toMillis(ref: Double): Long = ((ref + REF) * 1000).toLong()
    fun fromMillis(ms: Long): Double = ms / 1000.0 - REF
}

// Small JSON helpers for lenient reading.
fun JSONObject.str(key: String, def: String) = if (has(key) && !isNull(key)) optString(key, def) else def
fun JSONObject.bool(key: String, def: Boolean) = if (has(key)) optBoolean(key, def) else def
fun JSONObject.int(key: String, def: Int) = if (has(key)) optInt(key, def) else def
fun JSONObject.dbl(key: String, def: Double) = if (has(key)) optDouble(key, def).let { if (it.isNaN()) def else it } else def
fun JSONObject.copy() = JSONObject(toString())
fun JSONArray.objects(): List<JSONObject> = (0 until length()).mapNotNull { optJSONObject(it) }
