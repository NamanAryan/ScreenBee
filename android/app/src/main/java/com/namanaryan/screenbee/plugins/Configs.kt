package com.namanaryan.screenbee.plugins

import com.namanaryan.screenbee.core.Dates
import com.namanaryan.screenbee.core.bool
import com.namanaryan.screenbee.core.copy
import com.namanaryan.screenbee.core.dbl
import com.namanaryan.screenbee.core.int
import com.namanaryan.screenbee.core.objects
import com.namanaryan.screenbee.core.str
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.UUID

// Each widget's settings, in the same JSON as the iPhone app. Unknown keys in `raw` are kept when saving.

inline fun <reified E : Enum<E>> enumOf(raw: String?, def: E, rawOf: (E) -> String): E =
    enumValues<E>().firstOrNull { rawOf(it) == raw } ?: def

// MARK: Countdown

data class CountdownConfig(
    val title: String = "Big day",
    val emoji: String = "🎉",
    /** Seconds since 2001 (Swift date). */
    val date: Double = Dates.fromMillis(startOfToday() + 30L * 86_400_000),
    val layout: Layout = Layout.NUMBER,
    val unit: Unit = Unit.DAYS,
    val align: Align = Align.LEADING,
    val repeatYearly: Boolean = false,
    val label: String = "",
    val startDate: Double? = null,
    val showHead: Boolean = true,
    val showDate: Boolean = true,
    val showProgress: Boolean = true,
    val raw: JSONObject = JSONObject(),
) {
    enum class Layout(val raw: String, val label: String) { NUMBER("number", "Number"), RING("ring", "Ring"), PAGE("page", "Page"), JOURNEY("journey", "Journey") }
    enum class Unit(val raw: String, val label: String) { DAYS("days", "Days"), WEEKS("weeks", "Weeks"), MONTHS("months", "Months") }
    enum class Align(val raw: String, val label: String) { LEADING("leading", "Left"), CENTER("center", "Centre") }

    fun json() = raw.copy().apply {
        put("title", title); put("emoji", emoji); put("date", date); put("layout", layout.raw); put("unit", unit.raw)
        put("align", align.raw); put("repeatYearly", repeatYearly); put("label", label)
        if (startDate != null) put("startDate", startDate) else remove("startDate")
        put("showHead", showHead); put("showDate", showDate); put("showProgress", showProgress)
    }

    companion object {
        fun from(o: JSONObject): CountdownConfig {
            val d = CountdownConfig()
            var layout = enumOf(o.optString("layout"), d.layout) { it.raw }
            var align = enumOf(o.optString("align"), d.align) { it.raw }
            var showHead = o.bool("showHead", d.showHead)
            // Older builds had other layout names.
            when (o.optString("layout")) {
                "centered" -> { layout = Layout.NUMBER; align = Align.CENTER }
                "big" -> layout = Layout.NUMBER
            }
            if (!o.has("align") && o.optString("layout") == "number") { align = Align.CENTER; showHead = false }
            return CountdownConfig(
                title = o.str("title", d.title), emoji = o.str("emoji", d.emoji), date = o.dbl("date", d.date),
                layout = layout, unit = enumOf(o.optString("unit"), d.unit) { it.raw }, align = align,
                repeatYearly = o.bool("repeatYearly", false), label = o.str("label", ""),
                startDate = if (o.has("startDate") && !o.isNull("startDate")) o.optDouble("startDate") else null,
                showHead = showHead, showDate = o.bool("showDate", true), showProgress = o.bool("showProgress", true), raw = o,
            )
        }

        fun startOfToday(): Long = Calendar.getInstance().apply {
            set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
        }.timeInMillis
    }
}

// MARK: Rotation (Quote, Photos)

