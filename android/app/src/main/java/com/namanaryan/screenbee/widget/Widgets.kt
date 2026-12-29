package com.namanaryan.screenbee.widget

import android.app.AlarmManager
import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.compose.ui.unit.DpSize
import androidx.glance.GlanceId
import androidx.glance.GlanceModifier
import androidx.glance.Image
import androidx.glance.ImageProvider
import androidx.glance.LocalSize
import androidx.glance.currentState
import androidx.glance.appwidget.state.updateAppWidgetState
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.intPreferencesKey
import androidx.glance.action.ActionParameters
import androidx.glance.action.actionParametersOf
import androidx.glance.action.clickable
import androidx.glance.appwidget.GlanceAppWidget
import androidx.glance.appwidget.GlanceAppWidgetManager
import androidx.glance.appwidget.GlanceAppWidgetReceiver
import androidx.glance.appwidget.SizeMode
import androidx.glance.appwidget.action.ActionCallback
import androidx.glance.appwidget.action.actionRunCallback
import androidx.glance.appwidget.action.actionStartActivity
import androidx.glance.appwidget.provideContent
import androidx.glance.layout.ContentScale
import androidx.glance.layout.fillMaxSize
import androidx.work.CoroutineWorker
import androidx.work.ExistingPeriodicWorkPolicy
import androidx.work.ExistingWorkPolicy
import androidx.work.OneTimeWorkRequestBuilder
import androidx.work.PeriodicWorkRequestBuilder
import androidx.work.WorkManager
import androidx.work.WorkerParameters
import androidx.work.workDataOf
import com.namanaryan.screenbee.MainActivity
import com.namanaryan.screenbee.core.Palette
import com.namanaryan.screenbee.core.SetupStore
import com.namanaryan.screenbee.core.StepsStore
import com.namanaryan.screenbee.core.WeatherStore
import com.namanaryan.screenbee.core.WidgetLinks
import com.namanaryan.screenbee.plugins.Family
import com.namanaryan.screenbee.plugins.Plugins
import com.namanaryan.screenbee.plugins.RenderContext
import com.namanaryan.screenbee.plugins.Renderer
import com.namanaryan.screenbee.plugins.Rotation
import com.namanaryan.screenbee.plugins.clock
import com.namanaryan.screenbee.plugins.photos
import com.namanaryan.screenbee.plugins.quote
import com.namanaryan.screenbee.plugins.weather
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import java.util.concurrent.TimeUnit

/** One home-screen widget type. Every widget is drawn as a picture by the same renderer as the app's previews. */
abstract class ScreenBeeWidget(val kind: String) : GlanceAppWidget() {
    override val sizeMode = SizeMode.Exact

    override suspend fun provideGlance(context: Context, id: GlanceId) {
        val widgetId = GlanceAppWidgetManager(context).getAppWidgetId(id)
        provideContent {
            val size: DpSize = LocalSize.current
            // Read so a bump (see Refresh.redraw) recomposes a widget whose session is still running.
            @Suppress("UNUSED_VARIABLE") val rev = currentState<Preferences>()[Rev]
            val setup = WidgetLinks.resolve(context, widgetId, kind)
            val cw = size.width.value.coerceAtLeast(40f); val ch = size.height.value.coerceAtLeast(40f)
            val family = Family.of(cw, ch).let { f -> if (Plugins.info(kind)?.families?.contains(f) == false) Family.MEDIUM else f }
            // Keep the iPhone shapes (square small, wide medium, tall large): fit that shape inside the cell
            // instead of stretching the picture to whatever shape the launcher's cells have.
            val fit = minOf(cw / family.w, ch / family.h)
            val w = family.w * fit; val h = family.h * fit
            val scale = context.resources.displayMetrics.density
            val rc = RenderContext(night = Palette.isDark(context), revealed = setup != null && StepsStore.isRevealed(context, "$widgetId"),
                taps = Taps.count(context, widgetId))
            val bmp = if (setup == null) {
                Renderer.placeholder(context, kind, "Make a ${Plugins.info(kind)?.title ?: "widget"} in ScreenBee", w, h, scale, rc.night)
            } else Renderer.render(context, setup, family, w, h, scale, rc)

            val tap = when {
                setup == null -> actionStartActivity(MainActivity.open(context, null, kind))
                kind == "steps" -> actionRunCallback<StepsTap>(actionParametersOf(WidgetKey to widgetId))
                isManual(setup) -> actionRunCallback<NextItemTap>(actionParametersOf(WidgetKey to widgetId))
                else -> actionStartActivity(MainActivity.open(context, setup.id, kind))
            }
            Image(ImageProvider(bmp), contentDescription = setup?.name ?: "ScreenBee",
                modifier = GlanceModifier.fillMaxSize().clickable(tap), contentScale = ContentScale.Fit)
        }
    }

