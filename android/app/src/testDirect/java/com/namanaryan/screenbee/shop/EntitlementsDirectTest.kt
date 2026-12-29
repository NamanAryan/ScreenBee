package com.namanaryan.screenbee.shop

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment

/** The free APK from GitHub: everything is unlocked and nothing is sold. */
@RunWith(RobolectricTestRunner::class)
class EntitlementsDirectTest {
    @Test fun everythingUnlocked() {
        Entitlements.load(RuntimeEnvironment.getApplication())
        assertFalse(Shop.current.sellsPro)
        assertFalse(Shop.current.adChoicesNeeded)
        assertTrue(Entitlements.styles); assertTrue(Entitlements.unlimited)
    }
}
