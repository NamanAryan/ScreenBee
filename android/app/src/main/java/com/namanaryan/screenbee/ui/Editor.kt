package com.namanaryan.screenbee.ui

import android.Manifest
import android.app.DatePickerDialog
import android.content.Intent
import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.health.connect.client.PermissionController
import com.namanaryan.screenbee.core.Background
import com.namanaryan.screenbee.core.CalendarSource
import com.namanaryan.screenbee.core.Colors
import com.namanaryan.screenbee.core.Dates
import com.namanaryan.screenbee.core.Finish
import com.namanaryan.screenbee.core.FontFace
import com.namanaryan.screenbee.core.Library
import com.namanaryan.screenbee.core.Palette
import com.namanaryan.screenbee.core.PhotoStore
import com.namanaryan.screenbee.core.Setup
import com.namanaryan.screenbee.core.SetupStyle
import com.namanaryan.screenbee.shop.Entitlements
import com.namanaryan.screenbee.shop.Gate
import com.namanaryan.screenbee.core.StepsStore
import com.namanaryan.screenbee.core.Theme
import com.namanaryan.screenbee.core.WeatherStore
import com.namanaryan.screenbee.core.WidgetLook
import com.namanaryan.screenbee.plugins.CalendarConfig
import com.namanaryan.screenbee.plugins.ClockCity
import com.namanaryan.screenbee.plugins.ClockConfig
import com.namanaryan.screenbee.plugins.CountdownConfig
import com.namanaryan.screenbee.plugins.Family
import com.namanaryan.screenbee.plugins.Plugins
import com.namanaryan.screenbee.plugins.QuoteConfig
import com.namanaryan.screenbee.plugins.QuoteItem
import com.namanaryan.screenbee.plugins.Rotation
import com.namanaryan.screenbee.plugins.TemperatureUnit
import com.namanaryan.screenbee.plugins.WeatherConfig
import com.namanaryan.screenbee.plugins.WeatherPlace
import com.namanaryan.screenbee.plugins.WeatherSpot
import com.namanaryan.screenbee.plugins.calendar
import com.namanaryan.screenbee.plugins.clock
import com.namanaryan.screenbee.plugins.countdown
import com.namanaryan.screenbee.plugins.photos
import com.namanaryan.screenbee.plugins.quote
import com.namanaryan.screenbee.plugins.steps
import com.namanaryan.screenbee.plugins.weather
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale

private enum class EditorTab(val label: String) { CONTENT("Content"), STYLE("Style"), LAYOUT("Layout") }