data class Rotation(
    val mode: Mode = Mode.INTERVAL,
    val minutes: Int = 60,
    val randomMin: Int = 15,
    val randomMax: Int = 120,
    val dailyMinute: Int = 8 * 60,
    val order: Order = Order.IN_ORDER,
    val raw: JSONObject = JSONObject(),
) {
    enum class Mode(val raw: String, val title: String) {
        INTERVAL("interval", "On a timer"), RANDOM("random", "At random times"), DAILY("daily", "Once a day"), MANUAL("manual", "Only when I tap")
    }
    enum class Order(val raw: String, val title: String) { IN_ORDER("inOrder", "In order"), SHUFFLED("shuffled", "Shuffle"), RANDOM("random", "Fully random") }

    fun json() = raw.copy().apply {
        put("mode", mode.raw); put("minutes", minutes); put("randomMin", randomMin); put("randomMax", randomMax)
        put("dailyMinute", dailyMinute); put("order", order.raw); remove("shuffled")
    }

    /** Which item to show now, and when it next changes. `tapCount` moves a manual rotation on. */
    fun pick(count: Int, now: Long, seed: Long, tapCount: Int = 0): Pair<Int, Long> {
        if (count <= 1) return 0 to Long.MAX_VALUE
        val minute = 60_000L
        val (cycle, next) = when (mode) {
            Mode.INTERVAL -> { val p = minutes.coerceAtLeast(1) * minute; (now / p) to ((now / p + 1) * p) }
            Mode.RANDOM -> {
                // Fixed-length slots with a random change time inside each, so every phone gets the same answer.
                val p = randomMax.coerceAtLeast(randomMin.coerceAtLeast(1)) * minute
                val slot = now / p
                val offset = (kotlin.random.Random(seed + slot).nextDouble() * (p - randomMin * minute).coerceAtLeast(minute)).toLong()
                val at = slot * p + offset
                if (now >= at) (slot * 2 + 1) to (at + p).coerceAtLeast(now + minute) else (slot * 2) to at
            }
            Mode.DAILY -> {
                val c = Calendar.getInstance().apply { timeInMillis = now }
                val change = (c.clone() as Calendar).apply {
                    set(Calendar.HOUR_OF_DAY, dailyMinute / 60); set(Calendar.MINUTE, dailyMinute % 60); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
                }
                if (change.timeInMillis > now) change.add(Calendar.DAY_OF_YEAR, -1)
                val day = change.timeInMillis / 86_400_000
                day to (change.timeInMillis + 86_400_000)
            }
            Mode.MANUAL -> tapCount.toLong() to Long.MAX_VALUE
        }
        val index = when (order) {
            Order.IN_ORDER -> (cycle % count).toInt()
            Order.SHUFFLED -> {
                val round = cycle / count
                val perm = (0 until count).shuffled(kotlin.random.Random(seed + round))
                perm[(cycle % count).toInt()]
            }
            Order.RANDOM -> kotlin.random.Random(seed + cycle).nextInt(count)
        }
        return index to next
    }

    companion object {
        fun from(o: JSONObject?): Rotation {
            if (o == null) return Rotation()
            val d = Rotation()
            val order = if (o.has("order")) enumOf(o.optString("order"), d.order) { it.raw }
            else if (o.optBoolean("shuffled")) Order.SHUFFLED else d.order
            return Rotation(enumOf(o.optString("mode"), d.mode) { it.raw }, o.int("minutes", 60), o.int("randomMin", 15),
                o.int("randomMax", 120), o.int("dailyMinute", 480), order, o)
        }
    }
}

// MARK: Quote

data class QuoteItem(val id: String = UUID.randomUUID().toString().uppercase(), val text: String = "", val author: String = "") {
    fun json() = JSONObject().put("id", id).put("text", text).put("author", author)
    companion object {
        fun from(o: JSONObject) = QuoteItem(o.str("id", UUID.randomUUID().toString().uppercase()), o.str("text", ""), o.str("author", ""))
    }
}

