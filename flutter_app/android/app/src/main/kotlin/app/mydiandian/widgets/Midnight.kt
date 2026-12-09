package app.mydiandian.widgets

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import java.time.ZonedDateTime

/**
 * The widgets show today: they are redrawn at the next local midnight,
 * when the phone next wakes (an inexact alarm, no permission), armed again
 * at each draw.
 */
object Midnight {
    const val ACTION = "app.mydiandian.widgets.MIDNIGHT"
    private const val WINDOW_MS = 15 * 60 * 1000L

    /** The next day's first instant where the phone is (midnight, or later where midnight is skipped). */
    fun next(now: ZonedDateTime): ZonedDateTime = now.toLocalDate().plusDays(1).atStartOfDay(now.zone)

    fun arm(ctx: Context) {
        val at = next(ZonedDateTime.now()).toInstant().toEpochMilli()
        ctx.getSystemService(AlarmManager::class.java)?.setWindow(AlarmManager.RTC, at, WINDOW_MS, pending(ctx))
    }

    fun cancel(ctx: Context) {
        ctx.getSystemService(AlarmManager::class.java)?.cancel(pending(ctx))
    }

    private fun pending(ctx: Context) = PendingIntent.getBroadcast(
        ctx, 0, Intent(ctx, TimeChangedReceiver::class.java).setAction(ACTION),
        PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT,
    )
}
