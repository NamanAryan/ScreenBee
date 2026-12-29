package com.namanaryan.screenbee.shop

import android.app.Activity
import android.content.Context
import android.widget.Toast
import androidx.activity.ComponentActivity
import androidx.compose.runtime.mutableStateMapOf
import com.android.billingclient.api.AcknowledgePurchaseParams
import com.android.billingclient.api.BillingClient
import com.android.billingclient.api.BillingClientStateListener
import com.android.billingclient.api.BillingFlowParams
import com.android.billingclient.api.BillingResult
import com.android.billingclient.api.ConsumeParams
import com.android.billingclient.api.PendingPurchasesParams
import com.android.billingclient.api.ProductDetails
import com.android.billingclient.api.Purchase
import com.android.billingclient.api.QueryProductDetailsParams
import com.android.billingclient.api.QueryPurchasesParams
import com.google.android.gms.ads.AdError
import com.google.android.gms.ads.AdRequest
import com.google.android.gms.ads.FullScreenContentCallback
import com.google.android.gms.ads.LoadAdError
import com.google.android.gms.ads.MobileAds
import com.google.android.gms.ads.rewarded.RewardedAd
import com.google.android.gms.ads.rewarded.RewardedAdLoadCallback
import com.google.android.ump.ConsentInformation
import com.google.android.ump.ConsentRequestParameters
import com.google.android.ump.UserMessagingPlatform
import com.namanaryan.screenbee.BuildConfig

/** Google Play: ScreenBee Pro and tips through Google Play, and an optional rewarded ad through AdMob. */
object FlavorShop : Shop {
    override val sellsPro = true

    private lateinit var app: Context
    private var billing: BillingClient? = null
    private val details = mutableMapOf<String, ProductDetails>()
    private val prices = mutableStateMapOf<String, String>()
    private val ids = listOf(Shop.PRO) + Tip.entries.map { it.id }

    private var consent: ConsentInformation? = null
    private var adsStarted = false
    private var rewarded: RewardedAd? = null
    private var loading = false

    override fun start(activity: ComponentActivity) {
        app = activity.applicationContext
        Entitlements.load(app)
        if (billing == null) billing = BillingClient.newBuilder(app)
            .setListener { result, purchases -> if (result.responseCode == BillingClient.BillingResponseCode.OK) purchases?.forEach(::handle) }
            .enablePendingPurchases(PendingPurchasesParams.newBuilder().enableOneTimeProducts().build())
            .enableAutoServiceReconnection()
            .build()
        connect { query(); refreshOwned() }
        // Only checks whether "Ad choices" is needed in Settings (EU/UK). No ad loads until someone taps
        // "Watch an ad", and nothing ad-related starts for Pro.
        if (!Entitlements.pro) {
            val c = UserMessagingPlatform.getConsentInformation(app).also { consent = it }
            c.requestConsentInfoUpdate(activity, ConsentRequestParameters.Builder().build(), { }, { })
        }
    }

    private fun connect(then: () -> Unit) {
        val b = billing ?: return
        if (b.isReady) { then(); return }
        b.startConnection(object : BillingClientStateListener {
            override fun onBillingSetupFinished(r: BillingResult) { if (r.responseCode == BillingClient.BillingResponseCode.OK) then() }
            override fun onBillingServiceDisconnected() {}
        })
    }

    private fun query() {
        val products = ids.map { QueryProductDetailsParams.Product.newBuilder().setProductId(it).setProductType(BillingClient.ProductType.INAPP).build() }
        billing?.queryProductDetailsAsync(QueryProductDetailsParams.newBuilder().setProductList(products).build()) { r, result ->
            if (r.responseCode != BillingClient.BillingResponseCode.OK) return@queryProductDetailsAsync
            result.productDetailsList.forEach { d ->
                details[d.productId] = d
                d.oneTimePurchaseOfferDetails?.formattedPrice?.let { prices[d.productId] = it }
            }
        }
    }

    /** Reads what this Google account already owns: Pro after a reinstall, or a tip that wasn't finished. */
    private fun refreshOwned(after: ((Boolean) -> Unit)? = null) {
        billing?.queryPurchasesAsync(QueryPurchasesParams.newBuilder().setProductType(BillingClient.ProductType.INAPP).build()) { r, list ->
            if (r.responseCode != BillingClient.BillingResponseCode.OK) { after?.invoke(false); return@queryPurchasesAsync }
            val owned = list.any { Shop.PRO in it.products && it.purchaseState == Purchase.PurchaseState.PURCHASED }
            Entitlements.setPro(app, owned)
            list.forEach { handle(it, quiet = true) }
            after?.invoke(owned)
        }
    }

    private fun handle(p: Purchase) = handle(p, quiet = false)

