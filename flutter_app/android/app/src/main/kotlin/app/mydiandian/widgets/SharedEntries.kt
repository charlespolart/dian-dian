package app.mydiandian.widgets

import android.content.Context

/**
 * The shared storage's entries (chantier 12, lot 2): home_widget's
 * preferences, where widget 5's receiver writes a gesture per entry. Dart
 * reads them by prefix and removes them once its copy holds them; home_widget
 * lists none and removes one key at a time.
 */
object SharedEntries {
    private fun prefs(ctx: Context) = ctx.getSharedPreferences(WidgetSummary.PREFS, Context.MODE_PRIVATE)

    /** The entries whose key starts with [prefix] and whose value is a string. */
    fun entries(ctx: Context, prefix: String): Map<String, String> = buildMap {
        for ((key, value) in prefs(ctx).all) {
            if (key.startsWith(prefix) && value is String) put(key, value)
        }
    }

    fun remove(ctx: Context, keys: List<String>) {
        if (keys.isEmpty()) return
        val edit = prefs(ctx).edit()
        keys.forEach { edit.remove(it) }
        edit.commit()
    }

    /** The running app's ear, set while its Flutter engine is attached. */
    @Volatile
    var listener: (() -> Unit)? = null

    /** A gesture was written: the app, if it runs, takes it now. */
    fun tellApp() {
        listener?.invoke()
    }
}