@Composable
fun EditorScreen(library: Library, initial: Setup, isNew: Boolean, backTitle: String, onDone: (Boolean) -> Unit, onBack: () -> Unit) {
    val cs = colors
    val info = Plugins.info(initial.kind)
    // Keyed by id: opening another setup gets a fresh editor, never the previous one's draft.
    var setup by remember(initial.id) { mutableStateOf(initial) }
    var family by remember(initial.id) { mutableStateOf(Family.SMALL) }
    var tab by remember(initial.id) { mutableStateOf(EditorTab.CONTENT) }
    /** Bumped when outside data (weather, steps, calendars) changes, to redraw the preview. */
    var revision by remember { mutableIntStateOf(0) }
    val update: (Setup) -> Unit = { setup = it }

    Column(Modifier.fillMaxSize().background(cs.canvas).statusBarsPadding().imePadding()) {
        Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
            HandText("‹ $backTitle", 16, cs.ink, Modifier.clip(RoundedCornerShape(10.dp)).clickable(onClick = onBack).padding(6.dp))
            Spacer(Modifier.weight(1f))
            HandText(info?.title ?: setup.kind, 22)
            Spacer(Modifier.weight(1f))
            SketchButton("Save") {
                // A new setup past the free limit asks for Pro (the gallery already checks; this covers other ways in).
                if (isNew && !Gate.canAddSetup(library.setups.size, Entitlements.unlimited)) askForPro("limit")
                else { library.save(setup); onDone(true) }
            }
        }
        Column(Modifier.weight(1f).verticalScroll(rememberScrollState()).padding(horizontal = 18.dp)) {
            Column(Modifier.fillMaxWidth().padding(top = 6.dp).sketch(24.dp, cs.bed, cs.ink, cs.shadow.copy(alpha = 0.6f)).padding(14.dp),
                horizontalAlignment = Alignment.CenterHorizontally) {
                Box(Modifier.height(200.dp), contentAlignment = Alignment.Center) {
                    val w = when (family) { Family.SMALL -> 180.dp; Family.MEDIUM -> 320.dp; Family.LARGE -> 190.dp }
                    WidgetPicture(setup, family, w, revision = revision)
                }
                Spacer(Modifier.height(12.dp))
                val families = info?.families ?: Family.entries
                if (families.size > 1) Segmented(families, family, { it.label }) { family = it }
            }
            Spacer(Modifier.height(16.dp))
            Segmented(EditorTab.entries, tab, { it.label }) { tab = it }
            Spacer(Modifier.height(6.dp))
            when (tab) {
                EditorTab.CONTENT -> {
                    Spacer(Modifier.height(12.dp))
                    FormCard { FieldRow("Name", setup.name, info?.title ?: "") { update(setup.copy(name = it)) } }
                    when (setup.kind) {
                        "countdown" -> CountdownContent(setup, update)
                        "quote" -> QuoteContent(setup, update)
                        "photos" -> PhotosContent(setup, update)
                        "clock" -> ClockContent(setup, update) { revision++ }
                        "weather" -> WeatherContent(setup, update) { revision++ }
                        "calendar" -> CalendarContent(setup, update) { revision++ }
                        "steps" -> StepsContent(setup, update) { revision++ }
                    }
                }
                EditorTab.STYLE -> StyleTab(setup, if (isNew) null else initial.style, info?.photoBackground != false, update)
                EditorTab.LAYOUT -> LayoutTab(setup, update)
            }
            if (!isNew) {
                Spacer(Modifier.height(24.dp))
                HandText("Delete this widget", 16, Color(0xFFC0392B),
                    Modifier.fillMaxWidth().clickable { library.delete(setup.id); onDone(false) }.padding(10.dp), align = TextAlign.Center)
            }
            Spacer(Modifier.navigationBarsPadding().height(40.dp))
        }
    }
}

// MARK: Style

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun StyleTab(setup: Setup, had: SetupStyle?, allowPhoto: Boolean, update: (Setup) -> Unit) {
    val st = setup.style
    // Pro styles (Google Play version): locked ones open the Pro sheet. What the setup already had stays allowed.
    val styles = Entitlements.styles
    val ctx = LocalContext.current
    val pickBg = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) PhotoStore.add(ctx, uri)?.let { update(setup.copy(style = st.copy(background = Background.PHOTO, photo = it))) }
    }
    SectionTitle("Look")
    Segmented(Finish.entries, st.finish, { it.label }) { f ->
        val face = if (st.typeface.playful == (f == Finish.SKETCH)) st.typeface
            else FontFace.options(f).first { Gate.fontAllowed(it, had, styles) }
        update(setup.copy(style = st.copy(finish = f, typeface = face)))
    }
    SectionTitle("Mode")
    FlowRow(horizontalArrangement = Arrangement.spacedBy(10.dp), verticalArrangement = Arrangement.spacedBy(10.dp)) {
        Theme.entries.forEach { t ->
            val l = WidgetLook.make(st.copy(theme = t, background = Background.SOLID), false)
            val ok = Gate.themeAllowed(t, had, styles)
            Swatch(Color(if (t == Theme.AUTO) -1 else l.solid), st.theme == t, if (ok) t.label else "🔒 ${t.label}",
                split = if (t == Theme.AUTO) Color(0xFF1F1E1B) else null) {
                if (ok) update(setup.copy(style = st.copy(theme = t))) else askForPro("style")
            }
        }
    }
    SectionTitle("Accent")
    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        Palette.swatches.forEach { (_, hex) ->
            Dot(Color(Colors.hex(hex)), st.accentHex.equals(hex, true)) { update(setup.copy(style = st.copy(accentHex = hex))) }
        }
    }
    SectionTitle("Background")
    val bgs = if (allowPhoto) Background.entries else listOf(Background.SOLID, Background.GRADIENT)
    Segmented(bgs, if (st.background in bgs) st.background else Background.SOLID,
        { if (Gate.backgroundAllowed(it, had, styles)) it.label else "🔒 ${it.label}" }) { b ->
        if (!Gate.backgroundAllowed(b, had, styles)) askForPro("style")
        else if (b == Background.PHOTO && st.photo == null) pickBg.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
        else update(setup.copy(style = st.copy(background = b)))
    }
    if (st.background == Background.PHOTO && allowPhoto) {
        Spacer(Modifier.height(10.dp))
        SketchButton("Choose another photo", primary = false) { pickBg.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly)) }
    }
    SectionTitle("Font")
    Chips(FontFace.options(st.finish), st.typeface, { if (Gate.fontAllowed(it, had, styles)) it.label else "🔒 ${it.label}" }) {
        if (Gate.fontAllowed(it, had, styles)) update(setup.copy(style = st.copy(typeface = it))) else askForPro("style")
    }
}

