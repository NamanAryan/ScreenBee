package com.namanaryan.screenbee.core

import android.content.Context
import androidx.compose.runtime.mutableStateListOf
import org.json.JSONArray
import org.json.JSONObject
import java.io.File

/** All setups as one JSON file in the app's private folder; the widgets run in the same app, so they read it too. */
object SetupStore {
    private fun file(ctx: Context) = File(ctx.filesDir, "setups.json")

    fun load(ctx: Context): List<Setup> {
        val f = file(ctx)
        if (!f.exists()) return emptyList()
        return runCatching {
            JSONObject(f.readText()).optJSONArray("setups")?.objects()?.mapNotNull { Setup.from(it) }
        }.getOrNull() ?: run {
            // Keep an unreadable file aside instead of losing it.
            f.copyTo(File(ctx.filesDir, "setups.unreadable-${System.currentTimeMillis() / 1000}.json"), overwrite = true)
            emptyList()
        }
    }

    fun save(ctx: Context, setups: List<Setup>) {
        val o = JSONObject().put("version", 1).put("setups", JSONArray(setups.map { it.toJson() }))
        val tmp = File(ctx.filesDir, "setups.json.tmp")
        tmp.writeText(o.toString(2))
        tmp.renameTo(file(ctx))
    }

    fun find(ctx: Context, id: String?): Setup? = id?.let { i -> load(ctx).firstOrNull { it.id == i } }
}

/** Which setup each placed widget shows (picked when it was added, or later from its settings). */
object WidgetLinks {
    private fun prefs(ctx: Context) = ctx.getSharedPreferences("links", Context.MODE_PRIVATE)
    fun get(ctx: Context, widgetId: Int): String? = prefs(ctx).getString("w$widgetId", null)
    fun set(ctx: Context, widgetId: Int, setupId: String) = prefs(ctx).edit().putString("w$widgetId", setupId).apply()
    fun remove(ctx: Context, widgetId: Int) = prefs(ctx).edit().remove("w$widgetId").apply()

    /** The linked setup, or the first of that kind when the link is missing or deleted. */
    fun resolve(ctx: Context, widgetId: Int, kind: String): Setup? {
        val all = SetupStore.load(ctx).filter { it.kind == kind }
        return all.firstOrNull { it.id == get(ctx, widgetId) } ?: all.firstOrNull()
    }
}

/** The app's list of setups, observed by the screens. */
class Library(private val ctx: Context) {
    val setups = mutableStateListOf<Setup>().apply { addAll(SetupStore.load(ctx)) }

    fun reload() {
        setups.clear(); setups.addAll(SetupStore.load(ctx))
    }

    fun save(setup: Setup) {
        val s = setup.copy(updatedAt = Dates.nowRef())
        val i = setups.indexOfFirst { it.id == s.id }
        if (i >= 0) setups[i] = s else setups.add(s)
        persist()
    }

    fun delete(id: String) {
        setups.removeAll { it.id == id }
        persist()
    }

    fun duplicate(setup: Setup) {
        save(setup.copy(id = java.util.UUID.randomUUID().toString().uppercase(), name = "${setup.name} copy",
            createdAt = Dates.nowRef()))
    }

    private fun persist() {
        SetupStore.save(ctx, setups.toList())
        com.namanaryan.screenbee.widget.Refresh.all(ctx)
    }
}
