package com.namanaryan.screenbee.core

import android.Manifest
import android.annotation.SuppressLint
import android.content.Context
import android.content.pm.PackageManager
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.graphics.ImageDecoder
import android.location.LocationManager
import android.net.Uri
import android.os.Build
import android.provider.CalendarContract
import androidx.core.content.ContextCompat
import androidx.health.connect.client.HealthConnectClient
import androidx.health.connect.client.permission.HealthPermission
import androidx.health.connect.client.records.StepsRecord
import androidx.health.connect.client.request.AggregateGroupByPeriodRequest
import androidx.health.connect.client.request.AggregateRequest
import androidx.health.connect.client.time.TimeRangeFilter
import com.namanaryan.screenbee.plugins.WeatherPlace
import com.namanaryan.screenbee.plugins.WeatherSpot
import org.json.JSONObject
import java.io.File
import java.net.HttpURLConnection
import java.net.URL
import java.net.URLEncoder
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.Period
import java.time.ZoneId
import java.util.Calendar
import java.util.UUID

// MARK: Photos

/** Picked photos, copied and shrunk into the app's folder. Nothing leaves the phone. */
object PhotoStore {
    private fun dir(ctx: Context) = File(ctx.filesDir, "photos").apply { mkdirs() }
    private val cache = android.util.LruCache<String, Bitmap>(6)

    /** Copies a picked photo in; returns its file name. */
    fun add(ctx: Context, uri: Uri): String? = runCatching {
        val bmp = if (Build.VERSION.SDK_INT >= 28) {
            ImageDecoder.decodeBitmap(ImageDecoder.createSource(ctx.contentResolver, uri)) { d, info, _ ->
                val s = info.size
                val scale = minOf(1f, 1600f / maxOf(s.width, s.height))
                d.setTargetSize((s.width * scale).toInt().coerceAtLeast(1), (s.height * scale).toInt().coerceAtLeast(1))
                d.allocator = ImageDecoder.ALLOCATOR_SOFTWARE
            }
        } else ctx.contentResolver.openInputStream(uri).use { BitmapFactory.decodeStream(it) }
        val name = "${UUID.randomUUID().toString().uppercase()}.jpg"
        File(dir(ctx), name).outputStream().use { bmp.compress(Bitmap.CompressFormat.JPEG, 86, it) }
        name
    }.getOrNull()

    fun load(ctx: Context, name: String, maxPixel: Int = 1100): Bitmap? {
        val key = "$name@$maxPixel"
        cache.get(key)?.let { return it }
        val f = File(dir(ctx), name)
        if (!f.exists()) return null
        val o = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeFile(f.path, o)
        var sample = 1
        while (maxOf(o.outWidth, o.outHeight) / (sample * 2) >= maxPixel) sample *= 2
        return BitmapFactory.decodeFile(f.path, BitmapFactory.Options().apply { inSampleSize = sample })?.also { cache.put(key, it) }
    }

    /** Removes photos no setup uses any more. */
    fun prune(ctx: Context, used: Set<String>) {
        dir(ctx).listFiles()?.filter { it.name !in used && it.name != "sample-flower.jpg" }?.forEach { it.delete() }
    }

    /** A sample photo for the gallery, copied from the app's assets once. */
    fun sample(ctx: Context): String {
        val f = File(dir(ctx), "sample-flower.jpg")
        if (!f.exists()) runCatching { ctx.assets.open("sample-flower.jpg").use { i -> f.outputStream().use { i.copyTo(it) } } }
        return f.name
    }
}

// MARK: Weather (Open-Meteo, free and keyless)

data class WeatherHour(val time: Long, val temp: Double, val rain: Int, val code: Int, val isDay: Boolean)
data class WeatherDay(val time: Long, val code: Int, val max: Double, val min: Double, val rain: Int)
data class WeatherReport(
    val fetched: Long, val temp: Double, val feels: Double, val isDay: Boolean, val code: Int,
    val hours: List<WeatherHour>, val days: List<WeatherDay>,
)

enum class Condition(val day: String, val night: String) {
    CLEAR("Sunny", "Clear"), PARTLY("Some sun", "Some clouds"), CLOUDY("Cloudy", "Cloudy"), FOG("Foggy", "Foggy"),
    DRIZZLE("Drizzle", "Drizzle"), RAIN("Rain", "Rain"), SNOW("Snow", "Snow"), STORM("Storms", "Storms");

