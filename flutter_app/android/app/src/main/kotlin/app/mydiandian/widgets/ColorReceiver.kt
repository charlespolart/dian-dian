package app.mydiandian.widgets

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import java.time.LocalDate

/**
 * A tap on one of widget 5's colours (chantier 12, lot 2): the gesture
 * written natively, every widget redrawn with it, and the app told when it
 * runs (it takes the gesture into its copy). No Dart runs here.
 */
class ColorReceiver : BroadcastReceiver() {
    override fun onReceive(ctx: Context, intent: Intent) {
        val tracker = intent.getStringExtra(TRACKER)
        val legend = intent.getStringExtra(LEGEND)
        val day = intent.getStringExtra(DAY)?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
        val written = tracker != null && legend != null && day != null && Gestures.tap(ctx, tracker, legend, day)
        // Redrawn even without a gesture: a day gone by shows today again.
        BaseWidget.updateAll(ctx)
        if (written) SharedEntries.tellApp()
    }

    companion object {
        const val TRACKER = "tracker"
        const val LEGEND = "legend"
        /** The day the widget showed when tapped (`YYYY-MM-DD`). */
        const val DAY = "day"
    }
}
