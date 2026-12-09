package app.mydiandian.widgets

import android.app.Activity
import android.appwidget.AppWidgetManager
import android.content.ComponentName
import android.content.Intent
import android.graphics.Color
import android.graphics.drawable.ColorDrawable
import android.graphics.drawable.GradientDrawable
import android.os.Bundle
import android.util.TypedValue
import android.view.Gravity
import android.view.View
import android.view.ViewGroup
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.TextView
import app.mydiandian.R

/**
 * The tracker a widget shows (widgets 1, 3 and 4): opened when the widget is
 * added and on a long press (« Reconfigurer »). The widget is drawn before
 * the picker closes (plan amendment A3). Every open tracker is offered, the
 * Cycle included; left without a choice, the add is cancelled.
 */
class ChooseTrackerActivity : Activity() {
    private var widgetId = AppWidgetManager.INVALID_APPWIDGET_ID

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setResult(RESULT_CANCELED)
        widgetId = intent?.getIntExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, AppWidgetManager.INVALID_APPWIDGET_ID) ?: AppWidgetManager.INVALID_APPWIDGET_ID
        // Exported for the launcher: only an id of our widgets with a tracker
        // gets the list (final review, m3).
        if (widgetId == AppWidgetManager.INVALID_APPWIDGET_ID || !ours(widgetId)) {
            finish()
            return
        }
        val s = WidgetSummary.load(this)
        if (s == null || s.trackers.isEmpty()) {
            // Nothing to choose (no session, no tracker): the widget says so itself.
            choose(null)
            return
        }
        window.setBackgroundDrawable(ColorDrawable(Color.TRANSPARENT))
        setContentView(content(s))
        window.setLayout((resources.displayMetrics.widthPixels * 0.86f).toInt(), ViewGroup.LayoutParams.WRAP_CONTENT)
    }

    private fun ours(id: Int): Boolean {
        val mgr = AppWidgetManager.getInstance(this)
        return CHOOSING.any { id in mgr.getAppWidgetIds(ComponentName(this, it)) }
    }

    private fun choose(trackerId: String?) {
        if (trackerId != null) Choice.set(this, widgetId, trackerId)
        BaseWidget.update(this, AppWidgetManager.getInstance(this), widgetId)
        setResult(RESULT_OK, Intent().putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, widgetId))
        finish()
    }

    private fun dp(v: Float) = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_DIP, v, resources.displayMetrics)

    private fun content(s: WidgetSummary): View {
        val palette = s.theme
        val today = WidgetSummary.today()
        val current = s.tracker(Choice.get(this, widgetId))?.id
        val root = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            setPadding(dp(20f).toInt(), dp(18f).toInt(), dp(20f).toInt(), dp(12f).toInt())
            background = GradientDrawable().apply {
                setColor(palette.shell)
                cornerRadius = dp(16f)
                setStroke(dp(1f).toInt().coerceAtLeast(1), palette.border)
            }
        }
        root.addView(TextView(this).apply {
            text = getString(R.string.widget_choose)
            typeface = Fonts.get(this@ChooseTrackerActivity, Fonts.TEXT)
            setTextSize(TypedValue.COMPLEX_UNIT_SP, 18f)
            setTextColor(palette.text)
            setPadding(0, 0, 0, dp(10f).toInt())
        })
        val list = LinearLayout(this).apply {
            id = R.id.widget_choices
            orientation = LinearLayout.VERTICAL
        }
        for (t in s.trackers) {
            val row = LinearLayout(this).apply {
                tag = t.name
                orientation = LinearLayout.HORIZONTAL
                gravity = Gravity.CENTER_VERTICAL
                minimumHeight = dp(48f).toInt()
                isClickable = true
                isFocusable = true
                contentDescription = t.name
                val ripple = TypedValue()
                this@ChooseTrackerActivity.theme.resolveAttribute(android.R.attr.selectableItemBackground, ripple, true)
                setBackgroundResource(ripple.resourceId)
                setOnClickListener { choose(t.id) }
            }
            val colour = t.color(today)?.let { t.colors[it].c }
            row.addView(View(this).apply {
                background = GradientDrawable().apply {
                    shape = GradientDrawable.OVAL
                    setColor(colour ?: palette.dotEmpty)
                    if (colour == null) setStroke(dp(1f).toInt().coerceAtLeast(1), palette.dotBorder)
                }
            }, LinearLayout.LayoutParams(dp(16f).toInt(), dp(16f).toInt()).apply { marginEnd = dp(14f).toInt() })
            row.addView(TextView(this).apply {
                text = t.name
                typeface = Fonts.get(this@ChooseTrackerActivity, Fonts.TEXT)
                setTextSize(TypedValue.COMPLEX_UNIT_SP, 16f)
                // The tracker the widget shows now.
                setTextColor(if (t.id == current) palette.accent else palette.text)
                maxLines = 1
                ellipsize = android.text.TextUtils.TruncateAt.END
            }, LinearLayout.LayoutParams(0, ViewGroup.LayoutParams.WRAP_CONTENT, 1f))
            list.addView(row, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        }
        root.addView(ScrollView(this).apply { addView(list) }, LinearLayout.LayoutParams(ViewGroup.LayoutParams.MATCH_PARENT, ViewGroup.LayoutParams.WRAP_CONTENT))
        return root
    }

    companion object {
        /** The widgets that show one tracker: theirs to choose. */
        private val CHOOSING = listOf(TodayWidget::class.java, MonthWidget::class.java, YearWidget::class.java, ColorWidget::class.java)
    }
}
