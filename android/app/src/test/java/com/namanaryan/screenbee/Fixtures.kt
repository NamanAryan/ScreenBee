package com.namanaryan.screenbee

import com.namanaryan.screenbee.core.Setup
import com.namanaryan.screenbee.core.objects
import org.json.JSONArray
import org.json.JSONObject

/** Test files under src/test/resources, shaped like the iPhone app's setups.json. */
object Fixtures {
    fun text(path: String): String =
        requireNotNull(javaClass.classLoader?.getResource(path)) { "missing fixture $path" }.readText()

    fun setups(path: String): List<Setup> =
        JSONObject(text(path)).getJSONArray("setups").objects().mapNotNull { Setup.from(it) }

    fun setup(kind: String): Setup = setups("fixtures/ios-setups.json").first { it.kind == kind }

    /** Same JSON values, ignoring key order and 1 vs 1.0. */
    fun sameJson(a: Any?, b: Any?): Boolean = when {
        a is JSONObject && b is JSONObject ->
            a.keys().asSequence().toSet() == b.keys().asSequence().toSet() && a.keys().asSequence().all { sameJson(a.opt(it), b.opt(it)) }
        a is JSONArray && b is JSONArray -> a.length() == b.length() && (0 until a.length()).all { sameJson(a.opt(it), b.opt(it)) }
        a is Number && b is Number -> a.toDouble() == b.toDouble()
        else -> a == b
    }
}
