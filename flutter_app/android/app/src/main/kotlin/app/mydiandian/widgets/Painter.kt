package app.mydiandian.widgets

import android.content.Context
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.DashPathEffect
import android.graphics.Paint
import android.graphics.RectF
import android.text.Layout
import android.text.StaticLayout
import android.text.TextPaint
import android.text.TextUtils
import app.mydiandian.R
import java.time.LocalDate

/**
 * Each widget drawn into one bitmap (chantier 12): Android's widgets cannot
 * use the app's fonts, so the whole face is an image — the mock-ups' layout
 * in their points, scaled to the widget's size (plan amendment A4).
 */
object Painter {
    /** Widget 2's vertical bands in the mock-up's 170 pt: top, header, four rows, bottom. */
    val BANDS = listOf(14, 24, 30, 30, 30, 30, 12)

    private val bounds = BANDS.runningFold(0) { a, b -> a + b }

    /** Widget 2's four rows, in pixels of a widget [hPx] high (its click areas share them). */
    fun rowsOf(hPx: Int): List<IntRange> = (2..5).map { i -> (bounds[i] * hPx / 170) until (bounds[i + 1] * hPx / 170) }

    /** Its header band (a tap opens the list). */
    fun headerOf(hPx: Int): IntRange = (bounds[1] * hPx / 170) until (bounds[2] * hPx / 170)

    /**
     * Widget 5's columns, in 276 parts of its width (res/layout/widget_color.xml):
     * the day, five colours, the margin. A colour's zone is 40 dp wide from
     * 4×2's 276 dp, more as the widget widens.
     */
    val COLOR_COLUMNS = listOf(62, 40, 40, 40, 40, 40, 14)

    /** Its rows, in 170 parts of its height: the header, then the colours' zones. */
    val COLOR_ROWS = listOf(40, 130)

    /** A LinearLayout's shares of [total] pixels by [weights], in its own float arithmetic. */
    private fun shares(total: Int, weights: List<Int>): List<Int> {
        var remaining = total
        var sum = weights.sum().toFloat()
        return weights.map { w ->
            val share = (w.toFloat() * remaining / sum).toInt()
            remaining -= share
            sum -= w
            share
        }
    }

    /** The five colours' zones across a widget [wPx] wide, in pixels (its tap zones share them). */
    fun colorSlots(wPx: Int): List<IntRange> {
        val starts = shares(wPx, COLOR_COLUMNS).runningFold(0) { a, b -> a + b }
        return (1..5).map { starts[it] until starts[it + 1] }
    }

    /** Their band down a widget [hPx] high: below the header, to the bottom. */
    fun colorBand(hPx: Int): IntRange = shares(hPx, COLOR_ROWS)[0] until hPx

    fun today(ctx: Context, s: WidgetSummary?, trackerId: String?, day: LocalDate, wPx: Int, hPx: Int, density: Float): Bitmap =
        draw(ctx, s, wPx, hPx, density, 170f, 170f) { pen ->
            val t = s?.tracker(trackerId) ?: return@draw false
            pen.todayFace(s, t, day)
            true
        }

    fun month(ctx: Context, s: WidgetSummary?, trackerId: String?, day: LocalDate, wPx: Int, hPx: Int, density: Float): Bitmap =
        draw(ctx, s, wPx, hPx, density, 170f, 170f) { pen ->
            val t = s?.tracker(trackerId) ?: return@draw false
            pen.monthFace(s, t, day)
            true
        }

    fun year(ctx: Context, s: WidgetSummary?, trackerId: String?, day: LocalDate, wPx: Int, hPx: Int, density: Float): Bitmap =
        draw(ctx, s, wPx, hPx, density, 364f, 382f) { pen ->
            val t = s?.tracker(trackerId) ?: return@draw false
            pen.yearFace(s, t, day)
            true
        }

    fun trackers(ctx: Context, s: WidgetSummary?, day: LocalDate, wPx: Int, hPx: Int, density: Float): Bitmap =
        draw(ctx, s, wPx, hPx, density, 364f, 170f) { pen ->
            if (s == null || s.listed.isEmpty()) return@draw false
            pen.trackersFace(s, day, wPx, hPx)
            true
        }

    fun color(ctx: Context, s: WidgetSummary?, trackerId: String?, day: LocalDate, wPx: Int, hPx: Int, density: Float): Bitmap =
        draw(ctx, s, wPx, hPx, density, 364f, 170f) { pen ->
            val t = s?.tracker(trackerId) ?: return@draw false
            pen.colorFace(s, t, day, wPx, hPx)
            true
        }

