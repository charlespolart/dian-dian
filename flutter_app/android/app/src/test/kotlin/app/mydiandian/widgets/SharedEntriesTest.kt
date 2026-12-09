package app.mydiandian.widgets

import android.content.Context
import androidx.test.core.app.ApplicationProvider
import org.junit.Assert.assertEquals
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

// Chantier 12, lot 2: the shared storage's entries, as Dart reads and
// removes them (the gestures made on widget 5).
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class SharedEntriesTest {
    private val ctx get() = ApplicationProvider.getApplicationContext<Context>()

    @Test
    fun entriesByPrefixThenRemoved() {
        ctx.getSharedPreferences(WidgetSummary.PREFS, Context.MODE_PRIVATE).edit()
            .putString("dd_widget_gesture.a", "{\"id\":\"a\"}")
            .putString("dd_widget_gesture.b", "{\"id\":\"b\"}")
            .putString(WidgetSummary.KEY, "{}")
            .putInt("dd_widget_gesture.n", 3)
            .commit()
        assertEquals(mapOf("dd_widget_gesture.a" to "{\"id\":\"a\"}", "dd_widget_gesture.b" to "{\"id\":\"b\"}"), SharedEntries.entries(ctx, "dd_widget_gesture."))
        SharedEntries.remove(ctx, listOf("dd_widget_gesture.a", "missing"))
        assertEquals(setOf("dd_widget_gesture.b"), SharedEntries.entries(ctx, "dd_widget_gesture.").keys)
        assertEquals("{}", ctx.getSharedPreferences(WidgetSummary.PREFS, Context.MODE_PRIVATE).getString(WidgetSummary.KEY, null))
    }

    @Test
    fun theRunningAppIsTold() {
        var told = 0
        SharedEntries.listener = { told++ }
        SharedEntries.tellApp()
        SharedEntries.listener = null
        SharedEntries.tellApp()
        assertEquals(1, told)
    }
}