// MARK: Layout

@Composable
private fun LayoutTab(setup: Setup, update: (Setup) -> Unit) {
    val cs = colors
    SectionTitle("Spacing")
    FormCard {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("Padding", color = cs.ink, fontSize = 16.sp)
            Slider(setup.style.padding.toFloat(), { update(setup.copy(style = setup.style.copy(padding = it.toDouble()))) }, valueRange = 10f..24f,
                modifier = Modifier.weight(1f).padding(start = 12.dp),
                colors = SliderDefaults.colors(thumbColor = cs.honey, activeTrackColor = cs.honey, inactiveTrackColor = cs.separator))
        }
    }
    when (setup.kind) {
        "countdown" -> {
            val c = setup.countdown()
            fun set(n: CountdownConfig) = update(setup.copy(config = n.json()))
            SectionTitle("Layout")
            Chips(CountdownConfig.Layout.entries, c.layout, { it.label }) { set(c.copy(layout = it)) }
            SectionTitle("Count in")
            Segmented(CountdownConfig.Unit.entries, c.unit, { it.label }) { set(c.copy(unit = it)) }
            SectionTitle("Align")
            Segmented(CountdownConfig.Align.entries, c.align, { it.label }) { set(c.copy(align = it)) }
            SectionTitle("Show")
            FormCard {
                ToggleRow("Title", c.showHead) { set(c.copy(showHead = it)) }
                Divider(); ToggleRow("Date", c.showDate) { set(c.copy(showDate = it)) }
                Divider(); ToggleRow("Progress", c.showProgress) { set(c.copy(showProgress = it)) }
            }
        }
        "clock" -> {
            val c = setup.clock()
            fun set(n: ClockConfig) = update(setup.copy(config = n.json()))
            SectionTitle("Face")
            Chips(ClockConfig.Face.entries, c.face, { it.label }) { set(c.copy(face = it)) }
            if (c.face.isDial) {
                SectionTitle("Numbers")
                Segmented(ClockConfig.Numerals.entries, c.numerals, { it.label }) { set(c.copy(numerals = it)) }
            } else if (c.face == ClockConfig.Face.DIGITAL) {
                Spacer(Modifier.height(12.dp))
                FormCard { ToggleRow("Hours above minutes", c.stacked) { set(c.copy(stacked = it)) } }
            }
        }
        "weather" -> {
            val c = setup.weather()
            fun set(n: WeatherConfig) = update(setup.copy(config = n.json()))
            SectionTitle("Strip")
            Segmented(WeatherConfig.Strip.entries, c.strip, { it.label }) { set(c.copy(strip = it)) }
            SectionTitle("Show")
            FormCard {
                ToggleRow("High and low", c.showRange) { set(c.copy(showRange = it)) }
                Divider(); ToggleRow("Chance of rain", c.showRain) { set(c.copy(showRain = it)) }
                Divider(); ToggleRow("Feels like", c.showFeels) { set(c.copy(showFeels = it)) }
                Divider(); ToggleRow("Bee", c.showBee) { set(c.copy(showBee = it)) }
            }
        }
        "photos" -> {
            val c = setup.photos()
            SectionTitle("Photo")
            FormCard {
                ToggleRow("Fill the widget", c.fill, "Off shows the whole photo") { update(setup.copy(config = c.copy(fill = it).json())) }
                Divider(); ToggleRow("Show the name", c.showName) { update(setup.copy(config = c.copy(showName = it).json())) }
            }
        }
        "calendar" -> {
            val c = setup.calendar()
            SectionTitle("Lines")
            Segmented(CalendarConfig.LINES.map { it.first }, c.lines, { v -> CalendarConfig.LINES.first { it.first == v }.second }) {
                update(setup.copy(config = c.copy(lines = it).json()))
            }
            SectionTitle("Events on Large")
            Segmented(CalendarConfig.EVENTS.map { it.first }, c.events, { v -> CalendarConfig.EVENTS.first { it.first == v }.second }) {
                update(setup.copy(config = c.copy(events = it).json()))
            }
        }
    }
}

