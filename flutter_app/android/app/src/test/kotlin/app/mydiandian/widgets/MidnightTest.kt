package app.mydiandian.widgets

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.ZoneId
import java.time.ZonedDateTime

// Chantier 12, task 7: the widgets are redrawn at the next local midnight.
class MidnightTest {
    private val paris = ZoneId.of("Europe/Paris")

    @Test
    fun nextMidnight() {
        assertEquals(ZonedDateTime.of(2026, 12, 10, 0, 0, 0, 0, paris), Midnight.next(ZonedDateTime.of(2026, 12, 9, 23, 59, 30, 0, paris)))
        assertEquals(ZonedDateTime.of(2027, 1, 1, 0, 0, 0, 0, paris), Midnight.next(ZonedDateTime.of(2026, 12, 31, 0, 0, 0, 0, paris)))
        // The days the clocks change: still the local midnight (23 and 25 hours later).
        assertEquals(ZonedDateTime.of(2026, 3, 30, 0, 0, 0, 0, paris), Midnight.next(ZonedDateTime.of(2026, 3, 29, 0, 0, 0, 0, paris)))
        assertEquals(ZonedDateTime.of(2026, 10, 26, 0, 0, 0, 0, paris), Midnight.next(ZonedDateTime.of(2026, 10, 25, 0, 30, 0, 0, paris)))
        // Where midnight itself is skipped (Chile, first Sunday of September): the day's first instant.
        val santiago = ZoneId.of("America/Santiago")
        val next = Midnight.next(ZonedDateTime.of(2026, 9, 5, 23, 0, 0, 0, santiago))
        assertEquals(LocalDate.of(2026, 9, 6), next.toLocalDate())
        assertTrue(next.toLocalTime().hour <= 1)
    }
}
