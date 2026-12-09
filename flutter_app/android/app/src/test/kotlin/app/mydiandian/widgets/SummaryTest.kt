package app.mydiandian.widgets

import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime

// Chantier 12, task 6: Android's reading of the summary (the same cases as
// the iPhone's WidgetSummaryTests). Under Robolectric: org.json is Android's.
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class SummaryTest {
    private fun day(y: Int, m: Int, d: Int) = LocalDate.of(y, m, d)

    @Test
    fun indexAcrossDst() {
        val s = Fixtures.summary(listOf(Fixtures.tracker("a", set = mapOf(94 to 0, 304 to 1))))
        val paris = ZoneId.of("Europe/Paris")
        val spring = WidgetSummary.today(ZonedDateTime.of(2026, 3, 29, 23, 30, 0, 0, paris).toInstant(), paris)
        val autumn = WidgetSummary.today(ZonedDateTime.of(2026, 10, 25, 0, 30, 0, 0, paris).toInstant(), paris)
        assertEquals(day(2026, 3, 29), spring)
        assertEquals(day(2026, 10, 25), autumn)
        assertEquals(94, s.trackers[0].index(spring))
        assertEquals(0, s.trackers[0].color(spring))
        assertEquals(1, s.trackers[0].color(autumn))
        assertNull(s.trackers[0].color(day(2026, 3, 30)))
    }

    @Test
    fun newYearWeek() {
        val n = 7 + 365
        val s = Fixtures.summary(listOf(Fixtures.tracker("a", set = mapOf(n - 4 to 0, n - 1 to 1))))
        val week = WidgetSummary.week(day(2027, 1, 1))
        assertEquals((28..31).map { day(2026, 12, it) } + (1..3).map { day(2027, 1, it) }, week)
        assertEquals(listOf(0, null, null, 1, null, null, null), week.map { s.trackers[0].color(it) })
    }

    @Test
    fun fallback() {
        val s = Fixtures.summary(listOf(Fixtures.tracker("c", cycle = true), Fixtures.tracker("a"), Fixtures.tracker("b")))
        assertEquals("a", s.tracker(null)?.id)
        assertEquals("a", s.tracker("gone")?.id)
        assertEquals("b", s.tracker("b")?.id)
        assertEquals("c", s.tracker("c")?.id)
        assertNull(Fixtures.summary(listOf(Fixtures.tracker("c", cycle = true))).tracker(null))
        assertNull(Fixtures.summary(emptyList()).tracker("a"))
    }

    @Test
    fun listed() {
        val s = Fixtures.summary(listOf("a", "c", "b", "d", "e", "f").map { Fixtures.tracker(it, cycle = it == "c") })
        assertEquals(listOf("a", "b", "d", "e"), s.listed.map { it.id })
    }

    @Test
    fun lockCount() {
        val today = 7 + 342
        val s = Fixtures.summary(listOf(
            Fixtures.tracker("a", set = mapOf(today to 0)), Fixtures.tracker("b"),
            Fixtures.tracker("o", daily = false, set = mapOf(today to 0)), Fixtures.tracker("c", cycle = true, set = mapOf(today to 0)),
        ))
        assertEquals(1 to 2, s.lock(day(2026, 12, 9)))
    }

    @Test
    fun noSummary() {
        assertNull(WidgetSummary.parse(null))
        assertNull(WidgetSummary.parse("{not json"))
        assertNull(WidgetSummary.parse("""{"v":2,"theme":{},"words":{},"trackers":[]}"""))
        assertEquals(listOf("a"), WidgetSummary.parse(Fixtures.json(listOf(Fixtures.tracker("a"))))?.trackers?.map { it.id })
        assertEquals("dd_widget_summary", WidgetSummary.KEY)
    }

    @Test
    fun theGoldenSummaryFromDart() {
        // Written by the Dart test « the golden summary the natives read »:
        // a key renamed there fails here (final review).
        val json = java.io.File(System.getProperty("user.dir"), "../../test/fixtures/widget_summary_golden.json").readText()
        val s = WidgetSummary.parse(json)!!
        val today = day(2026, 12, 9)
        assertEquals(listOf("p1", "p2", "p3"), s.trackers.map { it.id })
        assertEquals(listOf("T p1", "T p2", "T p3"), s.trackers.map { it.name })
        assertEquals(listOf(false, true, false), s.trackers.map { it.cycle })
        assertEquals(listOf(true, true, false), s.trackers.map { it.daily })
        val t = s.trackers[0]
        fun colour(d: LocalDate) = t.color(d)?.let { t.colors[it] }
        assertEquals(WidgetSummary.color("#8CE99A"), colour(today)?.c)
        assertEquals("Bien", colour(today)?.l)
        assertEquals("Bof", colour(day(2025, 12, 31))?.l)
        assertEquals(WidgetSummary.color("#123456") to "", colour(day(2026, 12, 8))?.let { it.c to it.l })
        assertNull(colour(day(2026, 12, 10)))
        assertEquals("l2", colour(today)?.id)
        assertEquals("Règles", s.trackers[1].let { c -> c.colors[c.color(today)!!].l })
        assertEquals(listOf("p1", "p3"), s.listed.map { it.id })
        assertEquals("p1", s.tracker(null)?.id)
        assertEquals(1 to 1, s.lock(today))
        assertEquals("T p1, mercredi 9 décembre\u00A0: Bien", s.dayLabel(t, today))
        assertEquals(WidgetSummary.color("#8080A8"), s.theme.accent)
        // Lot 2: widget 5's account, whole legend and noted days.
        assertEquals("u1", s.account)
        assertEquals(listOf("l1", "l2", "l4"), t.legend.map { it.id })
        assertEquals(listOf("#FFEC99", "#8CE99A", "#74C0FC"), t.legend.map { it.hex })
        assertEquals(listOf("Bof", "Bien", ""), t.legend.map { it.l })
        assertEquals(setOf(t.index(today)), t.noted)
        assertEquals(emptySet<Int>(), s.trackers[1].noted)
    }

    @Test
    fun aBadColourIsGray() {
        // Final review, m2: one colour the app could not write as #RRGGBB
        // greys that dot, as on iOS — never every widget back to « Ouvrez ».
        val t = Fixtures.tracker("a", palette = listOf("" to "Vide", "#12" to "Court", "nope!!" to "Pas hex", "#8CE99A" to "Bien"))
        val s = WidgetSummary.parse(Fixtures.json(listOf(t), theme = Fixtures.defaultTheme + ("accent" to "bleu")))
        assertNotNull(s)
        val gray = WidgetSummary.color("#8E8E93")
        assertEquals(listOf(gray, gray, gray, WidgetSummary.color("#8CE99A")), s!!.trackers.single().colors.map { it.c })
        assertEquals(gray, s.theme.accent)
    }

    @Test
    fun outOfRange() {
        val s = Fixtures.summary(listOf(Fixtures.tracker("a", set = mapOf(0 to 0, 7 + 364 to 0))))
        assertEquals(0, s.trackers[0].color(day(2025, 12, 25)))
        assertEquals(0, s.trackers[0].color(day(2026, 12, 31)))
        assertNull(s.trackers[0].color(day(2025, 12, 24)))
        assertNull(s.trackers[0].color(day(2027, 1, 1)))
        assertNull(s.trackers[0].index(day(2027, 1, 1)))
    }

    @Test
    fun monthGrid() {
        val grid = WidgetSummary.monthGrid(day(2026, 12, 9))
        assertEquals(35, grid.size)
        assertNull(grid[0])
        assertEquals(1, grid[1]?.dayOfMonth)
        assertEquals(31, grid[31]?.dayOfMonth)
        assertNull(grid[32])
        assertEquals(28, WidgetSummary.monthGrid(day(2027, 2, 1)).size)
    }

    @Test
    fun format() {
        val fr = Fixtures.summary(emptyList())
        assertEquals("mer. 9 déc.", fr.format(fr.words.text("dMedium"), day(2026, 12, 9)))
        assertEquals("mercredi 9 décembre", fr.format(fr.words.text("dLong"), day(2026, 12, 9)))
        val zh = Fixtures.summary(emptyList(), Fixtures.zh)
        assertEquals("12月9日 周三", zh.format(zh.words.text("dMedium"), day(2026, 12, 9)))
        assertEquals("", fr.words.text("missing"))
    }

    @Test
    fun plural() {
        val fr = Fixtures.summary(emptyList())
        assertEquals("0 tracker à colorier", fr.plural("left", 0))
        assertEquals("1 tracker à colorier", fr.plural("left", 1))
        assertEquals("2 trackers à colorier", fr.plural("left", 2))
        val en = Fixtures.summary(emptyList(), Fixtures.fr + mapOf("leftOne" to "{n} tracker to color", "leftMany" to "{n} trackers to color", "zeroIsOne" to false))
        assertEquals("0 trackers to color", en.plural("left", 0))
    }

    @Test
    fun speech() {
        val today = day(2026, 12, 9)
        val s = Fixtures.summary(listOf(Fixtures.tracker("a", "Humeur", set = mapOf(7 + 342 to 2, 7 + 341 to 0))))
        assertEquals("Humeur, mercredi 9 décembre : Bien", s.dayLabel(s.trackers[0], today))
        assertEquals("Humeur, décembre : 2 jours coloriés", s.monthLabel(s.trackers[0], today))
        assertEquals("Humeur, 2026 : 2 jours coloriés", s.yearLabel(s.trackers[0], today))
        assertEquals("1 tracker sur 1 colorié aujourd'hui", s.lockLabel(today))
    }
}