data class QuoteConfig(
    val quotes: List<QuoteItem> = listOf(FALLBACK),
    val rotation: Rotation = Rotation(),
    val source: Source = Source.MINE,
    val every: Every = Every.DAY,
    val raw: JSONObject = JSONObject(),
) {
    enum class Source(val raw: String, val label: String) { MINE("mine", "My quotes"), RANDOM("random", "Random") }
    enum class Every(val raw: String, val label: String, val minutes: Int) {
        HOUR("hour", "Every hour", 60), HALF_DAY("halfDay", "Every 12 hours", 720), DAY("day", "Every day", 1440)
    }

    val nonEmpty get() = quotes.filter { it.text.isNotBlank() }

    fun json() = raw.copy().apply {
        put("quotes", JSONArray(quotes.map { it.json() })); put("rotation", rotation.json()); put("source", source.raw); put("every", every.raw)
    }

    companion object {
        val FALLBACK = QuoteItem(text = "Give good things time.")
        fun from(o: JSONObject): QuoteConfig {
            val qs = o.optJSONArray("quotes")?.objects()?.map { QuoteItem.from(it) }
            return QuoteConfig(qs ?: emptyList(), Rotation.from(o.optJSONObject("rotation")),
                enumOf(o.optString("source"), Source.MINE) { it.raw }, enumOf(o.optString("every"), Every.DAY) { it.raw }, o)
        }

        /** Used for "Random": no connection needed. */
        val builtIn = listOf(
            "The best way out is always through." to "Robert Frost",
            "Act as if what you do makes a difference. It does." to "William James",
            "Well done is better than well said." to "Benjamin Franklin",
            "It does not matter how slowly you go as long as you do not stop." to "Confucius",
            "Do what you can, with what you have, where you are." to "Theodore Roosevelt",
            "Happiness depends upon ourselves." to "Aristotle",
            "Not all those who wander are lost." to "J. R. R. Tolkien",
            "The only way to do great work is to love what you do." to "Steve Jobs",
            "If you want to go fast, go alone. If you want to go far, go together." to "African proverb",
            "Life is what happens when you’re busy making other plans." to "John Lennon",
            "Dwell on the beauty of life." to "Marcus Aurelius",
            "Little by little, one travels far." to "Spanish proverb",
            "Hope is the thing with feathers." to "Emily Dickinson",
            "Stay hungry. Stay foolish." to "Stewart Brand",
        ).map { QuoteItem(text = it.first, author = it.second) }
    }
}

// MARK: Photos

data class PhotoConfig(
    val photos: List<String> = emptyList(),
    val rotation: Rotation = Rotation(),
    val fill: Boolean = true,
    val showName: Boolean = false,
    val raw: JSONObject = JSONObject(),
) {
    fun json() = raw.copy().apply {
        put("photos", JSONArray(photos)); put("rotation", rotation.json()); put("fill", fill); put("showName", showName)
    }
    companion object {
        fun from(o: JSONObject) = PhotoConfig(
            o.optJSONArray("photos")?.let { a -> (0 until a.length()).map { a.optString(it) }.filter { it.isNotEmpty() } } ?: emptyList(),
            Rotation.from(o.optJSONObject("rotation")), o.bool("fill", true), o.bool("showName", false), o,
        )
    }
}

// MARK: Weather

data class WeatherPlace(val name: String, val latitude: Double, val longitude: Double, val detail: String = "") {
    val key get() = String.format(java.util.Locale.US, "%.2f,%.2f", latitude, longitude)
    fun json() = JSONObject().put("name", name).put("latitude", latitude).put("longitude", longitude).put("detail", detail)
    companion object {
        fun from(o: JSONObject?): WeatherPlace? {
            if (o == null || !o.has("latitude") || !o.has("longitude")) return null
            return WeatherPlace(o.str("name", "Here"), o.optDouble("latitude"), o.optDouble("longitude"), o.str("detail", ""))
        }
    }
}

data class WeatherSpot(val here: Boolean = false, val place: WeatherPlace? = null) {
    val isSet get() = here || place != null
    val label get() = if (here) "Where I am" else place?.name ?: "Choose"
    fun json() = JSONObject().apply { put("here", here); place?.let { put("place", it.json()) } }
    companion object {
        fun from(o: JSONObject?) = if (o == null) WeatherSpot() else WeatherSpot(o.bool("here", false), WeatherPlace.from(o.optJSONObject("place")))
    }
}