    /** The shell, then the face; no session or no tracker: the message. */
    private fun draw(
        ctx: Context, s: WidgetSummary?, wPx: Int, hPx: Int, density: Float, w: Float, h: Float, face: (Pen) -> Boolean,
    ): Bitmap {
        if (wPx <= 0 || hPx <= 0) return Bitmap.createBitmap(1, 1, Bitmap.Config.ARGB_8888)
        val bitmap = Bitmap.createBitmap(wPx, hPx, Bitmap.Config.ARGB_8888)
        val canvas = Canvas(bitmap)
        val theme = s?.theme ?: FALLBACK
        val paint = Paint(Paint.ANTI_ALIAS_FLAG)
        val radius = minOf(16 * density, wPx / 2f, hPx / 2f)
        paint.color = theme.shell
        canvas.drawRoundRect(RectF(0f, 0f, wPx.toFloat(), hPx.toFloat()), radius, radius, paint)
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = density
        paint.color = theme.border
        canvas.drawRoundRect(RectF(density / 2, density / 2, wPx - density / 2, hPx - density / 2), radius, radius, paint)
        val scale = minOf(wPx / w, hPx / h)
        val pen = Pen(ctx, canvas, theme, scale, (wPx - w * scale) / 2, (hPx - h * scale) / 2, w, h)
        if (!face(pen)) {
            val text = if (s == null) ctx.getString(R.string.widget_open) else s.words.text("noTracker")
            Pen(ctx, canvas, theme, minOf(wPx / 170f, hPx / 170f), 0f, 0f, wPx / minOf(wPx / 170f, hPx / 170f), hPx / minOf(wPx / 170f, hPx / 170f))
                .placeholder(text)
        }
        return bitmap
    }

    /** No summary (no session): the app's default theme. */
    private val FALLBACK = WidgetSummary.Theme(
        WidgetSummary.color("#FAF5EA"), WidgetSummary.color("#D8CDB5"), WidgetSummary.color("#6A6880"),
        WidgetSummary.color("#8080A8"), WidgetSummary.color("#EFE8D0"), WidgetSummary.color("#D0C8B0"),
    )
}

/** A day's dot style (the mock-ups'). */
private sealed class Dot {
    class Filled(val color: Int) : Dot()
    object Empty : Dot()
    object Coming : Dot()
    object ToColour : Dot()
    object Hidden : Dot()
}

private fun WidgetSummary.dot(t: WidgetSummary.Tracker, day: LocalDate, today: LocalDate): Dot = when {
    day.isAfter(today) -> Dot.Coming
    t.color(day) != null -> Dot.Filled(t.colors[t.color(day)!!].c)
    day == today && t.daily -> Dot.ToColour
    else -> Dot.Empty
}