// MARK: Content per widget

@Composable
private fun CountdownContent(setup: Setup, update: (Setup) -> Unit) {
    val ctx = LocalContext.current
    val c = setup.countdown()
    fun set(n: CountdownConfig) = update(setup.copy(config = n.json()))
    SectionTitle("The day")
    FormCard {
        FieldRow("Title", c.title, "Big day") { set(c.copy(title = it)) }
        Divider(); FieldRow("Emoji", c.emoji, "🎉") { set(c.copy(emoji = it.take(4))) }
        Divider()
        ValueRow("Date", SimpleDateFormat("EEE d MMM yyyy", Locale.getDefault()).format(Dates.toMillis(c.date))) {
            val cal = Calendar.getInstance().apply { timeInMillis = Dates.toMillis(c.date) }
            DatePickerDialog(ctx, { _, y, m, d ->
                val picked = Calendar.getInstance().apply { set(y, m, d, 0, 0, 0); set(Calendar.MILLISECOND, 0) }
                set(c.copy(date = Dates.fromMillis(picked.timeInMillis)))
            }, cal.get(Calendar.YEAR), cal.get(Calendar.MONTH), cal.get(Calendar.DAY_OF_MONTH)).show()
        }
        Divider(); ToggleRow("Every year", c.repeatYearly, "For birthdays and anniversaries") { set(c.copy(repeatYearly = it)) }
        Divider(); FieldRow("Words", c.label, "days to go") { set(c.copy(label = it)) }
    }
    Footnote("Leave Words empty to say “days to go” or “days since”.")
}

@Composable
private fun RotationEditor(r: Rotation, items: String, set: (Rotation) -> Unit) {
    SectionTitle("Change $items")
    Chips(Rotation.Mode.entries, r.mode, { it.title }) { set(r.copy(mode = it)) }
    when (r.mode) {
        Rotation.Mode.INTERVAL -> {
            Spacer(Modifier.height(10.dp))
            Chips(listOf(15, 30, 60, 180, 360, 720), r.minutes, { if (it < 60) "${it}m" else "${it / 60}h" }) { set(r.copy(minutes = it)) }
        }
        Rotation.Mode.RANDOM -> Footnote("Somewhere between ${r.randomMin} minutes and ${r.randomMax / 60} hours.")
        Rotation.Mode.DAILY -> {
            Spacer(Modifier.height(10.dp))
            Chips(listOf(6 * 60, 8 * 60, 12 * 60, 18 * 60, 21 * 60), r.dailyMinute, { String.format(Locale.US, "%d:00", it / 60) }) { set(r.copy(dailyMinute = it)) }
        }
        Rotation.Mode.MANUAL -> Footnote("Tap the widget to see the next one.")
    }
    SectionTitle("Order")
    Segmented(Rotation.Order.entries, r.order, { it.title }) { set(r.copy(order = it)) }
}

