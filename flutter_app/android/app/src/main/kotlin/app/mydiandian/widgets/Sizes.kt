package app.mydiandian.widgets

import android.appwidget.AppWidgetManager
import android.os.Bundle
import kotlin.math.roundToInt
import kotlin.math.sqrt

/** A widget's size in pixels, and the density a bitmap of it can be drawn at. */
object Sizes {
    /**
     * The launcher's size for the widget: in portrait its min width × max
     * height, in landscape its max width × min height (dp); before it says
     * (first update), the provider's minimum ([infoPx]), else [defaultDp] (A4).
     */
    fun of(options: Bundle, landscape: Boolean, infoPx: Pair<Int, Int>?, density: Float, defaultDp: Pair<Int, Int>): Pair<Int, Int> {
        val w = options.getInt(if (landscape) AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH else AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
        val h = options.getInt(if (landscape) AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT else AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT)
        if (w > 0 && h > 0) return (w * density).roundToInt() to (h * density).roundToInt()
        if (infoPx != null && infoPx.first > 0 && infoPx.second > 0) return infoPx
        return (defaultDp.first * density).roundToInt() to (defaultDp.second * density).roundToInt()
    }

    /**
     * The factor that keeps a bitmap of [wPx] × [hPx] within [maxBytes] —
     * a widget's images may not weigh more than 1.5 screens.
     */
    fun fit(wPx: Int, hPx: Int, maxBytes: Long): Float {
        val bytes = wPx.toLong() * hPx * 4
        return if (bytes <= maxBytes) 1f else sqrt(maxBytes.toDouble() / bytes).toFloat() * 0.99f
    }
}