    companion object {
        fun of(code: Int) = when (code) {
            0, 1 -> CLEAR; 2 -> PARTLY; 45, 48 -> FOG; in 51..57 -> DRIZZLE; in 61..67, in 80..82 -> RAIN
            in 71..77, 85, 86 -> SNOW; in 95..99 -> STORM; else -> CLOUDY
        }
    }
}

object WeatherStore {
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("weather", Context.MODE_PRIVATE)

    private fun get(url: String, query: Map<String, String>): String {
        val q = query.entries.sortedBy { it.key }.joinToString("&") { "${it.key}=${URLEncoder.encode(it.value, "UTF-8")}" }
        val c = URL("$url?$q").openConnection() as HttpURLConnection
        c.connectTimeout = 6000; c.readTimeout = 8000
        c.setRequestProperty("User-Agent", "ScreenBee")
        try {
            if (c.responseCode != 200) error("HTTP ${c.responseCode}")
            return c.inputStream.bufferedReader().readText()
        } finally { c.disconnect() }
    }

    /** "Where I am": the last place the phone knew, saved when the app is open (no location in the background). */
    fun herePlace(ctx: Context): WeatherPlace? = prefs(ctx).getString("here", null)?.let { WeatherPlace.from(JSONObject(it)) }

    fun resolve(ctx: Context, spot: WeatherSpot) = if (spot.here) herePlace(ctx) else spot.place

    @SuppressLint("MissingPermission")
    fun updateHere(ctx: Context): WeatherPlace? {
        if (ContextCompat.checkSelfPermission(ctx, Manifest.permission.ACCESS_COARSE_LOCATION) != PackageManager.PERMISSION_GRANTED) return herePlace(ctx)
        val lm = ctx.getSystemService(LocationManager::class.java) ?: return herePlace(ctx)
        val loc = listOf(LocationManager.NETWORK_PROVIDER, LocationManager.PASSIVE_PROVIDER, LocationManager.GPS_PROVIDER)
            .mapNotNull { runCatching { lm.getLastKnownLocation(it) }.getOrNull() }.maxByOrNull { it.time } ?: return herePlace(ctx)
        val name = runCatching {
            @Suppress("DEPRECATION")
            android.location.Geocoder(ctx).getFromLocation(loc.latitude, loc.longitude, 1)?.firstOrNull()?.let { it.locality ?: it.subAdminArea }
        }.getOrNull() ?: "Here"
        val p = WeatherPlace(name, loc.latitude, loc.longitude)
        prefs(ctx).edit().putString("here", p.json().toString()).apply()
        return p
    }

    fun report(ctx: Context, place: WeatherPlace): WeatherReport? =
        prefs(ctx).getString("r:${place.key}", null)?.let { runCatching { parse(JSONObject(it)) }.getOrNull() }

    /** Fetches fresh weather for a place unless it was fetched in the last `maxAgeMin` minutes. */
    fun refresh(ctx: Context, place: WeatherPlace, maxAgeMin: Int = 25): WeatherReport? {
        report(ctx, place)?.let { if (System.currentTimeMillis() - it.fetched < maxAgeMin * 60_000L) return it }
        return runCatching {
            val body = get("https://api.open-meteo.com/v1/forecast", mapOf(
                "latitude" to String.format(java.util.Locale.US, "%.2f", place.latitude),
                "longitude" to String.format(java.util.Locale.US, "%.2f", place.longitude),
                "current" to "temperature_2m,apparent_temperature,is_day,weather_code",
                "hourly" to "temperature_2m,precipitation_probability,weather_code,is_day",
                "daily" to "weather_code,temperature_2m_max,temperature_2m_min,precipitation_probability_max",
                "timezone" to "auto", "timeformat" to "unixtime", "forecast_days" to "7",
            ))
            val o = JSONObject(body).put("fetched", System.currentTimeMillis())
            val r = parse(o)
            prefs(ctx).edit().putString("r:${place.key}", o.toString()).apply()
            r
        }.getOrElse { report(ctx, place) }
    }

