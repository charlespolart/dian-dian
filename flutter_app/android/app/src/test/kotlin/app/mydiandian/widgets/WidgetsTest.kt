package app.mydiandian.widgets

import android.app.Activity
import android.app.AlarmManager
import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.view.ViewGroup
import android.widget.ImageView
import androidx.test.core.app.ApplicationProvider
import app.mydiandian.R
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import org.robolectric.annotation.GraphicsMode
import java.time.ZonedDateTime

// Chantier 12, task 7: the widgets drawn on the home screen, the picker, the
// taps and midnight — through Robolectric's widget host.
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
@GraphicsMode(GraphicsMode.Mode.NATIVE)
class WidgetsTest {
    private val ctx get() = ApplicationProvider.getApplicationContext<Context>()
    private val mgr get() = AppWidgetManager.getInstance(ctx)
    private val host get() = shadowOf(mgr)

    private fun write(json: String?) {
        ctx.getSharedPreferences(WidgetSummary.PREFS, Context.MODE_PRIVATE).edit().apply {
            if (json == null) remove(WidgetSummary.KEY) else putString(WidgetSummary.KEY, json)
        }.commit()
    }

    private val today = WidgetSummary.today()
    private fun summary() = Fixtures.json(listOf(
        Fixtures.tracker("c", "Cycle", cycle = true),
        Fixtures.tracker("a", "Humeur"),
        Fixtures.tracker("b", "Sommeil"),
    ))

    private fun image(id: Int): ImageView = host.getViewFor(id).findViewById(R.id.image)

    @Before
    fun fresh() {
        write(summary())
        ctx.getSharedPreferences(Choice.PREFS, Context.MODE_PRIVATE).edit().clear().commit()
    }

    @Test
    fun drawnWithItsTrackerAndItsWords() {
        val id = host.createWidget(TodayWidget::class.java, R.layout.widget_image)
        assertNotNull(image(id).drawable)
        // Not chosen: the first tracker that is not a Cycle.
        assertTrue(image(id).contentDescription.toString(), image(id).contentDescription.startsWith("Humeur, "))
        write(null)
        BaseWidget.updateAll(ctx)
        assertEquals("Open Dian Dian", image(id).contentDescription)
    }

    @Test
    fun thePickerDrawsTheWidgetBeforeItCloses() {
        val id = host.createWidget(MonthWidget::class.java, R.layout.widget_image)
        val start = Intent(ctx, ChooseTrackerActivity::class.java).putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
        val picker = Robolectric.buildActivity(ChooseTrackerActivity::class.java, start).setup().get()
        // Every open tracker is offered, the Cycle included.
        assertEquals(listOf("Cycle", "Humeur", "Sommeil"), picker.rows().map { it.tag })
        picker.rows()[2].performClick()
        assertEquals("b", Choice.get(ctx, id))
        assertTrue(image(id).contentDescription.toString(), image(id).contentDescription.startsWith("Sommeil, "))
        assertEquals(Activity.RESULT_OK, shadowOf(picker).resultCode)
        assertEquals(id, shadowOf(picker).resultIntent.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, -1))
        assertTrue(picker.isFinishing)