    private fun isManual(s: com.namanaryan.screenbee.core.Setup) = when (s.kind) {
        "quote" -> s.quote().rotation.mode == Rotation.Mode.MANUAL
        "photos" -> s.photos().rotation.mode == Rotation.Mode.MANUAL
        else -> false
    }

    companion object {
        val WidgetKey = ActionParameters.Key<Int>("widgetId")
        val Rev = intPreferencesKey("rev")
        fun of(kind: String): ScreenBeeWidget? = when (kind) {
            "countdown" -> CountdownWidget(); "quote" -> QuoteWidget(); "photos" -> PhotosWidget(); "calendar" -> CalendarWidget()
            "clock" -> ClockWidget(); "weather" -> WeatherWidget(); "steps" -> StepsWidget(); else -> null
        }
        fun receiver(kind: String): Class<out GlanceAppWidgetReceiver>? = when (kind) {
            "countdown" -> CountdownReceiver::class.java; "quote" -> QuoteReceiver::class.java; "photos" -> PhotosReceiver::class.java
            "calendar" -> CalendarReceiver::class.java; "clock" -> ClockReceiver::class.java; "weather" -> WeatherReceiver::class.java
            "steps" -> StepsReceiver::class.java; else -> null
        }
        fun kindOf(provider: String): String? = Plugins.all.map { it.kind }.firstOrNull { receiver(it)?.name == provider }
    }
}

class CountdownWidget : ScreenBeeWidget("countdown")
class QuoteWidget : ScreenBeeWidget("quote")
class PhotosWidget : ScreenBeeWidget("photos")
class CalendarWidget : ScreenBeeWidget("calendar")
class ClockWidget : ScreenBeeWidget("clock")
class WeatherWidget : ScreenBeeWidget("weather")
class StepsWidget : ScreenBeeWidget("steps")

abstract class ScreenBeeReceiver(val kind: String) : GlanceAppWidgetReceiver() {
    override val glanceAppWidget: GlanceAppWidget get() = ScreenBeeWidget.of(kind)!!
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray) {
        super.onUpdate(context, appWidgetManager, appWidgetIds)
        Refresh.schedule(context)
    }
    override fun onDeleted(context: Context, appWidgetIds: IntArray) {
        super.onDeleted(context, appWidgetIds)
        appWidgetIds.forEach { WidgetLinks.remove(context, it) }
    }
}

class CountdownReceiver : ScreenBeeReceiver("countdown")
class QuoteReceiver : ScreenBeeReceiver("quote")
class PhotosReceiver : ScreenBeeReceiver("photos")
class CalendarReceiver : ScreenBeeReceiver("calendar")
class ClockReceiver : ScreenBeeReceiver("clock")
class WeatherReceiver : ScreenBeeReceiver("weather")
class StepsReceiver : ScreenBeeReceiver("steps")

/** Taps on a "Only when I tap" rotation. */
object Taps {
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("taps", Context.MODE_PRIVATE)
    fun count(ctx: Context, widgetId: Int) = prefs(ctx).getInt("t$widgetId", 0)
    fun add(ctx: Context, widgetId: Int) = prefs(ctx).edit().putInt("t$widgetId", count(ctx, widgetId) + 1).apply()
}

class NextItemTap : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        val id = parameters[ScreenBeeWidget.WidgetKey] ?: return
        Taps.add(context, id)
        Refresh.widget(context, glanceId, id)
    }
}