    private fun parse(o: JSONObject): WeatherReport {
        val cur = o.getJSONObject("current")
        val h = o.getJSONObject("hourly"); val d = o.getJSONObject("daily")
        val ht = h.getJSONArray("time")
        val hours = (0 until ht.length()).map { i ->
            WeatherHour(ht.getLong(i) * 1000, h.getJSONArray("temperature_2m").optDouble(i, 0.0),
                h.optJSONArray("precipitation_probability")?.optInt(i, 0) ?: 0,
                h.getJSONArray("weather_code").optInt(i, 3), h.getJSONArray("is_day").optInt(i, 1) == 1)
        }
        val dt = d.getJSONArray("time")
        val days = (0 until dt.length()).map { i ->
            WeatherDay(dt.getLong(i) * 1000, d.getJSONArray("weather_code").optInt(i, 3),
                d.getJSONArray("temperature_2m_max").optDouble(i, 0.0), d.getJSONArray("temperature_2m_min").optDouble(i, 0.0),
                d.optJSONArray("precipitation_probability_max")?.optInt(i, 0) ?: 0)
        }
        return WeatherReport(o.optLong("fetched"), cur.optDouble("temperature_2m"), cur.optDouble("apparent_temperature"),
            cur.optInt("is_day", 1) == 1, cur.optInt("weather_code", 3), hours, days)
    }

    fun search(query: String): List<WeatherPlace> = runCatching {
        val o = JSONObject(get("https://geocoding-api.open-meteo.com/v1/search", mapOf("name" to query, "count" to "12", "language" to "en", "format" to "json")))
        val a = o.optJSONArray("results") ?: return emptyList()
        (0 until a.length()).map { a.getJSONObject(it) }.map {
            WeatherPlace(it.optString("name"), it.optDouble("latitude"), it.optDouble("longitude"),
                listOf(it.optString("admin1"), it.optString("country")).filter { s -> s.isNotEmpty() }.joinToString(", "))
        }
    }.getOrElse { emptyList() }

    fun temp(c: Double, fahrenheit: Boolean) = "${Math.round(if (fahrenheit) c * 9 / 5 + 32 else c)}°"
}

// MARK: Calendar (the phone's calendars)

data class CalEvent(val title: String, val begin: Long, val end: Long, val allDay: Boolean, val color: Int)
data class PhoneCalendar(val id: String, val name: String, val account: String, val color: Int)

object CalendarSource {
    fun allowed(ctx: Context) = ContextCompat.checkSelfPermission(ctx, Manifest.permission.READ_CALENDAR) == PackageManager.PERMISSION_GRANTED

    fun calendars(ctx: Context): List<PhoneCalendar> {
        if (!allowed(ctx)) return emptyList()
        val out = mutableListOf<PhoneCalendar>()
        ctx.contentResolver.query(CalendarContract.Calendars.CONTENT_URI,
            arrayOf(CalendarContract.Calendars._ID, CalendarContract.Calendars.CALENDAR_DISPLAY_NAME,
                CalendarContract.Calendars.ACCOUNT_NAME, CalendarContract.Calendars.CALENDAR_COLOR), null, null, null)?.use { c ->
            while (c.moveToNext()) out.add(PhoneCalendar(c.getLong(0).toString(), c.getString(1) ?: "Calendar", c.getString(2) ?: "", c.getInt(3)))
        }
        return out
    }

    /** Events overlapping [from, to), soonest first. `ids` empty = every calendar. */
    fun events(ctx: Context, from: Long, to: Long, ids: List<String>, allDay: Boolean = true): List<CalEvent> {
        if (!allowed(ctx)) return emptyList()
        val uri = CalendarContract.Instances.CONTENT_URI.buildUpon().also {
            android.content.ContentUris.appendId(it, from); android.content.ContentUris.appendId(it, to)
        }.build()
        val out = mutableListOf<CalEvent>()
        runCatching {
            ctx.contentResolver.query(uri, arrayOf(CalendarContract.Instances.TITLE, CalendarContract.Instances.BEGIN,
                CalendarContract.Instances.END, CalendarContract.Instances.ALL_DAY, CalendarContract.Instances.DISPLAY_COLOR,
                CalendarContract.Instances.CALENDAR_ID), null, null, "${CalendarContract.Instances.BEGIN} ASC")?.use { c ->
                while (c.moveToNext()) {
                    if (ids.isNotEmpty() && c.getLong(5).toString() !in ids) continue
                    val isAllDay = c.getInt(3) == 1
                    if (isAllDay && !allDay) continue
                    var b = c.getLong(1); var e = c.getLong(2)
                    if (isAllDay) {
                        // All-day events are stored in UTC midnights: move them to local days.
                        val off = java.util.TimeZone.getDefault().getOffset(b)
                        b -= off; e -= java.util.TimeZone.getDefault().getOffset(e)
                    }
                    out.add(CalEvent(c.getString(0) ?: "Event", b, e, isAllDay, c.getInt(4)))
                }
            }
        }
        return out
    }
}