enum class TemperatureUnit(val raw: String, val label: String) {
    PHONE("phone", "Like this phone"), CELSIUS("celsius", "°C"), FAHRENHEIT("fahrenheit", "°F");
    fun fahrenheit(): Boolean = when (this) {
        PHONE -> java.util.Locale.getDefault().country in setOf("US", "LR", "MM", "BS", "BZ", "KY", "PW")
        CELSIUS -> false
        FAHRENHEIT -> true
    }
}

data class WeatherConfig(
    val spot: WeatherSpot = WeatherSpot(),
    val units: TemperatureUnit = TemperatureUnit.PHONE,
    val strip: Strip = Strip.HOURS,
    val showRange: Boolean = true,
    val showRain: Boolean = true,
    val showFeels: Boolean = false,
    val showBee: Boolean = true,
    val raw: JSONObject = JSONObject(),
) {
    enum class Strip(val raw: String, val label: String) { HOURS("hours", "Next hours"), DAYS("days", "Next days") }
    fun json() = raw.copy().apply {
        put("spot", spot.json()); put("units", units.raw); put("strip", strip.raw); put("showRange", showRange)
        put("showRain", showRain); put("showFeels", showFeels); put("showBee", showBee)
    }
    companion object {
        fun from(o: JSONObject) = WeatherConfig(
            WeatherSpot.from(o.optJSONObject("spot")), enumOf(o.optString("units"), TemperatureUnit.PHONE) { it.raw },
            enumOf(o.optString("strip"), Strip.HOURS) { it.raw }, o.bool("showRange", true), o.bool("showRain", true),
            o.bool("showFeels", false), o.bool("showBee", true), o,
        )
    }
}

// MARK: Clock

data class ClockCity(val name: String, val zone: String) {
    fun json() = JSONObject().put("name", name).put("zone", zone)
    companion object {
        fun from(o: JSONObject?) = o?.let { if (it.has("zone")) ClockCity(it.str("name", it.optString("zone")), it.optString("zone")) else null }

        /** Every time zone, named after its city. */
        val all: List<ClockCity> by lazy {
            val extra = listOf("Bengaluru" to "Asia/Kolkata", "Mumbai" to "Asia/Kolkata", "Delhi" to "Asia/Kolkata",
                "San Francisco" to "America/Los_Angeles", "Beijing" to "Asia/Shanghai")
            val renamed = mapOf("Calcutta" to null, "Katmandu" to "Kathmandu", "Saigon" to "Ho Chi Minh City", "Rangoon" to "Yangon")
            val out = extra.map { ClockCity(it.first, it.second) }.toMutableList()
            val seen = out.map { it.name }.toMutableSet()
            for (id in java.util.TimeZone.getAvailableIDs().sorted()) {
                if (!id.contains('/') || id.startsWith("Etc/") || id.startsWith("SystemV/")) continue
                val raw = id.substringAfterLast('/').replace('_', ' ')
                val name = if (renamed.containsKey(raw)) renamed[raw] ?: continue else raw
                if (seen.add(name)) out.add(ClockCity(name, id))
            }
            out.sortedBy { it.name }
        }
    }
}

