package com.namanaryan.screenbee.shop

import com.namanaryan.screenbee.core.Background
import com.namanaryan.screenbee.core.Finish
import com.namanaryan.screenbee.core.FontFace
import com.namanaryan.screenbee.core.SetupStyle
import com.namanaryan.screenbee.core.Theme
import com.namanaryan.screenbee.plugins.Plugins
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner

@RunWith(RobolectricTestRunner::class)
class GateTest {
    @Test fun halfTheColourModesAreFree() {
        assertEquals(7, Gate.freeThemes.size)
        assertEquals(Theme.entries.size, Gate.freeThemes.size * 2)
    }

    @Test fun everyWidgetsDefaultLookIsFree() {
        Plugins.all.forEach { info ->
            val st = Plugins.newSetup(info.kind).style
            assertTrue(info.kind, Gate.themeAllowed(st.theme, null, styles = false))
            assertTrue(info.kind, Gate.fontAllowed(st.typeface, null, styles = false))
            assertTrue(info.kind, Gate.backgroundAllowed(st.background, null, styles = false))
        }
        // Switching to the Clean look picks its default font, which is free too.
        assertTrue(Gate.fontAllowed(FontFace.options(Finish.CLEAN).first(), null, false))
    }

    @Test fun proStylesNeedProOrATrial() {
        assertFalse(Gate.themeAllowed(Theme.NAVY, null, styles = false))
        assertFalse(Gate.fontAllowed(FontFace.PENCIL, null, styles = false))
        assertFalse(Gate.backgroundAllowed(Background.PHOTO, null, styles = false))
        assertFalse(Gate.backgroundAllowed(Background.GRADIENT, null, styles = false))
        assertTrue(Gate.themeAllowed(Theme.NAVY, null, styles = true))
        assertTrue(Gate.fontAllowed(FontFace.PENCIL, null, styles = true))
        assertTrue(Gate.backgroundAllowed(Background.PHOTO, null, styles = true))
    }

    @Test fun aSetupKeepsWhatItAlreadyHas() {
        // Made on iPhone, during a trial, or before Pro existed: still allowed when editing.
        val had = SetupStyle(theme = Theme.NAVY, background = Background.GRADIENT, typeface = FontFace.SCRIBBLE)
        assertTrue(Gate.themeAllowed(Theme.NAVY, had, styles = false))
        assertTrue(Gate.backgroundAllowed(Background.GRADIENT, had, styles = false))
        assertTrue(Gate.fontAllowed(FontFace.SCRIBBLE, had, styles = false))
        // …but not other Pro picks.
        assertFalse(Gate.themeAllowed(Theme.COCOA, had, styles = false))
        assertFalse(Gate.backgroundAllowed(Background.PHOTO, had, styles = false))
    }

    @Test fun threeFreeSetups() {
        assertTrue(Gate.canAddSetup(0, unlimited = false))
        assertTrue(Gate.canAddSetup(2, unlimited = false))
        assertFalse(Gate.canAddSetup(3, unlimited = false))
        // Already past the limit (backup, iPhone import): can't add more, nothing is removed.
        assertFalse(Gate.canAddSetup(9, unlimited = false))
        assertTrue(Gate.canAddSetup(50, unlimited = true))
    }

    @Test fun stepsIsPro() {
        assertTrue(Gate.kindLocked("steps", pro = false))
        assertFalse(Gate.kindLocked("steps", pro = true))
        listOf("countdown", "quote", "photos", "calendar", "clock", "weather").forEach { assertFalse(it, Gate.kindLocked(it, pro = false)) }
    }

    @Test fun trialLastsADay() {
        val start = 1_000_000L
        val until = start + Gate.TRIAL_MS
        assertTrue(Gate.trialActive(until, start))
        assertTrue(Gate.trialActive(until, until - 1))
        assertFalse(Gate.trialActive(until, until))
        assertFalse(Gate.trialActive(0L, start))
        assertEquals(24L * 3600 * 1000, Gate.TRIAL_MS)
    }
}
