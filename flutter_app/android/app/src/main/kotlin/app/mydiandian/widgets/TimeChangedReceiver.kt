package app.mydiandian.widgets

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/**
 * Midnight, the clock set, the time zone or the language changed (plan
 * amendment A15): today, or the « Ouvrez Dian Dian » text, may have changed —
 * the four kinds are redrawn.
 */
class TimeChangedReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        BaseWidget.updateAll(ctx)
    }
}
