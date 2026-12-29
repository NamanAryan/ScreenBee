package com.namanaryan.screenbee.ui

import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Favorite
import androidx.compose.material.icons.filled.GridView
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.Settings
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.namanaryan.screenbee.R
import com.namanaryan.screenbee.core.Library
import com.namanaryan.screenbee.core.Setup
import com.namanaryan.screenbee.plugins.Family
import com.namanaryan.screenbee.plugins.Plugins
import com.namanaryan.screenbee.shop.Entitlements
import com.namanaryan.screenbee.shop.Gate
import com.namanaryan.screenbee.widget.ScreenBeeWidget
import org.json.JSONObject

enum class Tab(val label: String, val icon: ImageVector) {
    GALLERY("Gallery", Icons.Filled.GridView), WIDGETS("My Widgets", Icons.Filled.Favorite), SETTINGS("Settings", Icons.Filled.Settings)
}

/** What the app shows: a tab, or an editor on top of it. */
class AppState {
    var tab by mutableStateOf(Tab.GALLERY)
    /** The setup being edited, and whether it's new (from the gallery). */
    var editing by mutableStateOf<Pair<Setup, Boolean>?>(null)
}

@Composable
fun App(library: Library, state: AppState) {
    val cs = colors
    Box(Modifier.fillMaxSize().background(cs.canvas)) {
        val e = state.editing
        if (e != null) {
            BackHandler { state.editing = null }
            EditorScreen(library, e.first, e.second, backTitle = if (e.second) "Gallery" else "My Widgets",
                onDone = { saved -> state.editing = null; if (saved && e.second) state.tab = Tab.WIDGETS }, onBack = { state.editing = null })
        } else {
            Column(Modifier.fillMaxSize().statusBarsPadding()) {
                Box(Modifier.weight(1f)) {
                    when (state.tab) {
                        Tab.GALLERY -> GalleryScreen { kind -> if (canStartNew(library, kind)) state.editing = Plugins.newSetup(kind) to true }
                        Tab.WIDGETS -> MyWidgetsScreen(library, onOpen = { state.editing = it to false }, onGallery = { state.tab = Tab.GALLERY })
                        Tab.SETTINGS -> SettingsScreen(library)
                    }
                }
                TabBar(state.tab) { state.tab = it }
            }
        }
        ShopOverlays()
    }
}

/** Whether a new setup of this kind can be made; if not, opens the Pro sheet. */
fun canStartNew(library: Library, kind: String): Boolean = when {
    Gate.kindLocked(kind, Entitlements.unlimited) -> { askForPro("steps"); false }
    !Gate.canAddSetup(library.setups.size, Entitlements.unlimited) -> { askForPro("limit"); false }
    else -> true
}

@Composable
private fun TabBar(tab: Tab, onSelect: (Tab) -> Unit) {
    val cs = colors
    Row(
        Modifier.navigationBarsPadding().padding(horizontal = 20.dp, vertical = 10.dp).fillMaxWidth()
            .sketch(26.dp, cs.surface, cs.ink).padding(5.dp),
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        Tab.entries.forEach { t ->
            val on = t == tab
            Column(
                Modifier.weight(1f).then(if (on) Modifier.sketch(20.dp, cs.honey, cs.ink, seed = 11) else Modifier)
                    .clip(RoundedCornerShape(20.dp)).clickable { onSelect(t) }.padding(vertical = 7.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Icon(t.icon, null, tint = if (on) cs.onHoney else cs.ink2, modifier = Modifier.size(22.dp))
                HandText(t.label, 13, if (on) cs.onHoney else cs.ink2)
            }
        }
    }
}

// MARK: Gallery

@Composable
fun GalleryScreen(onPick: (String) -> Unit) {
    val ctx = LocalContext.current
    val samples = remember { Plugins.all.map { it to Plugins.sample(ctx, it.kind) } }
    LazyVerticalGrid(GridCells.Adaptive(160.dp), contentPadding = PaddingValues(18.dp),
        horizontalArrangement = Arrangement.spacedBy(16.dp), verticalArrangement = Arrangement.spacedBy(20.dp)) {
        item(span = { androidx.compose.foundation.lazy.grid.GridItemSpan(maxLineSpan) }) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Image(painterResource(R.drawable.bee), null, Modifier.size(44.dp))
                Spacer(Modifier.width(8.dp))
                Column {
                    HandText("ScreenBee", 26)
                    Body("Pick a widget to make your own.", size = 13)
                }
            }
        }
        items(samples) { (info, sample) ->
            Column(Modifier.clickable { onPick(info.kind) }) {
                Box {
                    WidgetPicture(sample, Family.SMALL, 160.dp)
                    if (Gate.kindLocked(info.kind, Entitlements.unlimited)) LockBadge()
                }
                Spacer(Modifier.height(10.dp))
                HandText(info.title, 19)
                Body(info.blurb, size = 13)
            }
        }
    }
}

// MARK: My Widgets

