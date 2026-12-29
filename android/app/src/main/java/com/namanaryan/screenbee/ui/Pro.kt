package com.namanaryan.screenbee.ui

import android.app.Activity
import android.content.Context
import android.content.ContextWrapper
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxScope
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Lock
import androidx.compose.material3.Icon
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.namanaryan.screenbee.R
import com.namanaryan.screenbee.shop.Entitlements
import com.namanaryan.screenbee.shop.Gate
import com.namanaryan.screenbee.shop.Shop
import com.namanaryan.screenbee.shop.ShopUi
import com.namanaryan.screenbee.shop.Tip
import java.util.concurrent.TimeUnit

/** The activity behind a Compose context, for starting a purchase or an ad. */
tailrec fun Context.activity(): Activity? = when (this) {
    is Activity -> this
    is ContextWrapper -> baseContext.activity()
    else -> null
}

private const val PRO_PRICE = "₹499"

/** Opens the Pro sheet instead of doing something that needs Pro. */
fun askForPro(reason: String) { ShopUi.paywall = reason }

/** A small lock in the corner of something that needs Pro. */
@Composable
fun BoxScope.LockBadge() {
    val cs = colors
    Box(Modifier.align(Alignment.TopEnd).padding(6.dp).sketch(10.dp, cs.honey, cs.ink, seed = 21).padding(horizontal = 7.dp, vertical = 3.dp)) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Icon(Icons.Filled.Lock, null, tint = cs.onHoney, modifier = Modifier.size(12.dp))
            Spacer(Modifier.width(3.dp))
            HandText("Pro", 12, cs.onHoney)
        }
    }
}

/** The Pro sheet and thank-you notes, drawn on top of the app. */
@Composable
fun ShopOverlays() {
    ShopUi.paywall?.let { reason -> ProSheet(reason) { ShopUi.paywall = null } }
    ShopUi.note?.let { (title, text) ->
        Dialog({ ShopUi.note = null }) {
            val cs = colors
            Column(Modifier.widthIn(max = 380.dp).sketch(24.dp, cs.canvas, cs.ink, cs.shadow).padding(22.dp),
                horizontalAlignment = Alignment.CenterHorizontally) {
                Image(painterResource(R.drawable.bee), null, Modifier.size(90.dp))
                Spacer(Modifier.height(8.dp))
                HandText(title, 24, align = TextAlign.Center)
                Spacer(Modifier.height(6.dp))
                Body(text, align = TextAlign.Center)
                Spacer(Modifier.height(16.dp))
                SketchButton("Yay!") { ShopUi.note = null }
            }
        }
    }
}

@Composable
private fun ProSheet(reason: String, close: () -> Unit) {
    val cs = colors
    val ctx = LocalContext.current
    val shop = Shop.current
    var watching by remember { mutableStateOf(false) }
    val headline = when (reason) {
        "limit" -> "Make more than ${Gate.FREE_SETUPS} widgets"
        "steps" -> "Steps is a Pro widget"
        "style" -> "That one's a Pro style"
        else -> "ScreenBee Pro"
    }
    Dialog(close, DialogProperties(usePlatformDefaultWidth = false)) {
        Column(Modifier.padding(18.dp).widthIn(max = 420.dp).sketch(26.dp, cs.canvas, cs.ink, cs.shadow)
            .verticalScroll(rememberScrollState()).padding(22.dp), horizontalAlignment = Alignment.CenterHorizontally) {
            Image(painterResource(R.drawable.bee), null, Modifier.size(96.dp))
            HandText(headline, 24, align = TextAlign.Center)
            Spacer(Modifier.height(4.dp))
            Body("One payment, yours for good. No subscription.", align = TextAlign.Center)
            Spacer(Modifier.height(14.dp))
            Column(Modifier.fillMaxWidth().sketch(18.dp, cs.surface, cs.ink, seed = 7).padding(16.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf(
                    "🐝" to "As many widgets as you like",
                    "👟" to "The Steps widget",
                    "🎨" to "Every colour mode",
                    "🖼️" to "Photo and gradient backgrounds",
                    "✏️" to "All the fonts",
                    "🚫" to "No ads, ever",
                ).forEach { (e, t) ->
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        HandText(e, 18); Spacer(Modifier.width(10.dp)); Body(t, cs.ink, 15)
                    }
                }
            }
            Spacer(Modifier.height(16.dp))
            SketchButton("Get Pro · ${shop.price(Shop.PRO) ?: PRO_PRICE}", modifier = Modifier.fillMaxWidth()) { ctx.activity()?.let(shop::buyPro) }
            // Styles can be tried for a day by watching an ad. Not more widgets or Steps.
            if (reason == "style" || reason == "settings") {
                Spacer(Modifier.height(10.dp))
                SketchButton(if (watching) "Loading the ad…" else "Watch an ad to try Pro styles for 24 hours", primary = false,
                    modifier = Modifier.fillMaxWidth(), enabled = !watching) {
                    val a = ctx.activity() ?: return@SketchButton
                    watching = true
                    shop.watchAd(a) { ok ->
                        watching = false
                        if (ok) {
                            Entitlements.startTrial(a.applicationContext)
                            close()
                            ShopUi.note = "Pro styles are on! 🎨" to "Every colour mode, background and font is yours for the next 24 hours. Widgets you style keep their look afterwards."
                        }
                    }
                }
            }
            Spacer(Modifier.height(10.dp))
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.SpaceBetween) {
                HandText("Restore purchase", 14, cs.actionText, Modifier.clip(RoundedCornerShape(8.dp)).clickable { ctx.activity()?.let(shop::restore) }.padding(6.dp))
                HandText("Not now", 14, cs.ink2, Modifier.clip(RoundedCornerShape(8.dp)).clickable(onClick = close).padding(6.dp))
            }
        }
    }
}

