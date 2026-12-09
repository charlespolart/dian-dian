package app.mydiandian.widgets

import android.content.Context
import java.time.LocalDate

/** Widget 4, « L'année »: one tracker's whole year. */
class YearWidget : BaseWidget() {
    override val kind = "year"
    override val defaultDp = 364 to 382

    override fun paint(ctx: Context, s: WidgetSummary?, chosen: String?, day: LocalDate, wPx: Int, hPx: Int, density: Float) =
        Painter.year(ctx, s, chosen, day, wPx, hPx, density)

    override fun describe(s: WidgetSummary, t: WidgetSummary.Tracker, day: LocalDate) = s.yearLabel(t, day)
}
