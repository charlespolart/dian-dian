package app.mydiandian.widgets

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId
import java.time.temporal.ChronoUnit

/**
 * The summary the app writes for its widgets (chantier 12, spec « Le résumé
 * partagé »), read from home_widget's preferences: the theme's colours, the
 * words in the app's language, and the open trackers in the app's order,
 * each with its days from Dec 25 of last year to Dec 31. Absent: no session.
 *
 * Days are [LocalDate]s, counted in calendar days — never milliseconds,
 * whose days are not all 24 hours long where the clocks change.
 *
 * Lot 2: the session's [account], each tracker's whole legend and its noted
 * days (widget 5); [load] lays the account's waiting gestures over it.
 */
class WidgetSummary(val theme: Theme, val words: Words, val trackers: List<Tracker>, val account: String? = null) {

    class Theme(val shell: Int, val border: Int, val text: Int, val accent: Int, val dotEmpty: Int, val dotBorder: Int)

    /** A colour as the app wrote it ([hex], `#RRGGBB`), its label and its legend id. */
    class Colour(val hex: String, val l: String, val id: String?) {
        val c: Int = color(hex)
    }

    class Tracker(
        val id: String,
        val name: String,
        val cycle: Boolean,
        val daily: Boolean,
        colors: List<Colour>,
        val from: LocalDate,
        val days: IntArray,
        /** Its legend, in order (widget 5's buttons). */
        val legend: List<Colour> = emptyList(),
        /** The indices in [days] of today and yesterday when they have a comment. */
        val noted: Set<Int> = emptySet(),
    ) {
        private val _colors = colors.toMutableList()

        /** The colours its days point to; a gesture's new colour is added. */
        val colors: List<Colour> get() = _colors

        /** A gesture of widget 5 laid over the app's days: its day cleared or set. */
        fun apply(g: Gestures.Entry) {
            val day = runCatching { LocalDate.parse(g.day) }.getOrNull() ?: return
            val i = index(day) ?: return
            val c = g.c ?: run { days[i] = -1; return }
            val known = _colors.indexOfFirst { it.hex.equals(c, ignoreCase = true) }
            if (known >= 0) {
                days[i] = known
                return
            }
            val label = legend.firstOrNull { it.id == g.l } ?: legend.firstOrNull { it.hex.equals(c, ignoreCase = true) }
            _colors.add(Colour(c.uppercase(), label?.l ?: "", label?.id))
            days[i] = _colors.size - 1
        }

        /** The day's place in [days]; null outside them. */
        fun index(day: LocalDate): Int? {
            val n = ChronoUnit.DAYS.between(from, day)
            return if (n < 0 || n >= days.size) null else n.toInt()
        }

        /** The day's colour, an index into [colors]; null for no dot. */
        fun color(day: LocalDate): Int? {
            val i = index(day) ?: return null
            return days[i].takeIf { it >= 0 && it < colors.size }
        }
    }

    /** The words: lists (weekdays, months, their letters) and texts. */
    class Words(private val lists: Map<String, List<String>>, private val texts: Map<String, String>, val zeroIsOne: Boolean) {
        fun text(key: String) = texts[key] ?: ""
        fun list(key: String) = lists[key] ?: emptyList()
        fun item(key: String, i: Int) = list(key).getOrNull(i) ?: ""
    }

    /** The chosen tracker; not chosen, gone, locked or of another account: the first open tracker that is not a Cycle. */
    fun tracker(id: String?): Tracker? = trackers.firstOrNull { id != null && it.id == id } ?: trackers.firstOrNull { !it.cycle }

    /** Widget 2's rows: the first four trackers that are not a Cycle. */
    val listed: List<Tracker> get() = trackers.filter { !it.cycle }.take(4)

    /** (done, total): the « tous les jours » trackers (never a Cycle), and how many have their day. */
    fun lock(day: LocalDate): Pair<Int, Int> {
        val daily = trackers.filter { it.daily && !it.cycle }
        return daily.count { it.color(day) != null } to daily.size
    }

    /** A date from a pattern: {w}/{W} the weekday short/long, {m}/{M} the month short/long, {d} the day. */
    fun format(pattern: String, day: LocalDate): String {
        val w = day.dayOfWeek.value - 1
        val m = day.monthValue - 1
        return pattern
            .replace("{w}", words.item("w", w)).replace("{W}", words.item("W", w))
            .replace("{m}", words.item("m", m)).replace("{M}", words.item("M", m))
            .replace("{d}", day.dayOfMonth.toString())
    }

    /** `<key>One` or `<key>Many` with {n}: one for 1, and for 0 where the language says so. */
    fun plural(key: String, n: Int, more: Map<String, String> = emptyMap()): String {
        val one = n == 1 || (n == 0 && words.zeroIsOne)
        return fill(words.text(key + if (one) "One" else "Many"), more + ("n" to n.toString()))
    }

    private fun fill(text: String, values: Map<String, String>) = values.entries.fold(text) { t, (k, v) -> t.replace("{$k}", v) }

    // What TalkBack reads (the summary's a11y words).

    fun dayLabel(t: Tracker, day: LocalDate): String {
        val date = format(words.text("dLong"), day)
        val c = t.color(day) ?: return fill(words.text("a11yEmpty"), mapOf("name" to t.name, "date" to date))
        val label = t.colors[c].l
        return if (label.isEmpty()) "${t.name}, $date" else fill(words.text("a11yDay"), mapOf("name" to t.name, "date" to date, "label" to label))
    }