/** Drawing in the mock-up's points: [s] pixels a point, from (ox, oy); the layout is [w] × [h] points. */
private class Pen(
    val ctx: Context, val canvas: Canvas, val theme: WidgetSummary.Theme, val s: Float, val ox: Float, val oy: Float, val w: Float, val h: Float,
) {
    private val paint = Paint(Paint.ANTI_ALIAS_FLAG)
    private val textPaint = TextPaint(Paint.ANTI_ALIAS_FLAG)

    fun x(pt: Float) = ox + pt * s
    fun y(pt: Float) = oy + pt * s

    /** A dot of [d] points centred at ([cx], [cy]) in pixels; today's ring when [ringed]. */
    fun dot(cxPx: Float, cyPx: Float, d: Float, style: Dot, ringed: Boolean, k: Float = s) {
        val r = d * k / 2
        paint.pathEffect = null
        when (style) {
            is Dot.Filled -> fill(cxPx, cyPx, r, style.color)
            Dot.Empty -> {
                fill(cxPx, cyPx, r, theme.dotEmpty)
                stroke(cxPx, cyPx, r - k / 2, theme.dotBorder, k)
            }
            Dot.Coming -> fill(cxPx, cyPx, r, (theme.dotEmpty and 0x00FFFFFF) or (0x8C shl 24))
            Dot.ToColour -> {
                val line = (if (d >= 40) 2f else 1.5f) * k
                val dash = (if (d >= 40) floatArrayOf(5f, 4f) else if (d >= 12) floatArrayOf(2.4f, 1.8f) else floatArrayOf(1.4f, 1.2f)).map { it * k }
                paint.pathEffect = DashPathEffect(dash.toFloatArray(), 0f)
                stroke(cxPx, cyPx, r - line / 2, theme.accent, line)
                paint.pathEffect = null
            }
            Dot.Hidden -> Unit
        }
        if (ringed && style !is Dot.ToColour) {
            val gap = (if (d >= 40) 3f else 2f) * k
            val line = (if (d >= 40) 2f else 1.5f) * k
            stroke(cxPx, cyPx, r + gap / 2, theme.shell, gap)
            stroke(cxPx, cyPx, r + gap + line / 2, theme.accent, line)
        }
    }

    private fun fill(cx: Float, cy: Float, r: Float, color: Int) {
        paint.style = Paint.Style.FILL
        paint.color = color
        canvas.drawCircle(cx, cy, r, paint)
    }

    private fun stroke(cx: Float, cy: Float, r: Float, color: Int, width: Float) {
        paint.style = Paint.Style.STROKE
        paint.strokeWidth = width
        paint.color = color
        canvas.drawCircle(cx, cy, r, paint)
    }

    /** One line of text whose top is at [topPx], cut with « … » past [maxPx]. */
    fun text(str: String, xPx: Float, topPx: Float, sizePt: Float, font: String, color: Int, align: Paint.Align = Paint.Align.LEFT, maxPx: Float = Float.MAX_VALUE, k: Float = s) {
        textPaint.typeface = Fonts.get(ctx, font)
        textPaint.textSize = sizePt * k
        textPaint.color = color
        textPaint.textAlign = align
        val line = TextUtils.ellipsize(str, textPaint, maxPx, TextUtils.TruncateAt.END).toString()
        canvas.drawText(line, xPx, topPx - textPaint.fontMetrics.ascent, textPaint)
    }

    fun width(str: String, sizePt: Float, font: String, k: Float = s): Float {
        textPaint.typeface = Fonts.get(ctx, font)
        textPaint.textSize = sizePt * k
        return textPaint.measureText(str)
    }

    fun lineHeight(sizePt: Float, font: String, k: Float = s): Float {
        textPaint.typeface = Fonts.get(ctx, font)
        textPaint.textSize = sizePt * k
        return textPaint.fontMetrics.let { it.descent - it.ascent }
    }

    /** A message of up to [lines] lines, centred on [centreY], [widthPx] wide. */
    fun paragraph(message: String, centreY: Float, widthPx: Float, sizePt: Float, lines: Int, k: Float = s) {
        val body = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = Fonts.get(ctx, Fonts.TEXT)
            textSize = sizePt * k
            color = theme.text
        }
        val layout = StaticLayout.Builder.obtain(message, 0, message.length, body, widthPx.toInt().coerceAtLeast(1))
            .setAlignment(Layout.Alignment.ALIGN_CENTER).setMaxLines(lines).setEllipsize(TextUtils.TruncateAt.END).build()
        canvas.save()
        canvas.translate((canvas.width - widthPx) / 2, centreY - layout.height / 2f)
        layout.draw(canvas)
        canvas.restore()
    }

    /** « DIAN DIAN » and a message, centred. */
    fun placeholder(message: String) {
        val title = lineHeight(11f, Fonts.NAME)
        // Its own paint: the layout keeps it, and text() below changes textPaint.
        val body = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            typeface = Fonts.get(ctx, Fonts.TEXT)
            textSize = 13 * s
            color = theme.text
        }
        val widthPx = ((w - 28) * s).toInt().coerceAtLeast(1)
        val layout = StaticLayout.Builder.obtain(message, 0, message.length, body, widthPx)
            .setAlignment(Layout.Alignment.ALIGN_CENTER).setMaxLines(3).build()
        val total = title + 8 * s + layout.height
        val top = (h * s - total) / 2
        text("DIAN DIAN", w * s / 2, top, 11f, Fonts.NAME, theme.text, Paint.Align.CENTER)
        canvas.save()
        canvas.translate(14 * s, top + title + 8 * s)
        layout.draw(canvas)
        canvas.restore()
    }

    // Widget 1: the header, today's dot in big and its label, the week.
    fun todayFace(sm: WidgetSummary, t: WidgetSummary.Tracker, today: LocalDate) {
        val date = sm.format(sm.words.text("dShort"), today)
        val dateW = width(date, 11f, Fonts.TEXT)
        text(date, x(156f), y(14f), 11f, Fonts.TEXT, theme.text, Paint.Align.RIGHT)
        text(t.name.uppercase(), x(14f), y(14f) + (lineHeight(11f, Fonts.TEXT) - lineHeight(11f, Fonts.NAME)) / 2, 11f, Fonts.NAME, theme.text,
            maxPx = 142 * s - dateW - 6 * s)
        val style = sm.dot(t, today, today)
        dot(x(85f), y(75f), 56f, style, ringed = style !is Dot.ToColour)
        if (style is Dot.ToColour) text("+", x(85f), y(75f) - lineHeight(22f, Fonts.PIXEL) / 2, 22f, Fonts.PIXEL, theme.accent, Paint.Align.CENTER)
        val label = when {
            t.color(today) != null -> t.colors[t.color(today)!!].l
            style is Dot.ToColour -> sm.words.text("toColour")
            else -> ""
        }
        if (label.isNotEmpty()) text(label, x(85f), y(109f), 13f, Fonts.TEXT, theme.text, Paint.Align.CENTER, maxPx = 142 * s)
        WidgetSummary.week(today).forEachIndexed { i, d ->
            dot(x(20f + i * 130f / 6), y(150f), 12f, sm.dot(t, d, today), ringed = d == today && sm.dot(t, d, today) !is Dot.ToColour)
        }
    }

    // Widget 3: the header, the weekday letters, the month in weeks.
    fun monthFace(sm: WidgetSummary, t: WidgetSummary.Tracker, today: LocalDate) {
        val month = sm.words.item("m", today.monthValue - 1).uppercase()
        val monthW = width(month, 10f, Fonts.PIXEL)
        text(month, x(158f), y(13f), 10f, Fonts.PIXEL, theme.text, Paint.Align.RIGHT)
        text(t.name.uppercase(), x(12f), y(13f), 10f, Fonts.NAME, theme.text, maxPx = 146 * s - monthW - 6 * s)
        val col = { j: Int -> x(12f + (j + 0.5f) * 146f / 7) }
        val todayColumn = today.dayOfWeek.value - 1
        for (j in 0..6) text(sm.words.item("wl", j), col(j), y(30f), 9f, Fonts.TEXT, if (j == todayColumn) theme.accent else theme.text, Paint.Align.CENTER)
        val grid = WidgetSummary.monthGrid(today)
        val weeks = grid.size / 7
        val gap = if (weeks > 5) 3f else 5f
        for (k in 0 until weeks) for (j in 0..6) {
            val d = grid[k * 7 + j] ?: continue
            val style = sm.dot(t, d, today)
            dot(col(j), y(53f + k * (14f + gap)), 14f, style, ringed = d == today && style !is Dot.ToColour)
        }
    }

    // Widget 4: the header, the month letters, the 12 × 31 grid.
    fun yearFace(sm: WidgetSummary, t: WidgetSummary.Tracker, today: LocalDate) {
        val year = today.year.toString()
        val yearW = width(year, 11f, Fonts.PIXEL)
        text(year, x(348f), y(14f), 11f, Fonts.PIXEL, theme.text, Paint.Align.RIGHT)
        text(t.name.uppercase(), x(16f), y(14f), 11f, Fonts.NAME, theme.text, maxPx = 332 * s - yearW - 6 * s)
        val col = { m: Int -> x(16f + (m + 0.5f) * 332f / 12) }
        for (m in 0..11) text(sm.words.item("ml", m), col(m), y(34f), 10f, Fonts.TEXT, if (m + 1 == today.monthValue) theme.accent else theme.text, Paint.Align.CENTER)
        for (m in 1..12) {
            val first = LocalDate.of(today.year, m, 1)
            for (d in 1..first.lengthOfMonth()) {
                val day = first.withDayOfMonth(d)
                val style = sm.dot(t, day, today)
                dot(col(m - 1), y(55.5f + (d - 1) * 10f), 7f, style, ringed = day == today && style !is Dot.ToColour)
            }
        }
    }

    // Widget 5: the header, the day's dot and its label on the left, the
    // legend's colours in their zones (Painter.colorSlots), their labels below.
    fun colorFace(sm: WidgetSummary, t: WidgetSummary.Tracker, today: LocalDate, wPx: Int, hPx: Int) {
        val sx = wPx / 364f
        val sy = hPx / 170f
        val k = minOf(sx, sy)
        val headerMid = 21 * sy
        val date = sm.format(sm.words.text("dMedium"), today)
        val dateW = width(date, 11f, Fonts.TEXT, k)
        text(date, wPx - 14 * sx, headerMid - lineHeight(11f, Fonts.TEXT, k) / 2, 11f, Fonts.TEXT, theme.text, Paint.Align.RIGHT, k = k)
        text(t.name.uppercase(), 14 * sx, headerMid - lineHeight(11f, Fonts.NAME, k) / 2, 11f, Fonts.NAME, theme.text,
            maxPx = wPx - 28 * sx - dateW - 6 * k, k = k)
        if (t.legend.isEmpty()) {
            paragraph(sm.words.text("noColour"), 92 * sy, wPx - 28 * sx, 13f, 2, k)
            return
        }
        // The row: the dots on one line, their labels on another (as iOS's 44 + 6 + label).
        val rowTop = 92 * sy - 33 * k
        val dotY = rowTop + 22 * k
        val labelTop = rowTop + 50 * k
        val slots = Painter.colorSlots(wPx)
        // The day between the margin and the first zone; its label inside them.
        val dayX = (14 * sx + slots[0].first) / 2
        val dayW = slots[0].first - 14 * sx - 4 * k
        val style = sm.dot(t, today, today)
        dot(dayX, dotY, 44f, style, ringed = false, k = k)
        if (style is Dot.ToColour) text("+", dayX, dotY - lineHeight(18f, Fonts.PIXEL, k) / 2, 18f, Fonts.PIXEL, theme.accent, Paint.Align.CENTER, k = k)
        val label = when {
            t.color(today) != null -> t.colors[t.color(today)!!].l
            style is Dot.ToColour -> sm.words.text("toColour")
            else -> ""
        }
        if (label.isNotEmpty()) text(label, dayX, labelTop, 10f, Fonts.TEXT, theme.text, Paint.Align.CENTER, maxPx = dayW, k = k)
        val current = t.color(today)?.let { t.colors[it].hex }
        ColorWidget.buttons(t).forEachIndexed { i, colour ->
            val zone = slots[i]
            val cx = (zone.first + zone.last + 1) / 2f
            // The dot and the ring of the day's colour within the zone.
            val d = minOf(44f, zone.count() / k - 10f)
            if (colour == null) {
                // « … »: three dots, the pixel fonts have no ellipsis.
                dot(cx, dotY, d, Dot.Empty, ringed = false, k = k)
                paint.style = Paint.Style.FILL
                paint.color = theme.accent
                val r = d / 18 * k
                val step = 2 * r + d / 11 * k
                for (j in -1..1) canvas.drawCircle(cx + j * step, dotY, r, paint)
                return@forEachIndexed
            }
            val picked = current != null && current.equals(colour.hex, ignoreCase = true)
            dot(cx, dotY, d, Dot.Filled(colour.c), ringed = picked, k = k)
            if (colour.l.isNotEmpty()) text(colour.l, cx, labelTop, 10f, Fonts.TEXT, theme.text, Paint.Align.CENTER, maxPx = zone.count() - 4 * k, k = k)
        }
    }

    // Widget 2: the date and the weekday letters, then a row a tracker; the
    // bands stretch with the height, the columns with the width.
    fun trackersFace(sm: WidgetSummary, today: LocalDate, wPx: Int, hPx: Int) {
        val sx = wPx / 364f
        val k = minOf(sx, hPx / 170f)
        val cx = { pt: Float -> pt * sx }
        val header = Painter.headerOf(hPx)
        val rows = Painter.rowsOf(hPx)
        val headerMid = (header.first + header.last + 1) / 2f - 4 * k
        val todayColumn = today.dayOfWeek.value - 1
        val col = { j: Int -> cx(141f + j * 32f) }
        text(sm.format(sm.words.text("dMedium"), today), cx(16f), headerMid - lineHeight(11f, Fonts.TEXT, k) / 2, 11f, Fonts.TEXT, theme.text,
            maxPx = cx(104f), k = k)
        for (j in 0..6) {
            text(sm.words.item("wl", j), col(j), headerMid - lineHeight(11f, Fonts.TEXT, k) / 2, 11f, Fonts.TEXT,
                if (j == todayColumn) theme.accent else theme.text, Paint.Align.CENTER, k = k)
        }
        val week = WidgetSummary.week(today)
        sm.listed.forEachIndexed { i, t ->
            val mid = (rows[i].first + rows[i].last + 1) / 2f - 4 * k
            text(t.name, cx(16f), mid - lineHeight(13f, Fonts.TEXT, k) / 2, 13f, Fonts.TEXT, theme.text, maxPx = cx(104f), k = k)
            week.forEachIndexed { j, d ->
                val style = sm.dot(t, d, today)
                dot(col(j), mid, 14f, style, ringed = d == today && style !is Dot.ToColour, k = k)
            }
        }
    }
}
