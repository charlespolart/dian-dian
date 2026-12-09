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