    fun colouredDays(t: Tracker, today: LocalDate, wholeYear: Boolean): Int {
        val start = if (wholeYear) today.withDayOfYear(1) else today.withDayOfMonth(1)
        return (0..ChronoUnit.DAYS.between(start, today)).count { t.color(start.plusDays(it)) != null }
    }

    fun monthLabel(t: Tracker, today: LocalDate) =
        plural("a11yMonth", colouredDays(t, today, false), mapOf("name" to t.name, "month" to words.item("M", today.monthValue - 1)))

    fun yearLabel(t: Tracker, today: LocalDate) =
        plural("a11yYear", colouredDays(t, today, true), mapOf("name" to t.name, "year" to today.year.toString()))

    fun lockLabel(today: LocalDate): String {
        val (done, total) = lock(today)
        if (total == 0) return words.text("nothing")
        return plural("a11yLock", done, mapOf("done" to done.toString(), "total" to total.toString()))
    }

    companion object {
        const val KEY = "dd_widget_summary"
        const val VERSION = 1
        /** home_widget's preferences on Android. */
        const val PREFS = "HomeWidgetPreferences"

        /** The summary, with its account's gestures laid over it, oldest first. */
        fun load(context: Context): WidgetSummary? {
            val s = parse(context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getString(KEY, null)) ?: return null
            val account = s.account ?: return s
            for (g in Gestures.entries(context)) {
                if (g.account == account) s.trackers.firstOrNull { it.id == g.tracker }?.apply(g)
            }
            return s
        }

        /** The summary; null when absent, unreadable or of a newer version. */
        fun parse(json: String?): WidgetSummary? {
            if (json == null) return null
            return try {
                val o = JSONObject(json)
                if (o.getInt("v") != VERSION) return null
                val t = o.getJSONObject("theme")
                val theme = Theme(
                    color(t.getString("shell")), color(t.getString("border")), color(t.getString("text")),
                    color(t.getString("accent")), color(t.getString("dotEmpty")), color(t.getString("dotBorder")),
                )
                val w = o.getJSONObject("words")
                val lists = mutableMapOf<String, List<String>>()
                val texts = mutableMapOf<String, String>()
                for (k in w.keys()) {
                    when (val v = w.get(k)) {
                        is JSONArray -> lists[k] = (0 until v.length()).map { v.getString(it) }
                        is String -> texts[k] = v
                    }
                }
                val words = Words(lists, texts, w.optBoolean("zeroIsOne", true))
                val a = o.getJSONArray("trackers")
                val trackers = (0 until a.length()).map { i ->
                    val x = a.getJSONObject(i)
                    val cs = x.getJSONArray("colors")
                    val ds = x.getJSONArray("days")
                    val lg = x.optJSONArray("legend") ?: JSONArray()
                    val nd = x.optJSONArray("noted") ?: JSONArray()
                    Tracker(
                        id = x.getString("id"),
                        name = x.getString("name"),
                        cycle = x.getBoolean("cycle"),
                        daily = x.getBoolean("daily"),
                        colors = colours(cs),
                        from = LocalDate.parse(x.getString("from")),
                        days = IntArray(ds.length()) { ds.getInt(it) },
                        legend = colours(lg),
                        noted = (0 until nd.length()).map { nd.getInt(it) }.toSet(),
                    )
                }
                WidgetSummary(theme, words, trackers, if (o.isNull("account")) null else o.optString("account").ifEmpty { null })
            } catch (e: Exception) {
                null
            }
        }

        private fun colours(a: JSONArray) = (0 until a.length()).map { j ->
            val c = a.getJSONObject(j)
            Colour(c.getString("c"), c.optString("l", ""), if (c.isNull("id")) null else c.getString("id"))
        }

        /** Today where the phone is. */
        fun today(now: Instant = Instant.now(), zone: ZoneId = ZoneId.systemDefault()): LocalDate = now.atZone(zone).toLocalDate()

        /** The week of [day], Monday to Sunday. */
        fun week(day: LocalDate): List<LocalDate> {
            val monday = day.minusDays((day.dayOfWeek.value - 1).toLong())
            return (0L..6L).map { monday.plusDays(it) }
        }

        /** The month of [day] in weeks, Monday first; null before the 1st and after the last day. */
        fun monthGrid(day: LocalDate): List<LocalDate?> {
            val first = day.withDayOfMonth(1)
            val grid = MutableList<LocalDate?>(first.dayOfWeek.value - 1) { null }
            for (d in 1..first.lengthOfMonth()) grid.add(first.withDayOfMonth(d))
            while (grid.size % 7 != 0) grid.add(null)
            return grid
        }

        /** iOS's system gray: a colour that is not `#RRGGBB` (final review, m2). */
        private const val GRAY = 0xFF8E8E93.toInt()

        /** `#RRGGBB` → an opaque colour; anything else greys, as on iOS, never the whole summary. */
        fun color(hex: String): Int {
            val s = hex.removePrefix("#")
            val v = if (s.length == 6) s.toLongOrNull(16) else null
            return if (v == null) GRAY else v.toInt() or (0xFF shl 24)
        }
    }
}