@Composable
private fun QuoteContent(setup: Setup, update: (Setup) -> Unit) {
    val cs = colors
    val c = setup.quote()
    fun set(n: QuoteConfig) = update(setup.copy(config = n.json()))
    SectionTitle("Quotes")
    Segmented(QuoteConfig.Source.entries, c.source, { it.label }) { set(c.copy(source = it)) }
    if (c.source == QuoteConfig.Source.RANDOM) {
        SectionTitle("New quote")
        Segmented(QuoteConfig.Every.entries, c.every, { it.label }) { set(c.copy(every = it)) }
        Footnote("Well-known lines, picked for you.")
        return
    }
    Spacer(Modifier.height(10.dp))
    c.quotes.forEachIndexed { i, q ->
        FormCard {
            BasicTextField(q.text, { t -> set(c.copy(quotes = c.quotes.toMutableList().also { it[i] = q.copy(text = t) })) },
                textStyle = handStyle(18).copy(color = cs.ink), cursorBrush = SolidColor(cs.ink),
                modifier = Modifier.fillMaxWidth().padding(vertical = 10.dp),
                decorationBox = { inner -> Box { if (q.text.isEmpty()) HandText("Write a line…", 18, cs.ink3); inner() } })
            Divider()
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.weight(1f)) { FieldRow("By", q.author, "Optional") { a -> set(c.copy(quotes = c.quotes.toMutableList().also { it[i] = q.copy(author = a) })) } }
                if (c.quotes.size > 1) HandText("✕", 16, cs.ink3, Modifier.clickable { set(c.copy(quotes = c.quotes.filterIndexed { j, _ -> j != i })) }.padding(10.dp))
            }
        }
        Spacer(Modifier.height(10.dp))
    }
    SketchButton("+ Add a quote", primary = false) { set(c.copy(quotes = c.quotes + QuoteItem())) }
    if (c.nonEmpty.size > 1) RotationEditor(c.rotation, "quotes") { set(c.copy(rotation = it)) }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun PhotosContent(setup: Setup, update: (Setup) -> Unit) {
    val ctx = LocalContext.current
    val cs = colors
    val c = setup.photos()
    val scope = rememberCoroutineScope()
    val latest = androidx.compose.runtime.rememberUpdatedState(setup)
    val pick = rememberLauncherForActivityResult(ActivityResultContracts.PickMultipleVisualMedia(30)) { uris ->
        scope.launch {
            val names = withContext(Dispatchers.IO) { uris.mapNotNull { PhotoStore.add(ctx, it) } }
            val s = latest.value
            update(s.copy(config = s.photos().let { it.copy(photos = it.photos + names) }.json()))
        }
    }
    SectionTitle("Photos")
    FlowRow(horizontalArrangement = Arrangement.spacedBy(8.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
        c.photos.forEach { name ->
            Box {
                val bmp = remember(name) { PhotoStore.load(ctx, name, 240)?.asImageBitmap() }
                if (bmp != null) Image(bmp, null, Modifier.size(76.dp).clip(RoundedCornerShape(12.dp)), contentScale = ContentScale.Crop)
                else Box(Modifier.size(76.dp).clip(RoundedCornerShape(12.dp)).background(cs.bed))
                Box(Modifier.align(Alignment.TopStart).padding(3.dp).size(20.dp).clip(CircleShape).background(cs.ink)
                    .clickable { update(setup.copy(config = c.copy(photos = c.photos - name).json())) }, contentAlignment = Alignment.Center) {
                    Text("✕", color = cs.canvas, fontSize = 10.sp)
                }
            }
        }
    }
    Spacer(Modifier.height(10.dp))
    SketchButton(if (c.photos.isEmpty()) "Pick photos" else "+ Add photos", primary = c.photos.isEmpty()) {
        pick.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
    }
    Footnote("Copies stay inside ScreenBee on this phone.")
    if (c.photos.size > 1) RotationEditor(c.rotation, "photos") { update(setup.copy(config = c.copy(rotation = it).json())) }
}

/** Search box for a place and its results. */
@Composable
private fun PlaceSearch(onPick: (WeatherPlace) -> Unit) {
    val cs = colors
    var q by remember { mutableStateOf("") }
    val results = remember { mutableStateListOf<WeatherPlace>() }
    LaunchedEffect(q) {
        if (q.trim().length < 2) { results.clear(); return@LaunchedEffect }
        kotlinx.coroutines.delay(350)
        val found = withContext(Dispatchers.IO) { WeatherStore.search(q.trim()) }
        results.clear(); results.addAll(found)
    }
    FormCard {
        FieldRow("Search", q, "Town or city") { q = it }
        results.take(6).forEach { p ->
            Divider()
            Column(Modifier.fillMaxWidth().clickable { onPick(p); q = "" }.padding(vertical = 10.dp)) {
                Text(p.name, color = cs.ink, fontSize = 16.sp)
                if (p.detail.isNotEmpty()) Text(p.detail, color = cs.ink3, fontSize = 12.sp)
            }
        }
    }
}

@Composable
private fun SpotEditor(spot: WeatherSpot, set: (WeatherSpot) -> Unit, changed: () -> Unit) {
    val ctx = LocalContext.current
    val scope = rememberCoroutineScope()
    var hereName by remember { mutableStateOf(WeatherStore.herePlace(ctx)?.name) }
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ok ->
        if (ok) scope.launch {
            withContext(Dispatchers.IO) { WeatherStore.updateHere(ctx)?.let { WeatherStore.refresh(ctx, it) } }
            hereName = WeatherStore.herePlace(ctx)?.name
            set(spot.copy(here = true)); changed()
        }
    }
    LaunchedEffect(spot) {
        withContext(Dispatchers.IO) {
            if (spot.here) WeatherStore.updateHere(ctx)
            WeatherStore.resolve(ctx, spot)?.let { WeatherStore.refresh(ctx, it) }
        }
        hereName = WeatherStore.herePlace(ctx)?.name
        changed()
    }
    FormCard {
        ToggleRow("Where I am", spot.here, if (spot.here) hereName ?: "Allow location to find it" else "Uses your rough location") { on ->
            if (on) ask.launch(Manifest.permission.ACCESS_COARSE_LOCATION) else set(spot.copy(here = false))
        }
        if (!spot.here && spot.place != null) { Divider(); ValueRow("Place", spot.place.name) {} }
    }
    if (!spot.here) { Spacer(Modifier.height(10.dp)); PlaceSearch { set(WeatherSpot(here = false, place = it)) } }
}

