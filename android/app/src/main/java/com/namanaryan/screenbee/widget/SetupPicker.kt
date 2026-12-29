package com.namanaryan.screenbee.widget

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.unit.dp
import androidx.lifecycle.lifecycleScope
import com.namanaryan.screenbee.MainActivity
import com.namanaryan.screenbee.shop.Entitlements
import com.namanaryan.screenbee.shop.Gate
import com.namanaryan.screenbee.core.Library
import com.namanaryan.screenbee.core.Setup
import com.namanaryan.screenbee.core.WidgetLinks
import com.namanaryan.screenbee.plugins.Family
import com.namanaryan.screenbee.plugins.Plugins
import com.namanaryan.screenbee.ui.Body
import com.namanaryan.screenbee.ui.HandText
import com.namanaryan.screenbee.ui.ScreenBeeTheme
import com.namanaryan.screenbee.ui.SketchButton
import com.namanaryan.screenbee.ui.WidgetPicture
import com.namanaryan.screenbee.ui.colors
import com.namanaryan.screenbee.ui.sketch
import kotlinx.coroutines.launch

/** Shown when a widget is added (and from its settings later): pick which setup it shows. */
class SetupPickerActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        val widgetId = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID)
        setResult(Activity.RESULT_CANCELED, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId))
        val provider = AppWidgetManager.getInstance(this).getAppWidgetInfo(widgetId)?.provider?.className
        val kind = provider?.let { ScreenBeeWidget.kindOf(it) }
        if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID || kind == null) { finish(); return }
        val library = Library(applicationContext)
        Entitlements.load(applicationContext)
        val info = Plugins.info(kind)!!

        fun pick(s: Setup) {
            WidgetLinks.set(this, widgetId, s.id)
            lifecycleScope.launch {
                Refresh.kind(applicationContext, kind)
                Refresh.schedule(applicationContext)
                setResult(Activity.RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId))
                finish()
            }
        }

        setContent {
            ScreenBeeTheme {
                val cs = colors
                val mine = library.setups.filter { it.kind == kind }
                val current = WidgetLinks.get(this, widgetId)
                Column(Modifier.fillMaxSize().background(cs.canvas).safeDrawingPadding().padding(18.dp)) {
                    HandText("Which ${info.title}?", 26)
                    Body(if (mine.isEmpty()) "You haven't made a ${info.title} yet. Start with one and change it in ScreenBee."
                        else "Pick the setup this widget shows. You can change it later from the widget's settings.")
                    Spacer(Modifier.height(14.dp))
                    LazyColumn(Modifier.weight(1f), verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        items(mine, key = { it.id }) { s ->
                            Row(Modifier.fillMaxWidth().sketch(18.dp, if (s.id == current) cs.honey.copy(alpha = 0.3f) else cs.surface, cs.ink, seed = s.id.hashCode())
                                .clip(RoundedCornerShape(18.dp)).clickable { pick(s) }.padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
                                WidgetPicture(s, Family.SMALL, 70.dp)
                                Spacer(Modifier.width(14.dp))
                                HandText(s.name.ifBlank { info.title }, 18)
                            }
                        }
                    }
                    Spacer(Modifier.height(12.dp))
                    SketchButton(if (mine.isEmpty()) "Make one" else "Make a new one", primary = mine.isEmpty(), modifier = Modifier.fillMaxWidth()) {
                        // Past the free limit, or a Pro widget type: the app shows the Pro sheet instead.
                        val why = when {
                            Gate.kindLocked(kind, Entitlements.unlimited) -> "steps"
                            !Gate.canAddSetup(library.setups.size, Entitlements.unlimited) -> "limit"
                            else -> null
                        }
                        if (why != null) {
                            startActivity(MainActivity.open(applicationContext, null, null).putExtra(MainActivity.EXTRA_PRO, why))
                            return@SketchButton
                        }
                        val s = Plugins.sample(applicationContext, kind).let { it.copy(name = if (mine.isEmpty()) it.name else "${info.title} ${mine.size + 1}") }
                        library.save(s)
                        pick(s)
                        startActivity(MainActivity.open(applicationContext, s.id, kind))
                    }
                }
            }
        }
    }
}

/** A widget placed from the app (⋮ › Add to home screen) shows the setup it was placed from. */
class PinnedReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val id = intent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, -1)
        val setup = intent.getStringExtra("setup") ?: return
        if (id < 0) return
        WidgetLinks.set(context, id, setup)
        Refresh.all(context)
    }
}

/** Health Connect asks apps to explain how they use the data. */
class PrivacyActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        setContent {
            ScreenBeeTheme {
                Column(Modifier.fillMaxSize().background(colors.canvas).safeDrawingPadding().padding(24.dp)) {
                    HandText("Your steps", 26)
                    Spacer(Modifier.height(10.dp))
                    Body("ScreenBee reads today's and this week's step count from Health Connect to show them in the Steps widget. " +
                        "It never writes to Health Connect, and your steps never leave this phone.", color = colors.ink, size = 16)
                    Spacer(Modifier.height(20.dp))
                    SketchButton("OK") { finish() }
                }
            }
        }
    }
}