// MARK: Steps (Health Connect)

object StepsStore {
    val permissions = setOf(HealthPermission.getReadPermission(StepsRecord::class))
    /** Lets widgets update while the app is closed. */
    const val BACKGROUND = "android.permission.health.READ_HEALTH_DATA_IN_BACKGROUND"

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("steps", Context.MODE_PRIVATE)

    fun available(ctx: Context) = HealthConnectClient.getSdkStatus(ctx) == HealthConnectClient.SDK_AVAILABLE

    suspend fun allowed(ctx: Context): Boolean = available(ctx) &&
        runCatching { HealthConnectClient.getOrCreate(ctx).permissionController.getGrantedPermissions().containsAll(permissions) }.getOrDefault(false)

    data class Reading(val steps: Int, val at: Long, val week: List<Int>)

    /** Last reading; today's count is 0 after midnight until the next read. */
    fun reading(ctx: Context): Reading {
        val p = prefs(ctx)
        val at = p.getLong("at", 0)
        val week = p.getString("week", "")!!.split(',').mapNotNull { it.toIntOrNull() }
        val days = ((CountdownStart.today() - CountdownStart.dayOf(at)) / 86_400_000).toInt()
        val steps = if (days == 0) p.getInt("steps", 0) else 0
        // Shift the stored week by the days that passed.
        val shifted = if (week.size == 7 && days in 1..6) week.drop(days) + List(days) { 0 } else if (days >= 7) List(7) { 0 } else week
        return Reading(steps, at, shifted.ifEmpty { List(7) { 0 } }.let { if (it.size == 7) it.dropLast(1) + steps else it })
    }

    /** Reads today and the last 7 days from Health Connect. Never goes down within a day. */
    suspend fun refresh(ctx: Context): Reading {
        if (!allowed(ctx)) return reading(ctx)
        return runCatching {
            val client = HealthConnectClient.getOrCreate(ctx)
            val zone = ZoneId.systemDefault()
            val start = LocalDate.now(zone).atStartOfDay()
            val today = client.aggregate(AggregateRequest(setOf(StepsRecord.COUNT_TOTAL),
                TimeRangeFilter.between(start, LocalDateTime.now(zone))))[StepsRecord.COUNT_TOTAL]?.toInt() ?: 0
            val groups = client.aggregateGroupByPeriod(AggregateGroupByPeriodRequest(setOf(StepsRecord.COUNT_TOTAL),
                TimeRangeFilter.between(start.minusDays(6), start.plusDays(1)), Period.ofDays(1)))
            val week = (0..6).map { i ->
                val day = start.minusDays((6 - i).toLong())
                groups.firstOrNull { it.startTime == day }?.result?.get(StepsRecord.COUNT_TOTAL)?.toInt() ?: 0
            }.toMutableList()
            val old = reading(ctx)
            val best = maxOf(today, if (CountdownStart.dayOf(old.at) == CountdownStart.today()) old.steps else 0)
            week[6] = best
            prefs(ctx).edit().putInt("steps", best).putLong("at", System.currentTimeMillis()).putString("week", week.joinToString(",")).apply()
            Reading(best, System.currentTimeMillis(), week)
        }.getOrElse { reading(ctx) }
    }

    // Tap once to show the refresh button for a few seconds.
    fun reveal(ctx: Context, setupKey: String) = prefs(ctx).edit().putLong("reveal.$setupKey", System.currentTimeMillis() + 4000).apply()
    fun hide(ctx: Context, setupKey: String) = prefs(ctx).edit().remove("reveal.$setupKey").apply()
    fun isRevealed(ctx: Context, setupKey: String) = prefs(ctx).getLong("reveal.$setupKey", 0) > System.currentTimeMillis()
}

object CountdownStart {
    fun dayOf(ms: Long): Long = Calendar.getInstance().apply {
        timeInMillis = ms; set(Calendar.HOUR_OF_DAY, 0); set(Calendar.MINUTE, 0); set(Calendar.SECOND, 0); set(Calendar.MILLISECOND, 0)
    }.timeInMillis
    fun today() = dayOf(System.currentTimeMillis())
}
