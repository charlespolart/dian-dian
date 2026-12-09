package app.mydiandian.widgets

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.view.View
import android.widget.RemoteViews
import app.mydiandian.R
import java.time.LocalDate

/**
 * Widget 5, « Colorier sans ouvrir » (chantier 12, lot 2): a tracker's day
 * on the left, its legend's colours on the right; a colour's zone sends
 * [ColorReceiver] the tap, which colours the day the image was drawn for
 * without opening the app. Up to five colours; more: the first four and
 * « … », which opens the day in the app. The rest opens the tracker's today.
 */
class ColorWidget : BaseWidget() {
    override val kind = "color"
    override val defaultDp = 364 to 170
    override val layout = R.layout.widget_color

    override fun paint(ctx: Context, s: WidgetSummary?, chosen: String?, day: LocalDate, wPx: Int, hPx: Int, density: Float) =
        Painter.color(ctx, s, chosen, day, wPx, hPx, density)

    override fun describe(s: WidgetSummary, t: WidgetSummary.Tracker, day: LocalDate) = s.dayLabel(t, day)

    override fun link(t: WidgetSummary.Tracker?) = t?.let { Links.uri("today", kind, it.id) }

    override fun dress(ctx: Context, views: RemoteViews, id: Int, s: WidgetSummary?, chosen: String?, day: LocalDate) {
        super.dress(ctx, views, id, s, chosen, day)
        val t = s?.tracker(chosen)
        val buttons = t?.let(::buttons).orEmpty()
        val current = t?.color(day)?.let { t.colors[it].hex }
        val noted = t?.index(day)?.let { it in t.noted } ?: false
        SLOTS.forEachIndexed { i, slot ->
            // A zone past the legend stays in its place, invisible: the image takes its taps.
            if (s == null || t == null || i >= buttons.size) {
                views.setViewVisibility(slot, View.INVISIBLE)
                views.setContentDescription(slot, null)
                return@forEachIndexed
            }
            views.setViewVisibility(slot, View.VISIBLE)
            val colour = buttons[i]
            val dayLink = Links.uri("day", kind, t.id)
            if (colour == null) {
                views.setOnClickPendingIntent(slot, Links.pending(ctx, id, i + 1, dayLink))
                views.setContentDescription(slot, s.words.text("a11yMore"))
                return@forEachIndexed
            }
            val picked = current != null && current.equals(colour.hex, ignoreCase = true)
            // Clearing a day with a comment would lose it: the app decides.
            views.setOnClickPendingIntent(slot, if (picked && noted) Links.pending(ctx, id, i + 1, dayLink) else tap(ctx, id, i, t, colour, day))
            views.setContentDescription(slot, speech(s, colour, i, picked))
        }
    }

    private fun tap(ctx: Context, id: Int, slot: Int, t: WidgetSummary.Tracker, colour: WidgetSummary.Colour, day: LocalDate): PendingIntent {
        val intent = Intent(ctx, ColorReceiver::class.java)
            .putExtra(ColorReceiver.TRACKER, t.id).putExtra(ColorReceiver.LEGEND, colour.id ?: "").putExtra(ColorReceiver.DAY, day.toString())
        return PendingIntent.getBroadcast(ctx, id * 8 + 1 + slot, intent, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
    }

    /** « Colorier : Repos » / « Séance, choisi »; a colour without a label is « Couleur 3 ». */
    private fun speech(s: WidgetSummary, colour: WidgetSummary.Colour, n: Int, picked: Boolean): String {
        val label = colour.l.ifEmpty { s.words.text("colourN").replace("{n}", (n + 1).toString()) }
        return s.words.text(if (picked) "a11yPicked" else "a11yPick").replace("{label}", label)
    }

    companion object {
        const val MAX_BUTTONS = 5
        val SLOTS = listOf(R.id.slot0, R.id.slot1, R.id.slot2, R.id.slot3, R.id.slot4)

        /** The buttons: the legend's colours, up to five; more, the first four and « … » (null). */
        fun buttons(t: WidgetSummary.Tracker): List<WidgetSummary.Colour?> =
            if (t.legend.size > MAX_BUTTONS) t.legend.take(MAX_BUTTONS - 1) + listOf(null) else t.legend
    }
}
