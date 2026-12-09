package app.mydiandian.widgets

import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.res.Configuration
import android.graphics.Bitmap
import android.net.Uri
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import app.mydiandian.R
import java.time.LocalDate

/**
 * A home-screen widget (chantier 12): the summary the app wrote, drawn into
 * one image at the widget's size, a tap that opens the app where it should,
 * and what TalkBack reads. Redrawn when the app writes, when resized, at
 * midnight and when the clock, the time zone or the language changes.
 */
abstract class BaseWidget : AppWidgetProvider() {
    /** The widget's kind in its links and events: today, trackers, month, year, color. */
    abstract val kind: String

    /** Its size before the launcher says, in dp (the iPhone mock-up's). */
    abstract val defaultDp: Pair<Int, Int>

    /** Its layout: the image and its tap zones. */
    open val layout: Int = R.layout.widget_image

    abstract fun paint(ctx: Context, s: WidgetSummary?, chosen: String?, day: LocalDate, wPx: Int, hPx: Int, density: Float): Bitmap

    /** What TalkBack reads for the shown tracker. */
    abstract fun describe(s: WidgetSummary, t: WidgetSummary.Tracker, day: LocalDate): String

    /** What a tap on the widget opens; null: the app, as from its icon. */
    open fun link(t: WidgetSummary.Tracker?): Uri? = t?.let { Links.uri(kind, kind, it.id) }

    /** The widget's image description and its rows (widget 2); the others show one tracker. */
    open fun dress(ctx: Context, views: RemoteViews, id: Int, s: WidgetSummary?, chosen: String?, day: LocalDate) {
        val t = s?.tracker(chosen)
        views.setContentDescription(R.id.image, when {
            s == null -> ctx.getString(R.string.widget_open)
            t == null -> s.words.text("noTracker")
            else -> describe(s, t, day)
        })
        views.setOnClickPendingIntent(R.id.image, Links.pending(ctx, id, 0, link(t)))
        views.setViewVisibility(R.id.rows, View.GONE)
    }

    override fun onUpdate(ctx: Context, mgr: AppWidgetManager, ids: IntArray) {
        for (id in ids) draw(ctx, mgr, id)
    }

    override fun onAppWidgetOptionsChanged(ctx: Context, mgr: AppWidgetManager, id: Int, options: Bundle?) {
        draw(ctx, mgr, id)
    }

    override fun onDeleted(ctx: Context, ids: IntArray) {
        Choice.forget(ctx, ids)
    }

    override fun onDisabled(ctx: Context) {
        val mgr = AppWidgetManager.getInstance(ctx)
        if (KINDS.all { mgr.getAppWidgetIds(ComponentName(ctx, it)).isEmpty() }) Midnight.cancel(ctx)
    }

    fun draw(ctx: Context, mgr: AppWidgetManager, id: Int) {
        val s = WidgetSummary.load(ctx)
        val chosen = Choice.get(ctx, id)
        val day = WidgetSummary.today()
        val dm = ctx.resources.displayMetrics
        val landscape = ctx.resources.configuration.orientation == Configuration.ORIENTATION_LANDSCAPE
        val info = mgr.getAppWidgetInfo(id)
        val (w, h) = Sizes.of(mgr.getAppWidgetOptions(id) ?: Bundle(), landscape, info?.let { it.minWidth to it.minHeight }, dm.density, defaultDp)
        val f = Sizes.fit(w, h, dm.widthPixels.toLong() * dm.heightPixels * 6)
        val views = RemoteViews(ctx.packageName, layout)
        views.setImageViewBitmap(R.id.image, paint(ctx, s, chosen, day, (w * f).toInt(), (h * f).toInt(), dm.density * f))
        dress(ctx, views, id, s, chosen, day)
        mgr.updateAppWidget(id, views)
        Midnight.arm(ctx)
    }

    companion object {
        val KINDS = listOf(TodayWidget::class.java, TrackersWidget::class.java, MonthWidget::class.java, YearWidget::class.java, ColorWidget::class.java)

        /** Draws the widget [id], whatever its kind (the picker's). */
        fun update(ctx: Context, mgr: AppWidgetManager, id: Int) {
            val kind = KINDS.firstOrNull { id in mgr.getAppWidgetIds(ComponentName(ctx, it)) } ?: return
            kind.getDeclaredConstructor().newInstance().draw(ctx, mgr, id)
        }

        /** Draws every widget of every kind. */
        fun updateAll(ctx: Context) {
            val mgr = AppWidgetManager.getInstance(ctx)
            for (kind in KINDS) {
                val ids = mgr.getAppWidgetIds(ComponentName(ctx, kind))
                if (ids.isNotEmpty()) kind.getDeclaredConstructor().newInstance().onUpdate(ctx, mgr, ids)
            }
        }
    }
}
