package com.namanaryan.screenbee

import android.content.Context
import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.activity.enableEdgeToEdge
import androidx.lifecycle.lifecycleScope
import com.namanaryan.screenbee.core.Library
import com.namanaryan.screenbee.core.WeatherStore
import com.namanaryan.screenbee.plugins.Plugins
import com.namanaryan.screenbee.ui.App
import com.namanaryan.screenbee.ui.AppState
import com.namanaryan.screenbee.ui.ScreenBeeTheme
import com.namanaryan.screenbee.ui.Tab
import com.namanaryan.screenbee.ui.askForPro
import com.namanaryan.screenbee.ui.canStartNew
import com.namanaryan.screenbee.shop.Shop
import com.namanaryan.screenbee.widget.Refresh
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch

class MainActivity : ComponentActivity() {
    private lateinit var library: Library
    private val state = AppState()

    override fun onCreate(savedInstanceState: Bundle?) {
        enableEdgeToEdge()
        super.onCreate(savedInstanceState)
        library = Library(applicationContext)
        Shop.current.start(this)
        debugLaunch()
        handle(intent)
        setContent { ScreenBeeTheme { App(library, state) } }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        handle(intent)
    }

    override fun onResume() {
        super.onResume()
        library.reload()
        // Remember where the phone is for "Where I am" (widgets can't ask for location in the background).
        lifecycleScope.launch(Dispatchers.IO) {
            WeatherStore.updateHere(applicationContext)
            Refresh.tick(applicationContext)
        }
    }

    /** Debug builds only: `--ez sbSeed true` adds one sample of every widget, for testing. */
    private fun debugLaunch() {
        if (applicationInfo.flags and android.content.pm.ApplicationInfo.FLAG_DEBUGGABLE == 0) return
        if (intent.getBooleanExtra("sbSeed", false) && library.setups.isEmpty()) {
            Plugins.all.forEach { library.save(Plugins.sample(applicationContext, it.kind)) }
        }
        if (intent.getBooleanExtra("sbSheet", false)) {
            // Every widget at every size, hand-drawn and clean, for checking (and the widget picker previews).
            val dir = java.io.File(cacheDir, "sheet").apply { deleteRecursively(); mkdirs() }
            val rc = com.namanaryan.screenbee.plugins.RenderContext(preview = true)
            for (info in Plugins.all) {
                val base = library.setups.firstOrNull { it.kind == info.kind } ?: Plugins.sample(applicationContext, info.kind)
                val clean = base.copy(style = base.style.copy(finish = com.namanaryan.screenbee.core.Finish.CLEAN, typeface = com.namanaryan.screenbee.core.FontFace.ROUNDED))
                for (f in info.families) for ((tag, s) in listOf("hand" to base, "clean" to clean)) {
                    val b = com.namanaryan.screenbee.plugins.Renderer.render(applicationContext, s, f, scale = 2.6f, rc = rc)
                    java.io.File(dir, "${info.kind}-${f.name.lowercase()}-$tag.png").outputStream().use { b.compress(android.graphics.Bitmap.CompressFormat.PNG, 100, it) }
                }
            }
        }
        intent.getStringExtra("sbTab")?.let { t -> Tab.entries.firstOrNull { it.name.equals(t, true) }?.let { state.tab = it } }
    }

    /** A widget tap opens its setup; a widget with no setup opens the gallery page for its kind. */
    private fun handle(intent: Intent?) {
        intent ?: return
        val id = intent.getStringExtra(EXTRA_SETUP)
        val kind = intent.getStringExtra(EXTRA_KIND)
        // The setup may have just been saved elsewhere (the widget's setup picker): read the file again first.
        if (id != null && library.setups.none { it.id == id }) library.reload()
        val setup = id?.let { i -> library.setups.firstOrNull { it.id == i } }
        when {
            setup != null -> { state.tab = Tab.WIDGETS; state.editing = setup to false }
            kind != null && Plugins.info(kind) != null -> {
                state.tab = Tab.GALLERY
                if (canStartNew(library, kind)) state.editing = Plugins.newSetup(kind) to true
            }
        }
        intent.getStringExtra(EXTRA_PRO)?.let { askForPro(it) }
        intent.removeExtra(EXTRA_PRO)
        intent.removeExtra(EXTRA_SETUP); intent.removeExtra(EXTRA_KIND)
    }

    companion object {
        const val EXTRA_SETUP = "setup"
        const val EXTRA_KIND = "kind"
        /** Opens the Pro sheet, with its reason ("limit", "steps"). */
        const val EXTRA_PRO = "pro"
        fun open(ctx: Context, setupId: String?, kind: String?): Intent = Intent(ctx, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
            .putExtra(EXTRA_SETUP, setupId).putExtra(EXTRA_KIND, kind)
            // Different data per setup so each widget's tap opens its own setup.
            .setData(android.net.Uri.parse("screenbee://setup/${setupId ?: kind}"))
    }
}