        // Reconfigured: redrawn at once with the new choice.
        val again = Robolectric.buildActivity(ChooseTrackerActivity::class.java, start).setup().get()
        again.rows()[0].performClick()
        assertEquals("c", Choice.get(ctx, id))
        assertTrue(image(id).contentDescription.startsWith("Cycle, "))
    }

    @Test
    fun aPickerLeftWithoutAChoiceCancels() {
        val id = host.createWidget(TodayWidget::class.java, R.layout.widget_image)
        val start = Intent(ctx, ChooseTrackerActivity::class.java).putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
        val picker = Robolectric.buildActivity(ChooseTrackerActivity::class.java, start).setup().get()
        assertEquals(Activity.RESULT_CANCELED, shadowOf(picker).resultCode)
        assertNull(Choice.get(ctx, id))
    }

    @Test
    fun thePickerOnlyServesOurOwnWidgets() {
        // Final review, m3: the picker is exported (the launcher starts it);
        // an id that is not one of our three widgets with a tracker lists
        // nothing and writes nothing.
        val list = host.createWidget(TrackersWidget::class.java, R.layout.widget_image)
        for (id in listOf(4242, list)) {
            val start = Intent(ctx, ChooseTrackerActivity::class.java).putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
            val picker = Robolectric.buildActivity(ChooseTrackerActivity::class.java, start).setup().get()
            assertTrue(picker.isFinishing)
            assertNull(picker.findViewById<View>(R.id.widget_choices))
            assertEquals(Activity.RESULT_CANCELED, shadowOf(picker).resultCode)
            assertNull(Choice.get(ctx, id))
        }
    }

    @Test
    fun theTrackersRowsOpenTheirTracker() {
        val id = host.createWidget(TrackersWidget::class.java, R.layout.widget_image)
        val view = host.getViewFor(id)
        val rows = listOf(R.id.row0, R.id.row1, R.id.row2, R.id.row3).map { view.findViewById<View>(it) }
        fun tapped(v: View): String? {
            v.performClick()
            return shadowOf(ctx as android.app.Application).nextStartedActivity?.dataString
        }
        assertEquals("mydiandian://widget/today?w=trackers&t=a", tapped(rows[0]))
        assertEquals("mydiandian://widget/today?w=trackers&t=b", tapped(rows[1]))
        assertTrue(rows[0].contentDescription.startsWith("Humeur, "))
        // Two trackers: the other rows open the list, as the rest of the widget.
        assertEquals("mydiandian://widget/list?w=trackers", tapped(rows[2]))
        assertEquals("mydiandian://widget/list?w=trackers", tapped(image(id)))
    }

    @Test
    fun theOtherWidgetsOpenTheirPeriod() {
        val year = host.createWidget(YearWidget::class.java, R.layout.widget_image)
        image(year).performClick()
        assertEquals("mydiandian://widget/year?w=year&t=a", shadowOf(ctx as android.app.Application).nextStartedActivity?.dataString)
        val today = host.createWidget(TodayWidget::class.java, R.layout.widget_image)
        image(today).performClick()
        assertEquals("mydiandian://widget/today?w=today&t=a", shadowOf(ctx as android.app.Application).nextStartedActivity?.dataString)
        // No session: the app opens as from its icon.
        write(null)
        BaseWidget.updateAll(ctx)
        image(today).performClick()
        val started = shadowOf(ctx as android.app.Application).nextStartedActivity
        assertNotNull(started)
        assertNull(started.data)
    }

    @Test
    fun aDeletedWidgetForgetsItsChoice() {
        val id = host.createWidget(TodayWidget::class.java, R.layout.widget_image)
        Choice.set(ctx, id, "b")
        TodayWidget().onDeleted(ctx, intArrayOf(id))
        assertNull(Choice.get(ctx, id))
    }

    @Test
    fun midnightIsArmedAtEachDraw() {
        host.createWidget(YearWidget::class.java, R.layout.widget_image)
        val alarms = shadowOf(ctx.getSystemService(AlarmManager::class.java)).scheduledAlarms
        assertEquals(1, alarms.size)
        assertEquals(AlarmManager.RTC, alarms[0].type)
        assertEquals(Midnight.next(ZonedDateTime.now()).toInstant().toEpochMilli(), alarms[0].triggerAtTime)
        // The alarm, the clock, the time zone or the language: the four kinds redrawn.
        val id = host.createWidget(TodayWidget::class.java, R.layout.widget_image)
        write(Fixtures.json(listOf(Fixtures.tracker("z", "Lecture"))))
        TimeChangedReceiver().onReceive(ctx, Intent(Intent.ACTION_TIMEZONE_CHANGED))
        assertTrue(image(id).contentDescription.startsWith("Lecture, "))
    }

    @Test
    fun sizes() {
        // Portrait: min width × max height; landscape: max width × min height (dp → px).
        val options = Bundle().apply {
            putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 150); putInt(AppWidgetManager.OPTION_APPWIDGET_MAX_WIDTH, 200)
            putInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT, 100); putInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 180)
        }
        assertEquals(300 to 360, Sizes.of(options, landscape = false, infoPx = null, density = 2f, defaultDp = 110 to 110))
        assertEquals(400 to 200, Sizes.of(options, landscape = true, infoPx = null, density = 2f, defaultDp = 110 to 110))
        // First update, no options yet: the provider's minimum, else the kind's default.
        assertEquals(330 to 330, Sizes.of(Bundle(), landscape = false, infoPx = 330 to 330, density = 3f, defaultDp = 110 to 110))
        assertEquals(330 to 750, Sizes.of(Bundle(), landscape = false, infoPx = null, density = 3f, defaultDp = 110 to 250))
        // A bitmap past what a widget may carry is drawn at a lower density.
        assertEquals(1f, Sizes.fit(1000, 1000, maxBytes = 8_000_000), 0f)
        val f = Sizes.fit(4000, 4000, maxBytes = 16_000_000)
        assertTrue(f < 1f && (4000 * f).toInt() * (4000 * f).toInt() * 4 <= 16_000_000)
    }

    @Test
    fun colorWidgetTaps() {
        // Lot 2, widget 5: a colour's zone sends the receiver the tracker, the
        // colour and the day the image was drawn for; the zones past the
        // legend take nothing; « … » and a noted day's colour open the day.
        val index = java.time.temporal.ChronoUnit.DAYS.between(java.time.LocalDate.of(2025, 12, 25), today).toInt()
        val three = listOf("#FFD43B" to "Repos", "#8CE99A" to "Séance", "#74C0FC" to "")
        write(Fixtures.json(listOf(Fixtures.tracker("a", "Sport", palette = three))))
        val id = host.createWidget(ColorWidget::class.java, R.layout.widget_color)
        val app = shadowOf(ctx as android.app.Application)
        fun slots() = SLOTS.map { host.getViewFor(id).findViewById<View>(it) }
        fun sent(v: View): Intent {
            v.performClick()
            return app.broadcastIntents.last()
        }
        for (i in 0..2) {
            val intent = sent(slots()[i])
            assertEquals(ColorReceiver::class.java.name, intent.component?.className)
            assertEquals("a", intent.getStringExtra(ColorReceiver.TRACKER))
            assertEquals("l$i", intent.getStringExtra(ColorReceiver.LEGEND))
            assertEquals(today.toString(), intent.getStringExtra(ColorReceiver.DAY))
        }
        assertEquals(listOf(View.VISIBLE, View.VISIBLE, View.VISIBLE, View.INVISIBLE, View.INVISIBLE), slots().map { it.visibility })
        assertEquals("Colorier\u00A0: Repos", slots()[0].contentDescription)
        assertEquals("Colorier\u00A0: Couleur 3", slots()[2].contentDescription)
        assertTrue(image(id).contentDescription.toString(), image(id).contentDescription.startsWith("Sport, "))
        image(id).performClick()
        assertEquals("mydiandian://widget/today?w=color&t=a", app.nextStartedActivity?.dataString)

        // Seven colours: the first four, and « … » opens the day.
        val seven = (0..6).map { "#1${it}1${it}1$it" to "C$it" }
        write(Fixtures.json(listOf(Fixtures.tracker("a", "Sport", palette = seven))))
        BaseWidget.updateAll(ctx)
        assertEquals("l3", sent(slots()[3]).getStringExtra(ColorReceiver.LEGEND))
        slots()[4].performClick()
        assertEquals("mydiandian://widget/day?w=color&t=a", app.nextStartedActivity?.dataString)
        assertEquals("Toutes les couleurs, dans Dian Dian", slots()[4].contentDescription)

        // Today Séance with a comment: Séance opens the day (clearing would lose it), Repos still colours.
        write(Fixtures.json(listOf(Fixtures.tracker("a", "Sport", palette = three, set = mapOf(index to 1), noted = listOf(index)))))
        BaseWidget.updateAll(ctx)
        val before = app.broadcastIntents.size
        slots()[1].performClick()
        assertEquals("mydiandian://widget/day?w=color&t=a", app.nextStartedActivity?.dataString)
        assertEquals(before, app.broadcastIntents.size)
        assertEquals("Séance, choisi", slots()[1].contentDescription)
        assertEquals("l0", sent(slots()[0]).getStringExtra(ColorReceiver.LEGEND))

        // No colour in the legend: no zone; the whole widget opens the tracker.
        write(Fixtures.json(listOf(Fixtures.tracker("a", "Sport", palette = emptyList()))))
        BaseWidget.updateAll(ctx)
        assertTrue(slots().all { it.visibility == View.INVISIBLE })

        // Its picker, as widget 1's.
        val start = Intent(ctx, ChooseTrackerActivity::class.java).putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, id)
        val picker = Robolectric.buildActivity(ChooseTrackerActivity::class.java, start).setup().get()
        assertEquals(listOf("Sport"), picker.rows().map { it.tag })
    }

    private val SLOTS = listOf(R.id.slot0, R.id.slot1, R.id.slot2, R.id.slot3, R.id.slot4)

    @Test
    fun colorWidgetZonesStayOverTheDrawnButtons() {
        // Final review of lot 2: a launcher that draws widget 5 at another
        // size than it said (here 364 wide for an image drawn 276 wide) must
        // not move the drawn colours off their zones — the image stretches
        // with them instead of being centred between bars.
        val root = android.view.LayoutInflater.from(ctx).inflate(R.layout.widget_color, null) as ViewGroup
        val image = root.findViewById<ImageView>(R.id.image)
        image.setImageBitmap(android.graphics.Bitmap.createBitmap(276, 170, android.graphics.Bitmap.Config.ARGB_8888))
        val drawnW = image.drawable.intrinsicWidth
        fun exactly(px: Int) = View.MeasureSpec.makeMeasureSpec(px, View.MeasureSpec.EXACTLY)
        root.measure(exactly(364), exactly(170))
        root.layout(0, 0, 364, 170)
        Painter.colorSlots(drawnW).forEachIndexed { i, drawn ->
            val p = shown(image, (drawn.first + drawn.last + 1) / 2f, image.drawable.intrinsicHeight * 0.6f)
            val zone = root.findViewById<View>(SLOTS[i])
            val left = zone.left + (zone.parent as View).left
            assertTrue("colour $i drawn at ${p[0]}, its zone ${left}..${left + zone.width}", p[0] >= left && p[0] < left + zone.width)
        }
    }

    @Test
    fun trackersWidgetRowsStayOverTheDrawnRows() {
        // The same for widget 2's rows (lot 1, out of lot): a launcher that
        // draws it taller than it said must not move the drawn rows off the
        // zones that open them.
        val root = android.view.LayoutInflater.from(ctx).inflate(R.layout.widget_image, null) as ViewGroup
        root.findViewById<View>(R.id.rows).visibility = View.VISIBLE
        val image = root.findViewById<ImageView>(R.id.image)
        image.setImageBitmap(android.graphics.Bitmap.createBitmap(364, 170, android.graphics.Bitmap.Config.ARGB_8888))
        fun exactly(px: Int) = View.MeasureSpec.makeMeasureSpec(px, View.MeasureSpec.EXACTLY)
        root.measure(exactly(364), exactly(300))
        root.layout(0, 0, 364, 300)
        Painter.rowsOf(image.drawable.intrinsicHeight).forEachIndexed { i, drawn ->
            val p = shown(image, 182f, (drawn.first + drawn.last + 1) / 2f)
            val zone = root.findViewById<View>(listOf(R.id.row0, R.id.row1, R.id.row2, R.id.row3)[i])
            val top = zone.top + (zone.parent as View).top
            assertTrue("row $i drawn at ${p[1]}, its zone ${top}..${top + zone.height}", p[1] >= top && p[1] < top + zone.height)
        }
    }

    /** Where the view shows a point of its image: as ImageView draws, the drawable's bounds, then its matrix. */
    private fun shown(image: ImageView, x: Float, y: Float): FloatArray {
        val d = image.drawable
        val b = d.bounds
        val p = floatArrayOf(b.left + x * b.width() / d.intrinsicWidth, b.top + y * b.height() / d.intrinsicHeight)
        image.imageMatrix.mapPoints(p)
        return p
    }

    private fun ChooseTrackerActivity.rows(): List<View> {
        val list = findViewById<ViewGroup>(R.id.widget_choices)
        return (0 until list.childCount).map { list.getChildAt(it) }
    }
}
