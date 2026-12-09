package app.mydiandian.widgets

import org.json.JSONArray
import org.json.JSONObject

/** Summaries as the app writes them (Dart's widgetSummary), for the tests. */
object Fixtures {
    val defaultTheme = mapOf("shell" to "#FAF5EA", "border" to "#D8CDB5", "text" to "#6A6880", "accent" to "#8080A8", "dotEmpty" to "#EFE8D0", "dotBorder" to "#D0C8B0")
    val midnight = mapOf("shell" to "#222240", "border" to "#3A3A58", "text" to "#B0B0D0", "accent" to "#7070C0", "dotEmpty" to "#252548", "dotBorder" to "#3A3A58")

    val fr: Map<String, Any> = mapOf(
        "w" to listOf("lun.", "mar.", "mer.", "jeu.", "ven.", "sam.", "dim."),
        "W" to listOf("lundi", "mardi", "mercredi", "jeudi", "vendredi", "samedi", "dimanche"),
        "wl" to listOf("L", "M", "M", "J", "V", "S", "D"),
        "m" to listOf("janv.", "févr.", "mars", "avr.", "mai", "juin", "juil.", "août", "sept.", "oct.", "nov.", "déc."),
        "M" to listOf("janvier", "février", "mars", "avril", "mai", "juin", "juillet", "août", "septembre", "octobre", "novembre", "décembre"),
        "ml" to listOf("J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"),
        "dShort" to "{w} {d}", "dMedium" to "{w} {d} {m}", "dLong" to "{W} {d} {M}",
        "toColour" to "À colorier", "allDone" to "Tout est colorié", "nothing" to "Rien à colorier aujourd'hui",
        "leftOne" to "{n} tracker à colorier", "leftMany" to "{n} trackers à colorier",
        "noTracker" to "Créez un tracker dans Dian Dian", "brand" to "DIAN DIAN",
        "a11yDay" to "{name}, {date} : {label}", "a11yEmpty" to "{name}, {date} : pas encore colorié",
        "a11yMonthOne" to "{name}, {month} : {n} jour colorié", "a11yMonthMany" to "{name}, {month} : {n} jours coloriés",
        "a11yYearOne" to "{name}, {year} : {n} jour colorié", "a11yYearMany" to "{name}, {year} : {n} jours coloriés",
        "a11yLockOne" to "{done} tracker sur {total} colorié aujourd'hui", "a11yLockMany" to "{done} trackers sur {total} coloriés aujourd'hui",
        "zeroIsOne" to true,
        // Lot 2, widget 5.
        "noColour" to "Ajoutez des couleurs dans Dian Dian", "a11yPick" to "Colorier\u00A0: {label}", "a11yPicked" to "{label}, choisi",
        "a11yMore" to "Toutes les couleurs, dans Dian Dian", "colourN" to "Couleur {n}",
    )

    val zh: Map<String, Any> = fr + mapOf(
        "w" to listOf("周一", "周二", "周三", "周四", "周五", "周六", "周日"),
        "W" to listOf("星期一", "星期二", "星期三", "星期四", "星期五", "星期六", "星期日"),
        "wl" to listOf("一", "二", "三", "四", "五", "六", "日"),
        "m" to (1..12).map { "${it}月" }, "M" to (1..12).map { "${it}月" },
        "dShort" to "{d}日 {w}", "dMedium" to "{m}{d}日 {w}", "dLong" to "{M}{d}日 {W}",
        "noColour" to "在 Dian Dian 里添加颜色", "a11yPick" to "涂上：{label}", "a11yPicked" to "{label}，已选",
        "a11yMore" to "全部颜色，在 Dian Dian 里", "colourN" to "颜色 {n}",
        "toColour" to "待涂色", "noTracker" to "在 Dian Dian 里新建一个追踪器",
    )

