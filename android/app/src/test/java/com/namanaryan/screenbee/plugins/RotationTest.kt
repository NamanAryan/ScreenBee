package com.namanaryan.screenbee.plugins

import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import java.util.Calendar
import java.util.TimeZone

/** Which quote or photo shows when. (Robolectric only because Rotation holds an org.json object.) */
@RunWith(RobolectricTestRunner::class)
class RotationTest {
    private val minute = 60_000L
    private val hour = 60 * minute
    private lateinit var zone: TimeZone

    @Before fun pin() { zone = TimeZone.getDefault(); TimeZone.setDefault(TimeZone.getTimeZone("UTC")) }
    @After fun restore() = TimeZone.setDefault(zone)

    private fun at(y: Int, m: Int, d: Int, h: Int, min: Int = 0): Long =
        Calendar.getInstance().apply { clear(); set(y, m - 1, d, h, min) }.timeInMillis

    @Test fun oneItemNeverChanges() {
        assertEquals(0 to Long.MAX_VALUE, Rotation().pick(1, 123_456_789L, 7))
        assertEquals(0 to Long.MAX_VALUE, Rotation().pick(0, 123_456_789L, 7))
    }

    @Test fun intervalStepsThroughInOrder() {
        val r = Rotation(mode = Rotation.Mode.INTERVAL, minutes = 60)
        val (i, next) = r.pick(3, 2 * hour + 30 * minute, 0)
        assertEquals(2, i); assertEquals(3 * hour, next)
        assertEquals(0, r.pick(3, 3 * hour, 0).first)
        assertEquals(1, r.pick(3, 4 * hour + 59 * minute, 0).first)
    }

    @Test fun intervalOfZeroMinutesIsTreatedAsOne() {
        val (_, next) = Rotation(minutes = 0).pick(3, 10 * minute + 5_000, 0)
        assertEquals(11 * minute, next)
    }

    @Test fun manualMovesOnlyWithTaps() {
        val r = Rotation(mode = Rotation.Mode.MANUAL)
        assertEquals(0 to Long.MAX_VALUE, r.pick(4, 1_000_000L, 0, tapCount = 0))
        assertEquals(3, r.pick(4, 9_000_000_000L, 0, tapCount = 3).first)
        assertEquals(1, r.pick(4, 1_000_000L, 0, tapCount = 5).first)
    }

    @Test fun dailyChangesAtTheSetTime() {
        val r = Rotation(mode = Rotation.Mode.DAILY, dailyMinute = 8 * 60 + 30)
        val before = r.pick(5, at(2026, 3, 10, 7), 0)
        assertEquals(at(2026, 3, 10, 8, 30), before.second)
        val after = r.pick(5, at(2026, 3, 10, 9), 0)
        assertEquals(at(2026, 3, 11, 8, 30), after.second)
        assertEquals((before.first + 1) % 5, after.first)
        assertEquals(after.first, r.pick(5, at(2026, 3, 11, 8, 29), 0).first)
    }

    @Test fun shuffleShowsEachOnceBeforeRepeating() {
        val r = Rotation(mode = Rotation.Mode.INTERVAL, minutes = 1, order = Rotation.Order.SHUFFLED)
        val n = 6
        for (round in 0 until 5) {
            val seen = (0 until n).map { r.pick(n, (round * n + it) * minute, 42).first }
            assertEquals("round $round", (0 until n).toSet(), seen.toSet())
        }
    }

    @Test fun sameSeedSameAnswer() {
        for (order in Rotation.Order.entries) {
            val r = Rotation(order = order)
            assertEquals(r.pick(9, 5 * hour, 11), r.pick(9, 5 * hour, 11))
        }
    }

    @Test fun nextChangeIsAlwaysLater() {
        val modes = listOf(
            Rotation(mode = Rotation.Mode.INTERVAL, minutes = 15),
            Rotation(mode = Rotation.Mode.RANDOM, randomMin = 15, randomMax = 120),
            Rotation(mode = Rotation.Mode.RANDOM, randomMin = 120, randomMax = 15),
            Rotation(mode = Rotation.Mode.DAILY, dailyMinute = 0),
        )
        val start = at(2026, 1, 1, 0)
        for (r in modes) {
            var now = start
            while (now < start + 3 * 24 * hour) {
                val (i, next) = r.pick(7, now, 3)
                assertTrue("${r.mode} index $i", i in 0 until 7)
                assertTrue("${r.mode} at $now next $next", next > now)
                now += 7 * minute
            }
        }
    }

    @Test fun randomOrderStaysInRange() {
        val r = Rotation(order = Rotation.Order.RANDOM, minutes = 5)
        val seen = (0 until 200).map { r.pick(4, it * 5 * minute, 1).first }.toSet()
        assertEquals((0 until 4).toSet(), seen)
    }
}