/** Steps: one tap shows ↻ for a few seconds; a tap while it shows reads Health Connect again. */
class StepsTap : ActionCallback {
    override suspend fun onAction(context: Context, glanceId: GlanceId, parameters: ActionParameters) {
        val id = parameters[ScreenBeeWidget.WidgetKey] ?: return
        val key = "$id"
        if (StepsStore.isRevealed(context, key)) {
            StepsStore.refresh(context)
            StepsStore.hide(context, key)
            Refresh.kind(context, "steps")
        } else {
            StepsStore.reveal(context, key)
            Refresh.widget(context, glanceId, id)
            delay(4100)
            if (!StepsStore.isRevealed(context, key)) Refresh.widget(context, glanceId, id)
        }
    }
}

/**
 * Keeps widgets current: Clock every minute, Countdown and Calendar after midnight, Quote and Photos when
 * they rotate, Weather every 30 minutes and Steps every 15. One alarm at the next due time; a 15-minute job
 * as a safety net (it also survives restarts).
 */
object Refresh {
    private val scope = CoroutineScope(Dispatchers.Default)

    fun all(ctx: Context) {
        scope.launch {
            for (k in Plugins.all) kindNow(ctx, k.kind)
        }
        schedule(ctx)
    }

    suspend fun kind(ctx: Context, kind: String) = kindNow(ctx, kind)

    private suspend fun kindNow(ctx: Context, kind: String) {
        runCatching { ScreenBeeWidget.of(kind)?.let { w -> GlanceAppWidgetManager(ctx).getGlanceIds(w.javaClass).forEach { redraw(ctx, w, it) } } }
    }

    suspend fun widget(ctx: Context, glanceId: GlanceId, widgetId: Int) {
        val kind = AppWidgetManager.getInstance(ctx).getAppWidgetInfo(widgetId)?.provider?.className?.let { ScreenBeeWidget.kindOf(it) } ?: return
        runCatching { ScreenBeeWidget.of(kind)?.let { redraw(ctx, it, glanceId) } }
    }

    /** Bumps the widget's state, then updates it, so it redraws even mid-session. */
    private suspend fun redraw(ctx: Context, w: ScreenBeeWidget, id: GlanceId) {
        updateAppWidgetState(ctx, id) { it[ScreenBeeWidget.Rev] = (it[ScreenBeeWidget.Rev] ?: 0) + 1 }
        w.update(ctx, id)
    }

    fun placed(ctx: Context, kind: String): Boolean {
        val r = ScreenBeeWidget.receiver(kind) ?: return false
        return AppWidgetManager.getInstance(ctx).getAppWidgetIds(android.content.ComponentName(ctx, r)).isNotEmpty()
    }

    private fun prefs(ctx: Context) = ctx.getSharedPreferences("refresh", Context.MODE_PRIVATE)

    /** When each kind next needs drawing. */
    private fun nextDue(ctx: Context, kind: String, now: Long): Long {
        val minute = 60_000L
        fun midnight() = java.util.Calendar.getInstance().apply {
            timeInMillis = now; add(java.util.Calendar.DAY_OF_YEAR, 1)
            set(java.util.Calendar.HOUR_OF_DAY, 0); set(java.util.Calendar.MINUTE, 0); set(java.util.Calendar.SECOND, 1); set(java.util.Calendar.MILLISECOND, 0)
        }.timeInMillis
        val setups = SetupStore.load(ctx).filter { it.kind == kind }
        return when (kind) {
            "clock" -> (now / minute + 1) * minute
            "countdown" -> midnight()
            "calendar" -> minOf(midnight(), now + 30 * minute)
            "weather" -> now + 30 * minute
            "steps" -> now + 15 * minute
            "quote" -> setups.minOfOrNull { s ->
                val q = s.quote()
                val n = if (q.source == com.namanaryan.screenbee.plugins.QuoteConfig.Source.RANDOM) 14 else q.nonEmpty.size
                val rot = if (q.source == com.namanaryan.screenbee.plugins.QuoteConfig.Source.RANDOM) Rotation(minutes = q.every.minutes) else q.rotation
                rot.pick(n, now, s.id.hashCode().toLong()).second
            } ?: midnight()
            "photos" -> setups.minOfOrNull { s -> s.photos().let { it.rotation.pick(it.photos.size, now, s.id.hashCode().toLong()).second } } ?: midnight()
            else -> midnight()
        }.coerceAtLeast(now + 15_000)
    }