@Composable
private fun WeatherContent(setup: Setup, update: (Setup) -> Unit, changed: () -> Unit) {
    val c = setup.weather()
    fun set(n: WeatherConfig) = update(setup.copy(config = n.json()))
    SectionTitle("Place")
    SpotEditor(c.spot, { set(c.copy(spot = it)) }, changed)
    SectionTitle("Units")
    Segmented(TemperatureUnit.entries, c.units, { if (it == TemperatureUnit.PHONE) "Auto" else it.label }) { set(c.copy(units = it)) }
}

@Composable
private fun ClockContent(setup: Setup, update: (Setup) -> Unit, changed: () -> Unit) {
    val cs = colors
    val c = setup.clock()
    fun set(n: ClockConfig) = update(setup.copy(config = n.json()))
    var picking by remember { mutableStateOf<String?>(null) }
    val askCal = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ok -> if (ok) { set(c.copy(showEvent = true)); changed() } }
    SectionTitle("Time")
    FormCard {
        ValueRow("Home", c.home?.name ?: "This phone") { picking = "home" }
        if (c.home != null) { Divider(); ValueRow("Use this phone's time", "Reset") { set(c.copy(home = null)) } }
    }
    Spacer(Modifier.height(10.dp))
    Segmented(ClockConfig.Hours.entries, c.hours, { if (it == ClockConfig.Hours.PHONE) "Auto" else it.label }) { set(c.copy(hours = it)) }
    SectionTitle("Other cities")
    FormCard {
        c.cities.forEachIndexed { i, city ->
            if (i > 0) Divider()
            Row(Modifier.padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                Text(city.name, color = cs.ink, fontSize = 16.sp, modifier = Modifier.weight(1f))
                HandText("✕", 15, cs.ink3, Modifier.clickable { set(c.copy(cities = c.cities - city)) }.padding(4.dp))
            }
        }
        if (c.cities.size < ClockConfig.MAX_CITIES) { if (c.cities.isNotEmpty()) Divider(); ValueRow("Add a city", "+") { picking = "city" } }
    }
    Footnote("Shown on Medium and Large.")
    picking?.let { which ->
        CityPicker { city ->
            if (city != null) set(if (which == "home") c.copy(home = city) else c.copy(cities = (c.cities + city).distinct().take(ClockConfig.MAX_CITIES)))
            picking = null
        }
    }
    SectionTitle("Extras")
    val ctx = LocalContext.current
    FormCard {
        ToggleRow("Date", c.showDate) { set(c.copy(showDate = it)) }
        Divider()
        ToggleRow("Next event", c.showEvent, "From your calendar") {
            if (it && !CalendarSource.allowed(ctx)) askCal.launch(Manifest.permission.READ_CALENDAR) else set(c.copy(showEvent = it))
        }
        Divider(); ToggleRow("Day progress", c.showProgress) { set(c.copy(showProgress = it)) }
        Divider(); ToggleRow("Greeting", c.showGreeting) { set(c.copy(showGreeting = it)) }
        if (c.showGreeting) { Divider(); FieldRow("Your name", c.greetingName, "Optional") { set(c.copy(greetingName = it)) } }
        Divider(); ToggleRow("Weather", c.showWeather) { set(c.copy(showWeather = it, weather = if (it && !c.weather.isSet) WeatherSpot(here = true) else c.weather)) }
    }
    if (c.showWeather) { Spacer(Modifier.height(10.dp)); SpotEditor(c.weather, { set(c.copy(weather = it)) }, changed) }
}

