package app.mydiandian.widgets

import android.content.Context
import java.time.LocalDate

/** Widget 3, « Le mois »: one tracker's current month. */
class MonthWidget : BaseWidget() {
    override val kind = "month"
    override val defaultDp = 170 to 170

    override fun paint(ctx: Context, s: WidgetSummary?, chosen: String?, day: LocalDate, wPx: Int, hPx: Int, density: Float) =
        Painter.month(ctx, s, chosen, day, wPx, hPx, density)

    override fun describe(s: WidgetSummary, t: WidgetSummary.Tracker, day: LocalDate) = s.monthLabel(t, day)
}
