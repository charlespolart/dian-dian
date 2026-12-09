package app.mydiandian.widgets

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import androidx.test.core.app.ApplicationProvider
import org.json.JSONArray
import org.json.JSONObject
import org.junit.After
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Before
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.time.Instant
import java.time.LocalDate
import java.time.ZoneId

// Chantier 12, lot 2: a tap on widget 5 (spec « Le geste », « Le chemin du
// geste », « Les rappels »): the gesture written in the app's preferences,
// laid over the summary at every load, and the reminders it made pointless
// cancelled. As iOS's WidgetGestureTests.
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class GestureTest {
    private val ctx get() = ApplicationProvider.getApplicationContext<Context>()
    private val prefs get() = ctx.getSharedPreferences(WidgetSummary.PREFS, Context.MODE_PRIVATE)
    private val paris = ZoneId.of("Europe/Paris")

    /** Wednesday 9 December 2026, noon in Paris. */
    private val now = Instant.parse("2026-12-09T11:00:00Z")
    private val today = LocalDate.of(2026, 12, 9)
    private val todayIndex = 349
    private val legend = listOf("#FFD43B" to "Repos", "#8CE99A" to "Séance", "#74C0FC" to "Long")
    private val cancelled = mutableListOf<Int>()

    @Before
    fun fresh() {
        prefs.edit().clear().commit()
        cancelled.clear()
    }

    @After
    fun quiet() {
        SharedEntries.listener = null
    }

    /** u1's summary: p1 and p2, « tous les jours », legend l0 Repos, l1 Séance, l2 Long. */
    private fun write(colors: List<Pair<String, String>> = emptyList(), set: Map<Int, Int> = emptyMap(), noted: List<Int> = emptyList(), account: String = "u1") {
        val json = Fixtures.json(listOf(
            Fixtures.tracker("p1", "Sport", set = set, palette = colors, legend = legend, noted = noted),
            Fixtures.tracker("p2", "Lecture", palette = emptyList(), legend = legend),
        ), account = account)
        prefs.edit().putString(WidgetSummary.KEY, json).commit()
    }

    private fun tap(legend: String, tracker: String = "p1", day: LocalDate = today, at: Instant = now) =
        Gestures.tap(ctx, tracker, legend, day, at, paris) { cancelled.add(it) }

    private val entries: List<JSONObject>
        get() = SharedEntries.entries(ctx, Gestures.PREFIX).values.map(::JSONObject).sortedWith(compareBy({ it.getLong("t") }, { it.getString("id") }))

    private fun shown(day: LocalDate = today, tracker: String = "p1"): WidgetSummary.Colour? {
        val t = WidgetSummary.load(ctx)!!.trackers.first { it.id == tracker }
        return t.color(day)?.let { t.colors[it] }
    }

    @Test
    fun setThenOverlay() {
        write()
        assertTrue(tap("l1"))
        val e = entries.single()
        assertEquals("u1", e.getString("account"))
        assertEquals("p1", e.getString("tracker"))
        assertEquals("2026-12-09", e.getString("day"))
        assertEquals("#8CE99A", e.getString("c"))
        assertEquals("l1", e.getString("l"))
        assertTrue(e.isNull("before"))
        assertFalse(e.getBoolean("noted"))
        assertEquals(now.toEpochMilli(), e.getLong("t"))
        assertEquals(e.toString(), prefs.getString(Gestures.PREFIX + e.getString("id"), null)?.let { JSONObject(it).toString() })
        assertEquals(WidgetSummary.color("#8CE99A"), shown()?.c)
        assertEquals("Séance", shown()?.l)
        assertEquals("l1", shown()?.id)
        assertNull(shown(tracker = "p2"))
    }

    @Test
    fun twoQuickTaps() {
        write()
        assertTrue(tap("l1"))
        assertTrue(tap("l1", at = now.plusSeconds(1)))
        assertEquals(2, entries.size)
        assertTrue(entries[1].isNull("c"))
        assertTrue(entries[1].isNull("l"))
        assertEquals("#8CE99A", entries[1].getString("before"))
        assertNull(shown())
    }

    @Test
    fun tapsStayInOrderWhenTheClockGoesBack() {
        write()
        assertTrue(tap("l1"))
        assertTrue(tap("l0", at = now.minusSeconds(10)))
        assertEquals("the later tap stays later", listOf("#8CE99A", "#FFD43B"), entries.map { it.getString("c") })
        assertEquals("#8CE99A", entries[1].getString("before"))
        assertEquals("#FFD43B", shown()?.hex)
    }

    @Test
    fun replace() {
        write(colors = listOf("#8CE99A" to "Séance"), set = mapOf(todayIndex to 0))
        assertTrue(tap("l0"))
        assertEquals("#8CE99A", entries.single().getString("before"))
        assertEquals(WidgetSummary.color("#FFD43B"), shown()?.c)
        assertEquals("Repos", shown()?.l)
    }

    @Test
    fun commentedDayIsNotCleared() {
        write(colors = listOf("#8CE99A" to "Séance"), set = mapOf(todayIndex to 0), noted = listOf(todayIndex))
        assertFalse(tap("l1"))
        assertTrue(entries.isEmpty())
        assertTrue(tap("l0"))
        assertTrue(entries.single().getBoolean("noted"))
        assertEquals(WidgetSummary.color("#FFD43B"), shown()?.c)
    }

    @Test
    fun shownDay() {
        write()
        assertTrue(tap("l1", day = today.minusDays(1)))
        assertEquals(WidgetSummary.color("#8CE99A"), shown(today.minusDays(1))?.c)
        assertNull(shown())
        assertFalse(tap("l1", day = today.minusDays(2)))
        assertFalse(tap("l1", day = today.plusDays(1)))
        assertFalse(tap("l9"))
        assertFalse(tap("l1", tracker = "gone"))
        assertEquals(1, entries.size)
    }

    @Test
    fun otherAccountIgnored() {
        write()
        prefs.edit()
            .putString("${Gestures.PREFIX}x", """{"id":"x","account":"B","tracker":"p1","day":"2026-12-09","c":"#8CE99A","l":"l1","before":null,"noted":false,"t":1}""")
            .putString("${Gestures.PREFIX}y", "not json")
            .commit()
        assertNull(shown())
        write(account = "B")
        assertEquals(WidgetSummary.color("#8CE99A"), shown()?.c)
    }

    @Test
    fun noSessionNoGesture() {
        assertFalse(tap("l1"))
        assertTrue(entries.isEmpty())
    }

    /** The plan the app leaves: at as Dart writes it. */
    private fun plan(items: List<Triple<Int, Long, Pair<String, List<String>>>>, account: String = "u1"): Map<Int, String> {
        val at = items.associate { (id, seconds) -> id to now.plusSeconds(seconds).toString().replace("Z", ".000Z") }
        val json = JSONObject().put("account", account).put("items", JSONArray(items.map { (id, _, rest) ->
            JSONObject().put("id", id).put("at", at[id]).put("day", rest.first).put("trackers", JSONArray(rest.second))
        }))
        prefs.edit().putString(Gestures.REMINDERS, json.toString()).commit()
        return at
    }

    private val notes get() = SharedEntries.entries(ctx, Gestures.CANCELLED)

    @Test
    fun remindersCancelled() {
        write()
        val at = plan(listOf(
            Triple(1, 3600L, "2026-12-09" to listOf("p1")),
            Triple(2, 7200L, "2026-12-09" to listOf("p1", "p2")),
            Triple(3, 86400L, "2026-12-10" to listOf("p1")),
            Triple(4, -3600L, "2026-12-09" to listOf("p1")),
            Triple(9, 10 * 86400L, "2026-12-19" to emptyList()),
        ))
        tap("l1")
        assertEquals(listOf(1, 9), cancelled)
        assertEquals(mapOf("${Gestures.CANCELLED}1@${at[1]}" to at[1], "${Gestures.CANCELLED}9@${at[9]}" to at[9]), notes)
        tap("l0", tracker = "p2")
        assertEquals("the last tracker it waited for", listOf(1, 9, 2), cancelled)
        tap("l0", tracker = "p2")
        assertEquals("a clear cancels nothing", listOf(1, 9, 2), cancelled)
        assertEquals(3, notes.size)
    }

    @Test
    fun remindersOfAnotherAccountUntouched() {
        write()
        plan(listOf(Triple(1, 3600L, "2026-12-09" to listOf("p1")), Triple(9, 864000L, "2026-12-19" to emptyList())), account = "B")
        tap("l1")
        assertEquals(emptyList<Int>(), cancelled)
        assertTrue(notes.isEmpty())
    }

    @Test
    fun theSystemsAlarmAndThePluginsCacheLoseTheReminder() {
        // flutter_local_notifications 23: its alarm, a broadcast of request
        // code <id> to its receiver; its cache, a JSON list kept for reboots.
        val receiver = Intent().setClassName(ctx, "com.dexterous.flutterlocalnotifications.ScheduledNotificationReceiver")
        val alarms = ctx.getSystemService(AlarmManager::class.java)
        for (id in listOf(1, 3)) {
            alarms.set(AlarmManager.RTC_WAKEUP, now.toEpochMilli() + id * 3_600_000L,
                PendingIntent.getBroadcast(ctx, id, receiver, PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE))
        }
        val three = """{"id":3,"title":null,"body":"Sport","icon":"@mipmap/ic_launcher","millisecondsSinceEpoch":1765000000000}"""
        ctx.getSharedPreferences("scheduled_notifications", Context.MODE_PRIVATE).edit()
            .putString("scheduled_notifications", """[{"id":1,"body":"Humeur"},$three]""").commit()
        ReminderCancel.cancel(ctx, 1)
        assertEquals(1, shadowOf(alarms).scheduledAlarms.size)
        val left = JSONArray(ctx.getSharedPreferences("scheduled_notifications", Context.MODE_PRIVATE).getString("scheduled_notifications", null))
        assertEquals(1, left.length())
        assertEquals(JSONObject(three).toString(), left.getJSONObject(0).toString())
        assertEquals("@mipmap/ic_launcher", left.getJSONObject(0).getString("icon"))
        assertTrue(left.getJSONObject(0).isNull("title"))
        ReminderCancel.cancel(ctx, 7) // nothing of it: nothing happens
        assertEquals(1, shadowOf(alarms).scheduledAlarms.size)
    }

    @Test
    fun aGestureWakesTheApp() {
        write()
        var told = 0
        SharedEntries.listener = { told++ }
        val intent = Intent(ctx, ColorReceiver::class.java)
            .putExtra(ColorReceiver.TRACKER, "p1").putExtra(ColorReceiver.LEGEND, "l1").putExtra(ColorReceiver.DAY, WidgetSummary.today().toString())
        ColorReceiver().onReceive(ctx, intent)
        assertEquals(1, told)
        assertEquals(1, entries.size)
    }
}
