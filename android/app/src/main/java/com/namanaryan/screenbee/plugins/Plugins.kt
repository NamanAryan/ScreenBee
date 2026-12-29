package com.namanaryan.screenbee.plugins

import android.content.Context
import com.namanaryan.screenbee.core.Dates
import com.namanaryan.screenbee.core.Finish
import com.namanaryan.screenbee.core.FontFace
import com.namanaryan.screenbee.core.PhotoStore
import com.namanaryan.screenbee.core.Setup
import com.namanaryan.screenbee.core.SetupStyle
import com.namanaryan.screenbee.core.Theme
import org.json.JSONArray
import org.json.JSONObject

/** Widget sizes, in dp (the iPhone point sizes, which match common launcher cells well). */
enum class Family(val label: String, val w: Float, val h: Float) {
    SMALL("Small", 170f, 170f), MEDIUM("Medium", 364f, 170f), LARGE("Large", 364f, 382f);

    companion object {
        /** The closest family for a widget's size on the home screen. */
        fun of(wDp: Float, hDp: Float): Family = when {
            wDp < 250 -> SMALL
            hDp < 260 -> MEDIUM
            else -> LARGE
        }
    }
}

data class PluginInfo(
    val kind: String,
    val title: String,
    val blurb: String,
    val detail: String,
    val families: List<Family> = Family.entries,
    val defaultTheme: Theme = Theme.PAPER,
    val photoBackground: Boolean = true,
    /** Ticks every minute (Clock). */
    val ticks: Boolean = false,
)

object Plugins {
    val all = listOf(
        PluginInfo("countdown", "Countdown", "Days until, or since", "See how many days until a date,\nor how long it’s been since.", defaultTheme = Theme.HONEY),
        PluginInfo("quote", "Quote", "A line for your day", "A favourite line or note,\nrotating through your day.", defaultTheme = Theme.SAGE),
        PluginInfo("photos", "Photos", "An album on rotation", "Photos you pick, shuffled on a timer.\nKept on this phone only.", photoBackground = false),
        PluginInfo("calendar", "Calendar", "Your month at a glance", "This month with today marked,\nand what’s coming up next.", photoBackground = false),
        PluginInfo("clock", "Clock", "The time, here and there", "Five clock faces, with the date,\nyour next event and other cities.", ticks = true),
        PluginInfo("weather", "Weather", "Umbrella or sunglasses?", "The weather now, the next hours\nand the days ahead.", defaultTheme = Theme.SKY),
        PluginInfo("steps", "Steps", "Your steps today", "A ring that fills as you walk\ntowards your daily goal.", families = listOf(Family.SMALL, Family.MEDIUM), defaultTheme = Theme.MINT),
    )

    fun info(kind: String) = all.firstOrNull { it.kind == kind }

    private fun style(theme: Theme) = SetupStyle(theme = theme, finish = Finish.SKETCH, typeface = FontFace.HAND)

    fun newSetup(kind: String): Setup {
        val i = info(kind) ?: all[0]
        val config = when (kind) {
            "countdown" -> CountdownConfig().json()
            "quote" -> QuoteConfig().json()
            "photos" -> PhotoConfig().json()
            "clock" -> ClockConfig().json()
            "weather" -> WeatherConfig(spot = WeatherSpot(here = true)).json()
            "calendar" -> CalendarConfig().json()
            "steps" -> StepsConfig().json()
            else -> JSONObject()
        }
        return Setup(kind = kind, name = i.title, style = style(i.defaultTheme), config = config)
    }

    /** Filled-in examples for the gallery. */
    fun sample(ctx: Context, kind: String): Setup {
        val s = newSetup(kind)
        return when (kind) {
            "countdown" -> s.copy(name = "Goa trip", config = CountdownConfig(title = "Goa trip", emoji = "✈️",
                date = Dates.fromMillis(CountdownConfig.startOfToday() + 12L * 86_400_000)).json())
            "quote" -> s.copy(name = "Morning notes")
            "photos" -> s.copy(name = "In bloom", config = PhotoConfig(photos = listOf(PhotoStore.sample(ctx)), showName = true).json())
            "weather" -> s.copy(name = "Your city", config = WeatherConfig(spot = WeatherSpot(here = true)).json())
            "steps" -> s.copy(config = StepsConfig(sample = 6_240).json())
            else -> s
        }
    }
}

/** Typed settings of a setup. */
fun Setup.countdown() = CountdownConfig.from(config)
fun Setup.quote() = QuoteConfig.from(config)
fun Setup.photos() = PhotoConfig.from(config)
fun Setup.clock() = ClockConfig.from(config)
fun Setup.weather() = WeatherConfig.from(config)
fun Setup.calendar() = CalendarConfig.from(config)
fun Setup.steps() = StepsConfig.from(config)

/** Photo files a setup uses (for cleaning up). */
fun Setup.photoFiles(): List<String> = listOfNotNull(style.photo) +
    (config.optJSONArray("photos") ?: JSONArray()).let { a -> (0 until a.length()).map { a.optString(it) } }