@Composable
private fun CityPicker(onPick: (ClockCity?) -> Unit) {
    val cs = colors
    var q by remember { mutableStateOf("") }
    androidx.compose.ui.window.Dialog({ onPick(null) }) {
        Column(Modifier.fillMaxWidth().height(460.dp).sketch(20.dp, cs.surface, cs.ink).padding(16.dp)) {
            HandText("Pick a city", 20)
            Spacer(Modifier.height(8.dp))
            FormCard { FieldRow("Search", q, "City") { q = it } }
            Spacer(Modifier.height(8.dp))
            val list = remember(q) { ClockCity.all.filter { q.isBlank() || it.name.contains(q.trim(), true) }.take(60) }
            Column(Modifier.verticalScroll(rememberScrollState())) {
                list.forEach { city ->
                    val tz = java.util.TimeZone.getTimeZone(city.zone)
                    Row(Modifier.fillMaxWidth().clickable { onPick(city) }.padding(vertical = 9.dp)) {
                        Text(city.name, color = cs.ink, fontSize = 16.sp, modifier = Modifier.weight(1f))
                        Text(SimpleDateFormat("HH:mm", Locale.US).apply { timeZone = tz }.format(System.currentTimeMillis()), color = cs.ink3)
                    }
                }
            }
        }
    }
}

@Composable
private fun CalendarContent(setup: Setup, update: (Setup) -> Unit, changed: () -> Unit) {
    val ctx = LocalContext.current
    val cs = colors
    val c = setup.calendar()
    var allowed by remember { mutableStateOf(CalendarSource.allowed(ctx)) }
    val ask = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { ok -> allowed = ok; changed() }
    SectionTitle("Calendars")
    if (!allowed) {
        FormCard { Body("ScreenBee shows events from the calendars on this phone. Nothing is uploaded.", color = cs.ink, modifier = Modifier.padding(vertical = 10.dp)) }
        Spacer(Modifier.height(10.dp))
        SketchButton("Allow calendars") { ask.launch(Manifest.permission.READ_CALENDAR) }
        return
    }
    val cals = remember(allowed) { CalendarSource.calendars(ctx) }
    FormCard {
        if (cals.isEmpty()) Body("No calendars on this phone yet.", modifier = Modifier.padding(vertical = 10.dp))
        cals.forEachIndexed { i, cal ->
            if (i > 0) Divider()
            val on = c.calendarIDs.isEmpty() || cal.id in c.calendarIDs
            Row(Modifier.fillMaxWidth().clickable {
                val now = if (c.calendarIDs.isEmpty()) cals.map { it.id } else c.calendarIDs
                val next = if (cal.id in now) now - cal.id else now + cal.id
                update(setup.copy(config = c.copy(calendarIDs = if (next.size == cals.size) emptyList() else next).json()))
            }.padding(vertical = 10.dp), verticalAlignment = Alignment.CenterVertically) {
                Box(Modifier.size(14.dp).clip(CircleShape).background(Color(cal.color)))
                Spacer(Modifier.width(10.dp))
                Column(Modifier.weight(1f)) {
                    Text(cal.name, color = cs.ink, fontSize = 16.sp)
                    if (cal.account.isNotEmpty()) Text(cal.account, color = cs.ink3, fontSize = 12.sp)
                }
                Text(if (on) "✓" else "", color = cs.ink, fontSize = 18.sp)
            }
        }
    }
    Spacer(Modifier.height(10.dp))
    FormCard { ToggleRow("All-day events", c.showAllDay) { update(setup.copy(config = c.copy(showAllDay = it).json())) } }
}

