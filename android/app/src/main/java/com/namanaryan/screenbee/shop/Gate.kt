package com.namanaryan.screenbee.shop

import com.namanaryan.screenbee.core.Background
import com.namanaryan.screenbee.core.FontFace
import com.namanaryan.screenbee.core.SetupStyle
import com.namanaryan.screenbee.core.Theme

/**
 * What's free and what needs ScreenBee Pro (Google Play version only). Plain rules, so they're easy to test.
 *
 * Nothing already made is ever taken away: a setup keeps whatever it had when it was opened, and setups above
 * the free limit keep working. Only new picks of Pro things ask for Pro.
 */
object Gate {
    const val FREE_SETUPS = 3
    const val TRIAL_MS = 24L * 60 * 60 * 1000

    /** Half the colour modes, including every widget's default. */
    val freeThemes = setOf(Theme.AUTO, Theme.PAPER, Theme.INK, Theme.HONEY, Theme.SAGE, Theme.SKY, Theme.MINT)
    /** The default font of each look. */
    val freeFonts = setOf(FontFace.HAND, FontFace.SYSTEM)
    val freeBackgrounds = setOf(Background.SOLID)
    val proKinds = setOf("steps")

    fun trialActive(trialUntil: Long, now: Long) = now < trialUntil
    fun canAddSetup(count: Int, unlimited: Boolean) = unlimited || count < FREE_SETUPS
    fun kindLocked(kind: String, pro: Boolean) = !pro && kind in proKinds

    /** `styles`: Pro or a trial is on. `had`: the setup's style when it was opened (null for a new setup). */
    fun themeAllowed(t: Theme, had: SetupStyle?, styles: Boolean) = styles || t in freeThemes || had?.theme == t
    fun fontAllowed(f: FontFace, had: SetupStyle?, styles: Boolean) = styles || f in freeFonts || had?.typeface == f
    fun backgroundAllowed(b: Background, had: SetupStyle?, styles: Boolean) = styles || b in freeBackgrounds || had?.background == b
}
