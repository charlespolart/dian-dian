package app.mydiandian.widgets

import android.graphics.Bitmap
import android.graphics.Color
import android.graphics.Typeface
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertTrue
import org.junit.BeforeClass
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.io.File
import java.time.LocalDate

// Chantier 12, task 6: each widget drawn into its bitmap, at the iPhone
// mock-ups' sizes and at Android's (plan amendment A4). With the system
// property widgetRenderDir, each is written as a PNG to be looked at.
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class PainterTest {
    companion object {
        @BeforeClass
        @JvmStatic
        fun fonts() {
            // The app's fonts from the Flutter project (the APK's assets in the app).
            Fonts.load = { name -> File("../../assets/fonts/$name").takeIf { it.exists() }?.let { Typeface.createFromFile(it) } }
        }
    }

    private val ctx get() = ApplicationProvider.getApplicationContext<android.content.Context>()
    private val today = LocalDate.of(2026, 12, 9)
    private val density = 3f

    private fun save(bitmap: Bitmap, name: String) {
        val dir = System.getProperty("widgetRenderDir")?.takeIf { it.isNotEmpty() } ?: return
        File(dir).mkdirs()
        File(dir, "$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    private fun px(dp: Int) = (dp * density).toInt()

    private fun check(bitmap: Bitmap, w: Int, h: Int, name: String) {
        assertEquals(name, px(w), bitmap.width)
        assertEquals(name, px(h), bitmap.height)
        save(bitmap, name)
    }

    @Test
    fun rendersEveryWidgetAtEverySize() {
        val cases = listOf(
            Triple("fr", Fixtures.fr, Fixtures.defaultTheme) to listOf("Humeur", "Sommeil", "Sport", "Lecture"),
            Triple("zh", Fixtures.zh, Fixtures.midnight) to listOf("心情", "睡眠", "运动", "阅读"),
        )
        for ((c, names) in cases) {
            val (lang, words, theme) = c
            for (coloured in listOf(false, true)) {
                val s = Fixtures.year(names, coloured, words, theme)
                val n = "$lang-${if (coloured) "coloured" else "empty"}"
                for ((w, h) in listOf(170 to 170, 130 to 102, 130 to 220)) {
                    check(Painter.today(ctx, s, "t0", today, px(w), px(h), density), w, h, "1-today-$n-${w}x$h")
                    check(Painter.month(ctx, s, "t0", today, px(w), px(h), density), w, h, "3-month-$n-${w}x$h")
                }
                for ((w, h) in listOf(364 to 170, 276 to 102, 276 to 220)) {
                    check(Painter.trackers(ctx, s, today, px(w), px(h), density), w, h, "2-trackers-$n-${w}x$h")
                }
                for ((w, h) in listOf(364 to 382, 276 to 220, 276 to 455)) {
                    check(Painter.year(ctx, s, "t0", today, px(w), px(h), density), w, h, "4-year-$n-${w}x$h")
                }
            }
        }
        val occasional = Fixtures.year(listOf("Humeur", "Sommeil", "Migraine", "Lecture"), false)
        check(Painter.today(ctx, occasional, "t2", today, px(170), px(170), density), 170, 170, "1-today-fr-occasional")
        check(Painter.today(ctx, null, null, today, px(170), px(170), density), 170, 170, "0-placeholder-session")
        val none = Fixtures.summary(emptyList())
        check(Painter.trackers(ctx, none, today, px(364), px(170), density), 364, 170, "2-trackers-no-tracker")
    }

    @Test
    fun rendersTheColorWidget() {
        // Lot 2, widget 5, at 4×2's sizes: three, five and seven colours, today
        // coloured or not, a long label, no colour; French and Chinese.
        val index = 349
        val seven = Fixtures.colors + listOf("#FF8787" to "Très très long libellé", "#B197FC" to "Violet")
        val cases = listOf(
            "fr-3-empty" to Fixtures.summary(listOf(Fixtures.tracker("t0", "Sport", palette = Fixtures.colors.take(3)))),
            "fr-5-coloured" to Fixtures.year(listOf("Humeur"), true),
            "fr-7-noted" to Fixtures.summary(listOf(Fixtures.tracker("t0", "Humeur", palette = seven, set = mapOf(index to 5), noted = listOf(index)))),
            "fr-occasional" to Fixtures.summary(listOf(Fixtures.tracker("t0", "Migraine", daily = false))),
            "fr-no-colour" to Fixtures.summary(listOf(Fixtures.tracker("t0", "Lecture", palette = emptyList()))),
            "zh-5-coloured" to Fixtures.year(listOf("心情"), true, Fixtures.zh, Fixtures.midnight),
        )
        for ((n, s) in cases) for ((w, h) in listOf(364 to 170, 276 to 110, 320 to 150)) {
            check(Painter.color(ctx, s, "t0", today, px(w), px(h), density), w, h, "5-color-$n-${w}x$h")
        }
        check(Painter.color(ctx, null, null, today, px(364), px(170), density), 364, 170, "5-color-no-session")
    }

    @Test
    fun theButtonsAreTheLegendsColoursInTheirZones() {
        val s = Fixtures.summary(listOf(Fixtures.tracker("t0", "Sport", palette = Fixtures.colors)))
        for ((w, h) in listOf(364 to 170, 276 to 110, 320 to 150)) {
            val b = Painter.color(ctx, s, "t0", today, px(w), px(h), density)
            val band = Painter.colorBand(px(h))
            Painter.colorSlots(px(w)).forEachIndexed { i, zone ->
                // Each zone at least 40 dp wide from 276 dp, and its button's colour in its middle.
                assertTrue("${w}x$h slot $i: ${zone.count()} px", w < 276 || zone.count() >= px(40) - 2)
                val dot = (band.first until band.last).firstOrNull { y -> b.getPixel((zone.first + zone.last) / 2, y) == Color.parseColor(Fixtures.colors[i].first) }
                assertTrue("${w}x$h slot $i: its colour in its zone", dot != null)
            }
        }
    }

    @Test
    fun colorSlotsAreTheLayoutsWeights() {
        // The zones the layout gives the slots are the ones the image draws them in.
        val ids = listOf(app.mydiandian.R.id.slot0, app.mydiandian.R.id.slot1, app.mydiandian.R.id.slot2, app.mydiandian.R.id.slot3, app.mydiandian.R.id.slot4)
        for ((w, h) in listOf(364 to 170, 276 to 110, 320 to 150, 250 to 110, 401 to 187)) {
            val root = android.view.LayoutInflater.from(ctx).inflate(app.mydiandian.R.layout.widget_color, null)
            root.measure(android.view.View.MeasureSpec.makeMeasureSpec(px(w), android.view.View.MeasureSpec.EXACTLY),
                android.view.View.MeasureSpec.makeMeasureSpec(px(h), android.view.View.MeasureSpec.EXACTLY))
            root.layout(0, 0, px(w), px(h))
            val zones = ids.map { id ->
                val v = root.findViewById<android.view.View>(id)
                val left = generateSequence(v) { it.parent as? android.view.View }.takeWhile { it !== root }.sumOf { it.left }
                val top = generateSequence(v) { it.parent as? android.view.View }.takeWhile { it !== root }.sumOf { it.top }
                (left until left + v.width) to (top until top + v.height)
            }
            assertEquals("${w}x$h", Painter.colorSlots(px(w)), zones.map { it.first })
            assertTrue("${w}x$h", zones.all { it.second == Painter.colorBand(px(h)) })
        }
    }

    @Test
    fun theBigDotShowsTodaysColourOrNot() {
        val coloured = Painter.today(ctx, Fixtures.year(listOf("Humeur"), true), "t0", today, px(170), px(170), density)
        val empty = Painter.today(ctx, Fixtures.year(listOf("Humeur"), false), "t0", today, px(170), px(170), density)
        // The big dot's centre, in the mock-up at (85, 75).
        assertEquals(Color.parseColor("#8CE99A"), coloured.getPixel(px(85), px(75)))
        assertNotEquals(Color.parseColor("#8CE99A"), empty.getPixel(px(85), px(78)))
    }

    @Test
    fun theMessageStaysInsideItsMargins() {
        // Without a tracker: « DIAN DIAN » and the message, centred between
        // 14-pt margins — nothing drawn in the left margin, the message below the title.
        val s = Fixtures.summary(emptyList())
        for ((b, w) in listOf(
            Painter.trackers(ctx, s, today, px(364), px(170), density) to 364,
            Painter.today(ctx, null, null, today, px(170), px(170), density) to 170,
        )) {
            val shell = b.getPixel(px(w / 2), px(4))
            for (x in px(3) until px(12)) for (y in px(20) until px(150)) assertEquals("($x, $y)", shell, b.getPixel(x, y))
            val inked = (px(14) until px(w - 14)).count { x -> (px(92) until px(130)).any { y -> b.getPixel(x, y) != shell } }
            assertTrue("the message is drawn", inked > px(40))
        }
    }

    @Test
    fun previews() {
        // The widget picker's previews, at 2× (drawable-nodpi), an English sample.
        val dir = System.getProperty("widgetPreviewDir")?.takeIf { it.isNotEmpty() } ?: return
        val s = Fixtures.year(listOf("Mood", "Sleep", "Sport", "Reading"), true, Fixtures.en, palette = Fixtures.colorsEn)
        File(dir).mkdirs()
        for ((name, bitmap) in listOf(
            "today" to Painter.today(ctx, s, "t0", today, 340, 340, 2f),
            "trackers" to Painter.trackers(ctx, s, today, 728, 340, 2f),
            "month" to Painter.month(ctx, s, "t0", today, 340, 340, 2f),
            "year" to Painter.year(ctx, s, "t0", today, 728, 764, 2f),
            "color" to Painter.color(ctx, s, "t0", today, 728, 340, 2f),
        )) File(dir, "widget_preview_$name.png").outputStream().use { bitmap.compress(Bitmap.CompressFormat.PNG, 100, it) }
    }

    @Test
    fun aZeroSizeDrawsNothingButDoesNotThrow() {
        val b = Painter.today(ctx, null, null, today, 0, 0, density)
        assertEquals(1, b.width)
    }

    @Test
    fun rowsStretchWithTheHeight() {
        // The mock-up's 170 pt: top 14, header 24, four rows of 30, bottom 12.
        assertEquals(listOf(38 * 3 until 68 * 3, 68 * 3 until 98 * 3, 98 * 3 until 128 * 3, 128 * 3 until 158 * 3), Painter.rowsOf(170 * 3))
        assertEquals(listOf(76 until 136, 136 until 196, 196 until 256, 256 until 316), Painter.rowsOf(340))
        assertEquals(Painter.BANDS.sum(), 170)
    }
}