@Composable
private fun StepsContent(setup: Setup, update: (Setup) -> Unit, changed: () -> Unit) {
    val ctx = LocalContext.current
    val cs = colors
    val c = setup.steps()
    val scope = rememberCoroutineScope()
    var allowed by remember { mutableStateOf<Boolean?>(null) }
    val available = remember { StepsStore.available(ctx) }
    val ask = rememberLauncherForActivityResult(PermissionController.createRequestPermissionResultContract()) {
        scope.launch { allowed = StepsStore.allowed(ctx); if (allowed == true) { StepsStore.refresh(ctx); changed() } }
    }
    LaunchedEffect(Unit) { allowed = StepsStore.allowed(ctx); if (allowed == true) { StepsStore.refresh(ctx); changed() } }
    SectionTitle("Goal")
    FormCard {
        FieldRow("Daily goal", "${c.goal}", "10000", number = true) { t ->
            t.filter { it.isDigit() }.toIntOrNull()?.let { update(setup.copy(config = c.copy(goal = it.coerceIn(1_000, 100_000)).json())) }
        }
        Divider()
        Row(Modifier.padding(vertical = 10.dp), horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            listOf(5_000, 8_000, 10_000, 12_000).forEach { g ->
                val on = c.goal == g
                Box(Modifier.weight(1f).clip(RoundedCornerShape(10.dp)).background(if (on) cs.honey.copy(alpha = 0.3f) else cs.bed)
                    .clickable { update(setup.copy(config = c.copy(goal = g).json())) }.padding(vertical = 9.dp), contentAlignment = Alignment.Center) {
                    Text("${g / 1000}k", color = if (on) cs.actionText else cs.ink2, fontSize = 16.sp)
                }
            }
        }
    }
    Footnote("Steps a day. The ring fills as you get there.")
    Spacer(Modifier.height(10.dp))
    FormCard { ToggleRow("Transparent", c.transparent, "No background, just the ring and numbers") { update(setup.copy(config = c.copy(transparent = it).json())) } }
    SectionTitle("Health Connect")
    FormCard {
        when {
            !available -> {
                Body("Steps come from Health Connect, which isn't on this phone yet.", color = cs.ink, modifier = Modifier.padding(vertical = 10.dp))
                Divider()
                ValueRow("Get Health Connect", "Open") {
                    runCatching { ctx.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse("market://details?id=com.google.android.apps.healthdata"))) }
                }
            }
            allowed == true -> ValueRow("Reading your steps", "✓") {}
            else -> {
                Body("Allow ScreenBee to read your steps. It never writes to Health Connect or sends your data anywhere.", color = cs.ink, modifier = Modifier.padding(vertical = 10.dp))
                Divider()
                ValueRow("Allow steps", "Allow") { ask.launch(StepsStore.permissions + StepsStore.BACKGROUND) }
            }
        }
    }
    Footnote("Updates about every 15 minutes. Tap the widget once to show ↻, then tap ↻ to update now.")
}