data class ClockConfig(
    val face: Face = Face.BEE,
    val home: ClockCity? = null,
    val cities: List<ClockCity> = emptyList(),
    val hours: Hours = Hours.PHONE,
    val numerals: Numerals = Numerals.QUARTERS,
    val stacked: Boolean = false,
    val showDate: Boolean = true,
    val showEvent: Boolean = false,
    val showProgress: Boolean = false,
    val showGreeting: Boolean = false,
    val greetingName: String = "",
    val showWeather: Boolean = false,
    val weather: WeatherSpot = WeatherSpot(),
    val units: TemperatureUnit = TemperatureUnit.PHONE,
    val raw: JSONObject = JSONObject(),
) {
    enum class Face(val raw: String, val label: String) {
        ANALOG("analog", "Analog"), DIGITAL("digital", "Digital"), WORDS("words", "Words"), BEE("bee", "Bee"), FLOWER("flower", "Flower");
        val isDial get() = this == ANALOG || this == BEE || this == FLOWER
    }
    enum class Hours(val raw: String, val label: String) { PHONE("phone", "Like this phone"), H12("h12", "12-hour"), H24("h24", "24-hour") }
    enum class Numerals(val raw: String, val label: String) { ALL("all", "All"), QUARTERS("quarters", "12 3 6 9"), NONE("none", "None") }

    val zone: java.util.TimeZone get() = home?.let { java.util.TimeZone.getTimeZone(it.zone) } ?: java.util.TimeZone.getDefault()

    fun json() = raw.copy().apply {
        put("face", face.raw); if (home != null) put("home", home.json()) else remove("home")
        put("cities", JSONArray(cities.map { it.json() })); put("hours", hours.raw); put("numerals", numerals.raw)
        put("stacked", stacked); put("showDate", showDate); put("showEvent", showEvent); put("showProgress", showProgress)
        put("showGreeting", showGreeting); put("greetingName", greetingName); put("showWeather", showWeather)
        put("weather", weather.json()); put("units", units.raw)
    }

    companion object {
        const val MAX_CITIES = 4
        fun from(o: JSONObject): ClockConfig {
            val d = ClockConfig()
            return ClockConfig(
                enumOf(o.optString("face"), d.face) { it.raw }, ClockCity.from(o.optJSONObject("home")),
                o.optJSONArray("cities")?.objects()?.mapNotNull { ClockCity.from(it) }?.take(MAX_CITIES) ?: emptyList(),
                enumOf(o.optString("hours"), d.hours) { it.raw }, enumOf(o.optString("numerals"), d.numerals) { it.raw },
                o.bool("stacked", false), o.bool("showDate", true), o.bool("showEvent", false), o.bool("showProgress", false),
                o.bool("showGreeting", false), o.str("greetingName", ""), o.bool("showWeather", false),
                WeatherSpot.from(o.optJSONObject("weather")), enumOf(o.optString("units"), TemperatureUnit.PHONE) { it.raw }, o,
            )
        }
    }
}

// MARK: Calendar

data class CalendarConfig(
    /** Phone calendars to show; empty = all. (iPhone calendar ids don't carry over.) */
    val calendarIDs: List<String> = emptyList(),
    val showAllDay: Boolean = true,
    val showLocal: Boolean = true,
    val lines: String = "full",
    val events: String = "chips",
    val raw: JSONObject = JSONObject(),
) {
    fun json() = raw.copy().apply {
        put("calendarIDs", JSONArray(calendarIDs)); put("showAllDay", showAllDay); put("showLocal", showLocal)
        val g = optJSONObject("grid")?.copy() ?: JSONObject()
        g.put("lines", lines); g.put("events", events)
        put("grid", g)
    }
    companion object {
        val LINES = listOf("full" to "Full grid", "weeks" to "Week dividers", "none" to "None")
        val EVENTS = listOf("chips" to "Chips", "bars" to "Bars", "dots" to "Dots")
        fun from(o: JSONObject): CalendarConfig {
            val g = o.optJSONObject("grid") ?: JSONObject()
            return CalendarConfig(
                o.optJSONArray("calendarIDs")?.let { a -> (0 until a.length()).map { a.optString(it) } } ?: emptyList(),
                o.bool("showAllDay", true), o.bool("showLocal", true),
                g.str("lines", "full").takeIf { v -> LINES.any { it.first == v } } ?: "full",
                g.str("events", "chips").takeIf { v -> EVENTS.any { it.first == v } } ?: "chips", o,
            )
        }
    }
}

// MARK: Steps

data class StepsConfig(val goal: Int = 10_000, val transparent: Boolean = false, val sample: Int? = null, val raw: JSONObject = JSONObject()) {
    fun json() = raw.copy().apply {
        put("goal", goal); put("transparent", transparent); if (sample != null) put("sample", sample) else remove("sample")
    }
    companion object {
        fun from(o: JSONObject) = StepsConfig(o.int("goal", 10_000).coerceIn(1_000, 100_000), o.bool("transparent", false),
            if (o.has("sample")) o.optInt("sample") else null, o)
    }
}
