package com.namanaryan.screenbee.shop

import android.app.Activity
import androidx.activity.ComponentActivity

/** The free APK from GitHub: everything unlocked, nothing to buy, no ads. */
object FlavorShop : Shop {
    override val sellsPro = false
    override fun start(activity: ComponentActivity) {}
    override fun buyPro(activity: Activity) {}
    override fun tip(activity: Activity, tip: Tip) {}
    override fun restore(activity: Activity) {}
    override fun watchAd(activity: Activity, onDone: (Boolean) -> Unit) = onDone(false)
    override fun price(id: String): String? = null
    override val adChoicesNeeded = false
    override fun adChoices(activity: Activity) {}
}
