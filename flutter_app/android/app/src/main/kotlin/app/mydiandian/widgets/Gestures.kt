package app.mydiandian.widgets

import android.content.Context
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit
import java.util.UUID

/**
 * The gestures made on widget 5 (chantier 12, lot 2, spec « Le chemin du
 * geste »): one entry per gesture in home_widget's preferences,
 * `dd_widget_gesture.<id>`, laid over the app's summary at every load until
 * the app takes them into its copy and removes them. The widgets never
 * write the summary. As iOS's Gestures.swift.
 */
object Gestures {
    const val PREFIX = "dd_widget_gesture."
    const val REMINDERS = "dd_widget_reminders"
    const val CANCELLED = "dd_widget_cancelled."

    /** A gesture: [c] the colour set, null the day cleared; [before] what the widget showed. */
    class Entry(
        val id: String, val account: String, val tracker: String, val day: String,
        val c: String?, val l: String?, val before: String?, val noted: Boolean, val t: Long,
    ) {
        // The nulls written as nulls: the app reads `before` and `c` as keys.
        fun json(): String = JSONObject()
            .put("id", id).put("account", account).put("tracker", tracker).put("day", day)
            .put("c", c ?: JSONObject.NULL).put("l", l ?: JSONObject.NULL).put("before", before ?: JSONObject.NULL)
            .put("noted", noted).put("t", t)
            .toString()

        companion object {
            /** An entry; null when unreadable (the app removes those). */
            fun parse(json: String): Entry? = try {
                val o = JSONObject(json)
                fun text(k: String) = if (o.isNull(k)) null else o.getString(k)
                Entry(
                    o.getString("id"), o.getString("account"), o.getString("tracker"), o.getString("day"),
                    text("c"), text("l"), text("before"), o.getBoolean("noted"), o.getLong("t"),
                )
            } catch (e: Exception) {
                null
            }
        }
    }

    /** The queue, oldest first; unreadable entries left out. */
    fun entries(ctx: Context): List<Entry> =
        SharedEntries.entries(ctx, PREFIX).values.mapNotNull(Entry::parse).sortedWith(compareBy({ it.t }, { it.id }))

    private fun prefs(ctx: Context) = ctx.getSharedPreferences(WidgetSummary.PREFS, Context.MODE_PRIVATE)

    /**
     * A tap on the colour [legend] of [tracker] for [day], the day the
     * widget showed. Decided now, from the summary and the queue, never from
     * what the button showed when drawn: the day's colour clears it, except
     * a day with a comment (nothing then: the button opens the app);
     * another colour replaces it. A shown day older than yesterday, or after
     * today, colours nothing. True when a gesture was written; then, if it
     * set a colour, the reminders it made pointless are cancelled.
     */
    fun tap(
        ctx: Context, tracker: String, legend: String, day: LocalDate, now: Instant = Instant.now(), zone: ZoneId = ZoneId.systemDefault(),
        cancel: (Int) -> Unit = { ReminderCancel.cancel(ctx, it) },
    ): Boolean {
        val summary = WidgetSummary.load(ctx) ?: return false
        val account = summary.account ?: return false
        val t = summary.trackers.firstOrNull { it.id == tracker } ?: return false
        val colour = t.legend.firstOrNull { it.id == legend } ?: return false
        val i = t.index(day) ?: return false
        val back = ChronoUnit.DAYS.between(day, WidgetSummary.today(now, zone))
        if (back != 0L && back != 1L) return false
        val before = t.color(day)?.let { t.colors[it].hex }
        val noted = i in t.noted
        val clears = before != null && before.equals(colour.hex, ignoreCase = true)
        if (clears && noted) return false
        // After every entry already queued, even with the clock moved back:
        // the queue's order is the order the taps were decided in (as iOS).
        val stamp = maxOf(now.toEpochMilli(), (entries(ctx).maxOfOrNull { it.t } ?: Long.MIN_VALUE) + 1)
        val entry = Entry(
            UUID.randomUUID().toString().lowercase(), account, tracker, day.toString(),
            if (clears) null else colour.hex, if (clears) null else colour.id, before, noted, stamp,
        )
        prefs(ctx).edit().putString(PREFIX + entry.id, entry.json()).commit()
        if (!clears) cancelReminders(ctx, account, day, now, cancel)
        return true
    }

    /**
     * The plan's reminders of [day] whose trackers are all coloured now, and
     * the last message: cancelled once each, noted for the app.
     */
    private fun cancelReminders(ctx: Context, account: String, day: LocalDate, now: Instant, cancel: (Int) -> Unit) {
        val prefs = prefs(ctx)
        val plan = try {
            JSONObject(prefs.getString(REMINDERS, null) ?: return)
        } catch (e: Exception) {
            return
        }
        if (plan.optString("account") != account) return
        val summary = WidgetSummary.load(ctx) ?: return
        val items = plan.optJSONArray("items") ?: return
        for (k in 0 until items.length()) {
            val item = items.optJSONObject(k) ?: continue
            val id = item.optInt("id", -1)
            val atText = item.optString("at")
            val at = runCatching { Instant.parse(atText) }.getOrNull() ?: continue
            if (id < 0 || !at.isAfter(now)) continue
            val note = "$CANCELLED$id@$atText"
            if (prefs.contains(note)) continue
            val trackers = item.optJSONArray("trackers")?.let { a -> (0 until a.length()).map { a.getString(it) } }.orEmpty()
            val pointless = id == 9 || (item.optString("day") == day.toString() && trackers.isNotEmpty() && trackers.all { tid ->
                summary.trackers.firstOrNull { it.id == tid }?.color(day) != null
            })
            if (!pointless) continue
            cancel(id)
            prefs.edit().putString(note, atText).commit()
        }
    }
}