    val en: Map<String, Any> = fr + mapOf(
        "w" to listOf("Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"),
        "W" to listOf("Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"),
        "wl" to listOf("M", "T", "W", "T", "F", "S", "S"),
        "m" to listOf("Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"),
        "M" to listOf("January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"),
        "ml" to listOf("J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"),
        "dShort" to "{w} {d}", "dMedium" to "{w}, {m} {d}", "dLong" to "{W}, {M} {d}",
        "toColour" to "To color in", "noTracker" to "Create a tracker in Dian Dian",
        "a11yDay" to "{name}, {date}: {label}", "a11yEmpty" to "{name}, {date}: not colored yet",
        "a11yMonthOne" to "{name}, {month}: {n} day colored", "a11yMonthMany" to "{name}, {month}: {n} days colored",
        "a11yYearOne" to "{name}, {year}: {n} day colored", "a11yYearMany" to "{name}, {year}: {n} days colored",
        "zeroIsOne" to false,
        "noColour" to "Add colors in Dian Dian", "a11yPick" to "Color in: {label}", "a11yPicked" to "{label}, chosen",
        "a11yMore" to "All the colors, in Dian Dian", "colourN" to "Color {n}",
    )

    val colors = listOf("#FFEC99" to "Bof", "#FFD43B" to "Moyen", "#8CE99A" to "Bien", "#74C0FC" to "Calme", "#E599F7" to "Super")
    val colorsEn = listOf("#FFEC99" to "Meh", "#FFD43B" to "Okay", "#8CE99A" to "Good", "#74C0FC" to "Calm", "#E599F7" to "Great")

    /** One tracker: [set] maps a day's index to its colour's; [legend] (lot 2) defaults to its palette, [noted] the days with a comment. */
    fun tracker(
        id: String, name: String = "T $id", cycle: Boolean = false, daily: Boolean = true, set: Map<Int, Int> = emptyMap(), length: Int = 7 + 365,
        palette: List<Pair<String, String>> = colors, legend: List<Pair<String, String>> = palette, noted: List<Int> = emptyList(),
    ) =
        JSONObject()
            .put("id", id).put("name", name).put("cycle", cycle).put("daily", daily)
            .put("colors", JSONArray(palette.mapIndexed { i, (c, l) -> JSONObject().put("c", c).put("l", l).put("id", "l$i") }))
            .put("from", "2025-12-25")
            .put("days", JSONArray((0 until length).map { set[it] ?: -1 }))
            .put("legend", JSONArray(legend.mapIndexed { i, (c, l) -> JSONObject().put("c", c).put("l", l).put("id", "l$i") }))
            .put("noted", JSONArray(noted))

    fun json(trackers: List<JSONObject>, words: Map<String, Any> = fr, theme: Map<String, String> = defaultTheme, account: String = "u1"): String =
        JSONObject()
            .put("v", 1)
            .put("account", account)
            .put("theme", JSONObject(theme))
            .put("words", JSONObject(words.mapValues { (_, v) -> if (v is List<*>) JSONArray(v) else v }))
            .put("trackers", JSONArray(trackers))
            .toString()

    fun summary(trackers: List<JSONObject>, words: Map<String, Any> = fr, theme: Map<String, String> = defaultTheme) =
        WidgetSummary.parse(json(trackers, words, theme))!!

    /** Four trackers with a year of days up to yesterday (a few gaps); the third occasional, the fourth with today empty. */
    fun year(
        names: List<String>, todayColoured: Boolean, words: Map<String, Any> = fr, theme: Map<String, String> = defaultTheme,
        palette: List<Pair<String, String>> = colors,
    ): WidgetSummary {
        val today = 7 + 342
        return summary(names.mapIndexed { i, name ->
            val set = (0 until today).filter { (it * 7 + i) % (9 + i) != 0 }.associateWith { (it * 13 + i) % 5 }.toMutableMap()
            if (todayColoured && i != 3) set[today] = 2
            tracker("t$i", name, daily = i != 2, set = set, palette = palette)
        }, words, theme)
    }
}
