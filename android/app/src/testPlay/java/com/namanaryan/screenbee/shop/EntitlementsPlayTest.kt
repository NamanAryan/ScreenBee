package com.namanaryan.screenbee.shop

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment

/** Google Play build: Pro and the trial decide what's unlocked, and both survive a restart. */
@RunWith(RobolectricTestRunner::class)
class EntitlementsPlayTest {
    private val ctx get() = RuntimeEnvironment.getApplication()

    @Before fun reset() {
        ctx.getSharedPreferences("shop", 0).edit().clear().commit()
        Entitlements.load(ctx)
    }

    @Test fun freeByDefault() {
        assertTrue(Shop.current.sellsPro)
        assertFalse(Entitlements.pro); assertFalse(Entitlements.styles); assertFalse(Entitlements.unlimited)
    }

    @Test fun proUnlocksEverythingAndIsRemembered() {
        Entitlements.setPro(ctx, true)
        assertTrue(Entitlements.styles); assertTrue(Entitlements.unlimited)
        Entitlements.load(ctx)
        assertTrue(Entitlements.pro)
    }

    @Test fun trialUnlocksStylesOnlyForADay() {
        Entitlements.startTrial(ctx)
        assertTrue(Entitlements.styles)
        assertFalse(Entitlements.unlimited)
        Entitlements.load(ctx)
        assertTrue(Entitlements.styles)
        Entitlements.startTrial(ctx, now = System.currentTimeMillis() - Gate.TRIAL_MS - 1)
        assertFalse(Entitlements.styles)
    }
}
