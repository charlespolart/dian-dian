package app.mydiandian.widgets

import android.content.Context
import java.time.LocalDate

/** Widget 1, « Aujourd'hui »: one tracker's day in big, and its week. */
class TodayWidget : BaseWidget() {
    override val kind = "today"
    override val defaultDp = 170 to 170

    override fun paint(ctx: Context, s: WidgetSummary?, chosen: String?, day: LocalDate, wPx: Int, hPx: Int, density: Float) =
        Painter.today(ctx, s, chosen, day, wPx, hPx, density)

    override fun describe(s: WidgetSummary, t: WidgetSummary.Tracker, day: LocalDate) = s.dayLabel(t, day)
}
