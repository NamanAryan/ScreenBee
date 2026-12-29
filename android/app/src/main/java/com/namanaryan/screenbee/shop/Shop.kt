package com.namanaryan.screenbee.shop

import android.app.Activity
import android.content.Context
import androidx.activity.ComponentActivity
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.setValue

/**
 * Buying Pro, tips and the "try Pro styles" ad. The Google Play build sells them (src/play); the free APK from
 * GitHub has everything unlocked and sells nothing (src/direct). The rest of the app only talks to this.
 */
interface Shop {
    /** False on the free APK: no Pro, no ads, everything unlocked. */
    val sellsPro: Boolean
    fun start(activity: ComponentActivity)
    fun buyPro(activity: Activity)
    fun tip(activity: Activity, tip: Tip)
    fun restore(activity: Activity)
    /** Shows a rewarded ad; `onDone(true)` when it was watched to the end. */
    fun watchAd(activity: Activity, onDone: (Boolean) -> Unit)
    /** The store's price for a product id, once known. */
    fun price(id: String): String?
    /** Whether the "Ad choices" row is needed (EU/UK consent). */
    val adChoicesNeeded: Boolean
    fun adChoices(activity: Activity)

    companion object {
        val current: Shop get() = FlavorShop
        const val PRO = "pro"
    }
}

enum class Tip(val id: String, val label: String, val fallbackPrice: String, val emoji: String) {
    SMALL("tip_small", "A honey drop", "₹49", "🍯"),
    MEDIUM("tip_medium", "A jar of honey", "₹99", "🐝"),
    LARGE("tip_large", "A whole hive", "₹199", "🌼"),
}

/** What this phone has unlocked. Kept in preferences so it's right before the store answers. */
object Entitlements {
    private const val PREFS = "shop"
    var pro by mutableStateOf(false); private set
    var trialUntil by mutableLongStateOf(0L); private set

    private val sells get() = Shop.current.sellsPro
    /** Pro colour modes, backgrounds and fonts: Pro, a trial, or the free APK. */
    val styles: Boolean get() = !sells || pro || Gate.trialActive(trialUntil, System.currentTimeMillis())
    /** More than the free number of setups, and Pro widget types. */
    val unlimited: Boolean get() = !sells || pro

    fun load(ctx: Context) {
        val p = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        pro = p.getBoolean("pro", false)
        trialUntil = p.getLong("trialUntil", 0L)
    }

    fun setPro(ctx: Context, on: Boolean) {
        pro = on
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putBoolean("pro", on).apply()
    }

    fun startTrial(ctx: Context, now: Long = System.currentTimeMillis()) {
        trialUntil = now + Gate.TRIAL_MS
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putLong("trialUntil", trialUntil).apply()
    }
}

/** Sheets the app shows on top of everything: the Pro sheet and the thank-you note. */
object ShopUi {
    /** Why the Pro sheet is open: "style", "limit", "steps" or "settings"; null when closed. */
    var paywall by mutableStateOf<String?>(null)
    var note by mutableStateOf<Pair<String, String>?>(null)
}
