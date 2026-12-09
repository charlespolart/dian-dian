package app.mydiandian.widgets

import android.content.Context

/** The tracker each widget shows, chosen in [ChooseTrackerActivity]; none: the first open one. */
object Choice {
    const val PREFS = "DianDianWidgets"

    private fun key(id: Int) = "tracker_$id"

    fun get(ctx: Context, id: Int): String? = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(key(id), null)

    fun set(ctx: Context, id: Int, trackerId: String) {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit().putString(key(id), trackerId).apply()
    }

    fun forget(ctx: Context, ids: IntArray) {
        val prefs = ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).edit()
        for (id in ids) prefs.remove(key(id))
        prefs.apply()
    }
}
