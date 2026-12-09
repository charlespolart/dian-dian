package app.mydiandian.widgets

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import org.json.JSONArray

/**
 * Cancels a reminder of flutter_local_notifications (23.x) without its
 * Dart (chantier 12, lot 2): the plugin's alarm — a broadcast of request
 * code [id] to its receiver — and its entry in the list it keeps to plan the
 * alarms again after a reboot. The rest of that list is left as it is.
 */
object ReminderCancel {
    const val RECEIVER = "com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver"
    /** The plugin's preferences, and their key: a JSON list of its notifications, each with its `id`. */
    const val CACHE = "scheduled_notifications"

    fun cancel(ctx: Context, id: Int) {
        val intent = Intent().setClassName(ctx, RECEIVER)
        PendingIntent.getBroadcast(ctx, id, intent, PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE)?.let {
            ctx.getSystemService(AlarmManager::class.java)?.cancel(it)
            it.cancel()
        }
        val prefs = ctx.getSharedPreferences(CACHE, Context.MODE_PRIVATE)
        val list = try {
            JSONArray(prefs.getString(CACHE, null) ?: return)
        } catch (e: Exception) {
            return
        }
        val kept = JSONArray()
        var removed = false
        for (i in 0 until list.length()) {
            val o = list.optJSONObject(i)
            if (!removed && o != null && o.optInt("id", Int.MIN_VALUE) == id) removed = true else kept.put(list.get(i))
        }
        if (removed) prefs.edit().putString(CACHE, kept.toString()).commit()
    }
}
