package app.mydiandian.widgets

import android.content.Context
import android.view.View
import android.widget.RemoteViews
import app.mydiandian.R
import java.time.LocalDate

/**
 * Widget 2, « Mes trackers »: the first four trackers and their week. A row
 * opens its tracker; the rest of the widget, the list.
 */
class TrackersWidget : BaseWidget() {
    override val kind = "trackers"
    override val defaultDp = 364 to 170

    override fun paint(ctx: Context, s: WidgetSummary?, chosen: String?, day: LocalDate, wPx: Int, hPx: Int, density: Float) =
        Painter.trackers(ctx, s, day, wPx, hPx, density)

    override fun describe(s: WidgetSummary, t: WidgetSummary.Tracker, day: LocalDate) = s.dayLabel(t, day)

    override fun dress(ctx: Context, views: RemoteViews, id: Int, s: WidgetSummary?, chosen: String?, day: LocalDate) {
        val list = Links.uri("list", kind)
        val listed = s?.listed.orEmpty()
        views.setContentDescription(R.id.image, when {
            s == null -> ctx.getString(R.string.widget_open)
            listed.isEmpty() -> s.words.text("noTracker")
            else -> s.format(s.words.text("dLong"), day)
        })
        views.setOnClickPendingIntent(R.id.image, Links.pending(ctx, id, 0, list))
        views.setViewVisibility(R.id.rows, if (listed.isEmpty()) View.GONE else View.VISIBLE)
        ROWS.forEachIndexed { i, row ->
            // Every row has its tap: a row without a tracker opens the list, as around it.
            val t = listed.getOrNull(i)
            views.setOnClickPendingIntent(row, Links.pending(ctx, id, i + 1, t?.let { Links.uri("today", kind, it.id) } ?: list))
            views.setContentDescription(row, if (s != null && t != null) s.dayLabel(t, day) else null)
        }
    }

    private companion object {
        val ROWS = listOf(R.id.row0, R.id.row1, R.id.row2, R.id.row3)
    }
}
