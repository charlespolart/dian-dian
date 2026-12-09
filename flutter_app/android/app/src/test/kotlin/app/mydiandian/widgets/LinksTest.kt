package app.mydiandian.widgets

import android.content.Intent
import android.net.Uri
import androidx.test.core.app.ApplicationProvider
import app.mydiandian.MainActivity
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.RobolectricTestRunner
import org.robolectric.annotation.Config

// Chantier 12, task 7: the widgets' links, and what the app keeps of them.
@RunWith(RobolectricTestRunner::class)
@Config(sdk = [35])
class LinksTest {
    @Test
    fun link() {
        assertEquals("mydiandian://widget/today?w=today&t=abc-1", Links.uri("today", "today", "abc-1").toString())
        assertEquals("mydiandian://widget/list?w=trackers", Links.uri("list", "trackers").toString())
        assertEquals("mydiandian://widget/year?w=year&t=a%26b", Links.uri("year", "year", "a&b").toString())
    }

    @Test
    fun onlyWidgetLinks() {
        assertTrue(Links.isWidgetLink(Uri.parse("mydiandian://widget/month?w=month&t=x")))
        assertFalse(Links.isWidgetLink(Uri.parse("mydiandian://other/month")))
        assertFalse(Links.isWidgetLink(Uri.parse("https://widget/month")))
        assertFalse(Links.isWidgetLink(null))
    }

    @Test
    fun launchReplay() {
        val link = "mydiandian://widget/today?w=today&t=x"
        val tap = Intent(Intent.ACTION_VIEW, Uri.parse(link))
        assertEquals(link, Links.launchLink(tap, restored = false))
        // Reopened from Recents, or recreated after the process died: not a new tap.
        assertNull(Links.launchLink(Intent(tap).addFlags(Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY), restored = false))
        assertNull(Links.launchLink(tap, restored = true))
        assertNull(Links.launchLink(Intent(Intent.ACTION_MAIN), restored = false))
        assertNull(Links.launchLink(Intent(Intent.ACTION_VIEW, Uri.parse("https://example.com")), restored = false))
        assertNull(Links.launchLink(null, restored = false))
    }

    @Test
    fun theTapOpensTheAppInPlace() {
        val ctx = ApplicationProvider.getApplicationContext<android.content.Context>()
        val intent = Links.intent(ctx, Links.uri("month", "month", "x"))
        assertEquals(MainActivity::class.java.name, intent.component?.className)
        assertEquals(Intent.ACTION_VIEW, intent.action)
        val flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP
        assertEquals(flags, intent.flags and flags)
        // No link (no session, no tracker): the app opens as from its icon.
        assertNull(Links.intent(ctx, null).data)
    }
}