    /** Draws what's due, fetches weather and steps when they're due, then sets the next alarm. */
    suspend fun tick(ctx: Context) {
        val now = System.currentTimeMillis()
        val p = prefs(ctx)
        for (k in Plugins.all.map { it.kind }) {
            if (!placed(ctx, k)) continue
            val due = p.getLong("due.$k", 0)
            if (due > now + 5_000) continue
            when (k) {
                "weather" -> refreshWeather(ctx)
                "steps" -> StepsStore.refresh(ctx)
                "clock" -> if (SetupStore.load(ctx).any { it.kind == "clock" && it.clock().showWeather }) refreshWeather(ctx)
            }
            kindNow(ctx, k)
            p.edit().putLong("due.$k", nextDue(ctx, k, now)).apply()
        }
        schedule(ctx)
    }

    fun refreshWeather(ctx: Context) {
        val setups = SetupStore.load(ctx)
        val spots = setups.filter { it.kind == "weather" }.map { it.weather().spot } +
            setups.filter { it.kind == "clock" && it.clock().showWeather }.map { it.clock().weather }
        spots.mapNotNull { WeatherStore.resolve(ctx, it) }.distinctBy { it.key }.forEach { WeatherStore.refresh(ctx, it) }
    }

    /** Sets the alarm for the soonest due widget, and the safety-net job. */
    fun schedule(ctx: Context) {
        val now = System.currentTimeMillis()
        val p = prefs(ctx)
        val placedKinds = Plugins.all.map { it.kind }.filter { placed(ctx, it) }
        // A newly placed kind is due now, so its first weather or steps arrive straight away.
        if (placedKinds.any { !p.contains("due.$it") }) {
            placedKinds.filter { !p.contains("due.$it") }.forEach { p.edit().putLong("due.$it", 0).apply() }
            WorkManager.getInstance(ctx).enqueueUniqueWork("tick", ExistingWorkPolicy.KEEP, OneTimeWorkRequestBuilder<TickWorker>().build())
        }
        val dues = placedKinds.map { k -> p.getLong("due.$k", 0).coerceAtLeast(now + 15_000) }
        WorkManager.getInstance(ctx).enqueueUniquePeriodicWork("safety", ExistingPeriodicWorkPolicy.KEEP,
            PeriodicWorkRequestBuilder<TickWorker>(15, TimeUnit.MINUTES).build())
        val am = ctx.getSystemService(AlarmManager::class.java) ?: return
        val pi = PendingIntent.getBroadcast(ctx, 1, Intent(ctx, TickReceiver::class.java), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
        val at = dues.minOrNull() ?: run { am.cancel(pi); return }
        // Not a wake-up alarm: it waits while the screen is off, and nobody sees widgets then anyway.
        if (Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()) am.setExact(AlarmManager.RTC, at, pi)
        else am.setWindow(AlarmManager.RTC, at, 60_000, pi)
    }
}

class TickReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // Network and Health reads can take a moment: hand them to a worker.
        WorkManager.getInstance(context).enqueueUniqueWork("tick", ExistingWorkPolicy.REPLACE,
            OneTimeWorkRequestBuilder<TickWorker>().setInputData(workDataOf("from" to "alarm")).build())
    }
}

class TickWorker(ctx: Context, params: WorkerParameters) : CoroutineWorker(ctx, params) {
    override suspend fun doWork(): Result {
        Refresh.tick(applicationContext)
        return Result.success()
    }
}

/** Restarts the schedule after the phone restarts, the time changes or the app updates. */
class SystemReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        context.getSharedPreferences("refresh", Context.MODE_PRIVATE).edit().clear().apply()
        Refresh.all(context)
    }
}