@Composable
fun MyWidgetsScreen(library: Library, onOpen: (Setup) -> Unit, onGallery: () -> Unit) {
    val cs = colors
    val ctx = LocalContext.current
    var confirm by remember { mutableStateOf<Setup?>(null) }
    if (library.setups.isEmpty()) {
        Column(Modifier.fillMaxSize().padding(32.dp), horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.Center) {
            Image(painterResource(R.drawable.bee), null, Modifier.size(110.dp))
            Spacer(Modifier.height(12.dp))
            HandText("No widgets yet", 24)
            Body("Make one in the gallery, then add it to your home screen.", align = TextAlign.Center)
            Spacer(Modifier.height(16.dp))
            SketchButton("Open the gallery", onClick = onGallery)
        }
        return
    }
    LazyColumn(contentPadding = PaddingValues(18.dp), verticalArrangement = Arrangement.spacedBy(14.dp)) {
        item { HandText("My Widgets", 28) }
        items(library.setups.toList(), key = { it.id }) { s ->
            val info = Plugins.info(s.kind)
            var menu by remember { mutableStateOf(false) }
            Row(Modifier.fillMaxWidth().sketch(18.dp, cs.surface, cs.ink, seed = s.id.hashCode()).clip(RoundedCornerShape(18.dp))
                .clickable { onOpen(s) }.padding(10.dp), verticalAlignment = Alignment.CenterVertically) {
                WidgetPicture(s, Family.SMALL, 74.dp)
                Spacer(Modifier.width(14.dp))
                Column(Modifier.weight(1f)) {
                    HandText(s.name.ifBlank { info?.title ?: s.kind }, 18)
                    Body(info?.title ?: "Needs a newer ScreenBee", size = 13)
                }
                Box {
                    IconButton({ menu = true }) { Icon(Icons.Filled.MoreVert, "More", tint = cs.ink2) }
                    DropdownMenu(menu, { menu = false }) {
                        if (info != null) DropdownMenuItem({ Text("Add to home screen") }, { menu = false; pin(ctx, s) })
                        DropdownMenuItem({ Text("Duplicate") }, { menu = false; if (canStartNew(library, s.kind)) library.duplicate(s) })
                        DropdownMenuItem({ Text("Delete", color = androidx.compose.ui.graphics.Color(0xFFC0392B)) }, { menu = false; confirm = s })
                    }
                }
            }
        }
        item { Footnote("To add one: touch and hold your home screen, tap Widgets, find ScreenBee and pick which setup it shows. Or use ⋮ › Add to home screen.") }
    }
    confirm?.let { s ->
        AlertDialog({ confirm = null }, confirmButton = {
            TextButton({ library.delete(s.id); confirm = null }) { Text("Delete", color = androidx.compose.ui.graphics.Color(0xFFC0392B)) }
        }, dismissButton = { TextButton({ confirm = null }) { Text("Keep") } },
            title = { Text("Delete “${s.name}”?") }, text = { Text("Widgets showing it will switch to another ${Plugins.info(s.kind)?.title ?: ""} setup, if you have one.") })
    }
}

/** Asks the launcher to place a widget that shows this setup. */
fun pin(ctx: Context, s: Setup) {
    val am = AppWidgetManager.getInstance(ctx)
    val r = ScreenBeeWidget.receiver(s.kind) ?: return
    if (!am.isRequestPinAppWidgetSupported) { Toast.makeText(ctx, "Your home screen doesn't allow this. Add it from the widget list.", Toast.LENGTH_LONG).show(); return }
    val cb = android.app.PendingIntent.getBroadcast(ctx, s.id.hashCode(),
        Intent(ctx, com.namanaryan.screenbee.widget.PinnedReceiver::class.java).putExtra("setup", s.id),
        android.app.PendingIntent.FLAG_MUTABLE or android.app.PendingIntent.FLAG_UPDATE_CURRENT)
    am.requestPinAppWidget(ComponentName(ctx, r), null, cb)
}

// MARK: Settings

@Composable
fun SettingsScreen(library: Library) {
    val ctx = LocalContext.current
    val export = rememberLauncherForActivityResult(ActivityResultContracts.CreateDocument("application/json")) { uri ->
        if (uri != null) runCatching {
            ctx.contentResolver.openOutputStream(uri)?.use { it.write(java.io.File(ctx.filesDir, "setups.json").readBytes()) }
            Toast.makeText(ctx, "Saved", Toast.LENGTH_SHORT).show()
        }
    }
    val import = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            val ok = runCatching {
                val text = ctx.contentResolver.openInputStream(uri)!!.bufferedReader().readText()
                val incoming = JSONObject(text).getJSONArray("setups")
                val list = (0 until incoming.length()).mapNotNull { Setup.from(incoming.getJSONObject(it)) }
                val have = library.setups.map { it.id }.toSet()
                list.filter { it.id !in have }.forEach { library.save(it) }
                list.size
            }.getOrNull()
            Toast.makeText(ctx, if (ok != null) "Added $ok setups" else "That file isn't a ScreenBee backup", Toast.LENGTH_LONG).show()
        }
    }
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(18.dp).widthIn(max = 640.dp)) {
        HandText("Settings", 28)
        SectionTitle("Adding a widget")
        FormCard {
            Body("1. Touch and hold an empty spot on your home screen.\n2. Tap Widgets and find ScreenBee.\n3. Drag one out and pick which setup it shows.\n\nTo switch later, touch and hold the widget and tap its settings.",
                color = colors.ink, size = 15, modifier = Modifier.padding(vertical = 10.dp))
        }
        ShopSettings()
        SectionTitle("Backup")
        FormCard {
            ValueRow("Save a backup", "Save…") { export.launch("ScreenBee backup.json") }
            Divider()
            ValueRow("Add from a backup", "Open…") { import.launch(arrayOf("application/json", "*/*")) }
        }
        Footnote("Works with backups from ScreenBee on iPhone too. Photos stay on the phone they were picked on.")
        SectionTitle("About")
        FormCard {
            ValueRow("Version", runCatching { ctx.packageManager.getPackageInfo(ctx.packageName, 0).versionName }.getOrNull() ?: "") {}
            Divider()
            ValueRow("Setups", "${library.setups.size}") {}
        }
        Footnote("Everything stays on this phone. Weather comes from Open-Meteo; steps from Health Connect.")
        Spacer(Modifier.height(20.dp))
        Text("Made with honey 🐝", color = colors.ink3, fontSize = 12.sp, modifier = Modifier.fillMaxWidth(), textAlign = TextAlign.Center)
    }
}