/** Settings: Pro, restore, tips and ad choices. Hidden in the free APK, which has everything already. */
@Composable
fun ShopSettings() {
    val shop = Shop.current
    if (!shop.sellsPro) return
    val cs = colors
    val ctx = LocalContext.current
    SectionTitle("ScreenBee Pro")
    FormCard {
        if (Entitlements.pro) {
            Row(Modifier.padding(vertical = 12.dp), verticalAlignment = Alignment.CenterVertically) {
                HandText("🎉", 20); Spacer(Modifier.width(10.dp))
                Column { HandText("You have Pro", 17); Body("Everything is unlocked. Thank you!", size = 13) }
            }
        } else {
            Column(Modifier.padding(vertical = 12.dp)) {
                HandText("Unlock everything", 17)
                Body("Unlimited widgets, Steps, every colour mode, photo and gradient backgrounds, all fonts and no ads. One payment.", size = 13)
                val left = Entitlements.trialUntil - System.currentTimeMillis()
                if (left > 0) {
                    Spacer(Modifier.height(4.dp))
                    Body("Pro styles are on for ${TimeUnit.MILLISECONDS.toHours(left).coerceAtLeast(1)} more hours.", cs.actionText, 13)
                }
                Spacer(Modifier.height(10.dp))
                SketchButton("See Pro · ${shop.price(Shop.PRO) ?: PRO_PRICE}") { askForPro("settings") }
            }
        }
        Divider()
        ValueRow("Restore purchase", "Restore") { ctx.activity()?.let(shop::restore) }
        if (shop.adChoicesNeeded) {
            Divider()
            ValueRow("Ad choices", "Change…") { ctx.activity()?.let(shop::adChoices) }
        }
    }
    SectionTitle("Say thanks")
    Body("ScreenBee is made by one person. If it makes your screen happier, a tip helps keep it buzzing.", size = 13,
        modifier = Modifier.padding(horizontal = 6.dp))
    Spacer(Modifier.height(10.dp))
    Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        Tip.entries.forEachIndexed { i, t ->
            Column(Modifier.weight(1f).sketch(18.dp, cs.surface, cs.ink, seed = 30 + i).clip(RoundedCornerShape(18.dp))
                .clickable { ctx.activity()?.let { shop.tip(it, t) } }.padding(vertical = 12.dp, horizontal = 6.dp),
                horizontalAlignment = Alignment.CenterHorizontally) {
                HandText(t.emoji, 26)
                HandText(t.label, 13, align = TextAlign.Center)
                Spacer(Modifier.height(4.dp))
                Box(Modifier.sketch(10.dp, cs.honey, cs.ink, seed = 40 + i).padding(horizontal = 10.dp, vertical = 3.dp)) {
                    HandText(shop.price(t.id) ?: t.fallbackPrice, 13, cs.onHoney)
                }
            }
        }
    }
}