    private fun handle(p: Purchase, quiet: Boolean) {
        if (p.purchaseState == Purchase.PurchaseState.PENDING) {
            if (!quiet) ShopUi.note = "Almost there" to "Your payment is still going through. Pro turns on as soon as it's done."
            return
        }
        if (p.purchaseState != Purchase.PurchaseState.PURCHASED) return
        if (Shop.PRO in p.products) {
            Entitlements.setPro(app, true)
            if (!p.isAcknowledged) billing?.acknowledgePurchase(AcknowledgePurchaseParams.newBuilder().setPurchaseToken(p.purchaseToken).build()) {}
            if (!quiet) { ShopUi.paywall = null; ShopUi.note = "You have Pro! 🎉" to "Thank you for supporting ScreenBee. Everything is unlocked, for good." }
        }
        Tip.entries.firstOrNull { it.id in p.products }?.let { tip ->
            // Tips can be given again, so each one is used up once it's counted.
            billing?.consumeAsync(ConsumeParams.newBuilder().setPurchaseToken(p.purchaseToken).build()) { _, _ -> }
            if (!quiet) ShopUi.note = "Thank you! ${tip.emoji}" to "The bee is doing a happy dance. Your tip keeps ScreenBee buzzing."
        }
    }

    private fun buy(activity: Activity, id: String) {
        connect {
            val d = details[id]
            if (d == null) {
                activity.runOnUiThread { Toast.makeText(activity, "Google Play isn't ready yet. Try again in a moment.", Toast.LENGTH_LONG).show() }
                query(); return@connect
            }
            val params = BillingFlowParams.newBuilder()
                .setProductDetailsParamsList(listOf(BillingFlowParams.ProductDetailsParams.newBuilder().setProductDetails(d).build())).build()
            activity.runOnUiThread { billing?.launchBillingFlow(activity, params) }
        }
    }

    override fun buyPro(activity: Activity) = buy(activity, Shop.PRO)
    override fun tip(activity: Activity, tip: Tip) = buy(activity, tip.id)

    override fun restore(activity: Activity) {
        connect {
            refreshOwned { owned ->
                activity.runOnUiThread {
                    if (owned) ShopUi.note = "You have Pro! 🎉" to "Found it. Everything is unlocked again."
                    else Toast.makeText(activity, "No Pro purchase on this Google account.", Toast.LENGTH_LONG).show()
                }
            }
        }
    }

    override fun price(id: String): String? = prices[id]

    // MARK: Rewarded ad

    private fun load(then: (() -> Unit)? = null) {
        if (rewarded != null) { then?.invoke(); return }
        if (loading) return
        loading = true
        RewardedAd.load(app, BuildConfig.ADMOB_REWARDED_ID, AdRequest.Builder().build(), object : RewardedAdLoadCallback() {
            override fun onAdLoaded(ad: RewardedAd) { loading = false; rewarded = ad; then?.invoke() }
            override fun onAdFailedToLoad(e: LoadAdError) { loading = false; then?.invoke() }
        })
    }

    override fun watchAd(activity: Activity, onDone: (Boolean) -> Unit) {
        val c = consent ?: UserMessagingPlatform.getConsentInformation(app).also { consent = it }
        c.requestConsentInfoUpdate(activity, ConsentRequestParameters.Builder().build(), {
            // Shows the consent form first if this person hasn't answered it yet (EU/UK).
            UserMessagingPlatform.loadAndShowConsentFormIfRequired(activity) { _ ->
                if (!c.canRequestAds()) { onDone(false); return@loadAndShowConsentFormIfRequired }
                if (!adsStarted) { adsStarted = true; MobileAds.initialize(app) {} }
                load { show(activity, onDone) }
            }
        }, { onDone(false) })
    }

    private fun show(activity: Activity, onDone: (Boolean) -> Unit) {
        val ad = rewarded
        if (ad == null) {
            Toast.makeText(activity, "No ad to show right now. Try again in a little while.", Toast.LENGTH_LONG).show()
            onDone(false); return
        }
        rewarded = null
        var earned = false
        ad.fullScreenContentCallback = object : FullScreenContentCallback() {
            override fun onAdDismissedFullScreenContent() { onDone(earned); load() }
            override fun onAdFailedToShowFullScreenContent(e: AdError) { onDone(false); load() }
        }
        ad.show(activity) { earned = true }
    }

    override val adChoicesNeeded: Boolean
        get() = consent?.privacyOptionsRequirementStatus == ConsentInformation.PrivacyOptionsRequirementStatus.REQUIRED

    override fun adChoices(activity: Activity) = UserMessagingPlatform.showPrivacyOptionsForm(activity) {}
}
