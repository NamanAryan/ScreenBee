package com.namanaryan.screenbee.plugins

import com.namanaryan.screenbee.core.Finish
import com.namanaryan.screenbee.core.FontFace
import com.namanaryan.screenbee.core.Setup
import com.namanaryan.screenbee.core.Theme
import org.json.JSONObject
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.RuntimeEnvironment

@RunWith(RobolectricTestRunner::class)
class PluginsTest {
    @Test fun kindsMatchTheIPhone() {
        // Stored in setups.json: never rename.
        assertEquals(listOf("countdown", "quote", "photos", "calendar", "clock", "weather", "steps"), Plugins.all.map { it.kind })
        assertNull(Plugins.info("timer"))
    }

    @Test fun defaultThemesMatchTheIPhone() {
        val t = Plugins.all.associate { it.kind to it.defaultTheme }
        assertEquals(Theme.HONEY, t["countdown"]); assertEquals(Theme.SAGE, t["quote"]); assertEquals(Theme.SKY, t["weather"])
        assertEquals(Theme.MINT, t["steps"]); assertEquals(Theme.PAPER, t["photos"]); assertEquals(Theme.PAPER, t["calendar"])
        assertEquals(Theme.PAPER, t["clock"])
    }

    @Test fun stepsHasSmallAndMediumOnly() {
        assertEquals(listOf(Family.SMALL, Family.MEDIUM), Plugins.info("steps")!!.families)
        assertTrue(Plugins.info("clock")!!.ticks)
    }

    @Test fun newSetupsAreHandDrawnWithDefaults() {
        for (info in Plugins.all) {
            val s = Plugins.newSetup(info.kind)
            assertEquals(info.kind, s.kind); assertEquals(info.title, s.name)
            assertEquals(info.defaultTheme, s.style.theme)
            assertEquals(Finish.SKETCH, s.style.finish); assertEquals(FontFace.HAND, s.style.typeface)
            assertTrue("${info.kind} id is an uppercase UUID", Regex("[0-9A-F-]{36}").matches(s.id))
        }
        assertTrue(Plugins.newSetup("weather").weather().spot.here)
        assertEquals(10_000, Plugins.newSetup("steps").steps().goal)
    }

    @Test fun newSetupsSurviveASave() {
        for (info in Plugins.all) {
            val s = Plugins.newSetup(info.kind)
            val back = Setup.from(JSONObject(s.toJson().toString()))!!
            assertEquals(s.id, back.id); assertEquals(s.style, back.style)
            assertTrue(info.kind, com.namanaryan.screenbee.Fixtures.sameJson(s.config, back.config))
        }
    }

    @Test fun idsAreUnique() {
        val ids = (1..50).map { Plugins.newSetup("quote").id }
        assertEquals(50, ids.toSet().size)
    }

    @Test fun samplesHaveContent() {
        val ctx = RuntimeEnvironment.getApplication()
        assertEquals("Goa trip", Plugins.sample(ctx, "countdown").countdown().title)
        assertEquals(6_240, Plugins.sample(ctx, "steps").steps().sample)
        assertTrue(Plugins.sample(ctx, "weather").weather().spot.here)
    }

    @Test fun familyForWidgetSize() {
        assertEquals(Family.SMALL, Family.of(150f, 150f))
        assertEquals(Family.MEDIUM, Family.of(320f, 150f))
        assertEquals(Family.LARGE, Family.of(320f, 380f))
    }

    @Test fun photoFilesListsBackgroundAndAlbum() {
        val s = Plugins.newSetup("photos").let {
            it.copy(style = it.style.copy(photo = "bg.jpg"), config = PhotoConfig(photos = listOf("a.jpg", "b.jpg")).json())
        }
        assertEquals(listOf("bg.jpg", "a.jpg", "b.jpg"), s.photoFiles())
        assertEquals(emptyList<String>(), Plugins.newSetup("steps").photoFiles())
    }
}
