package app.mydiandian.widgets

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.net.Uri
import app.mydiandian.MainActivity

/**
 * The widgets' links (chantier 12): `mydiandian://widget/<target>?w=<kind>[&t=<tracker>]`,
 * opened in the app's own activity and read by the app's channel
 * `app.mydiandian/widget_links`, never by Flutter's router.
 */
object Links {
    private const val SCHEME = "mydiandian"
    private const val HOST = "widget"

    fun uri(target: String, kind: String, tracker: String? = null): Uri =
        Uri.Builder().scheme(SCHEME).authority(HOST).path("/$target").appendQueryParameter("w", kind).apply {
            if (tracker != null) appendQueryParameter("t", tracker)
        }.build()

    fun isWidgetLink(uri: Uri?): Boolean = uri != null && uri.scheme == SCHEME && uri.host == HOST

    /**
     * The link of the tap that launched the activity; none when the launch
     * is a replay — reopened from Recents, or recreated after the process
     * died (plan amendment A8).
     */
    fun launchLink(intent: Intent?, restored: Boolean): String? {
        if (intent == null || restored) return null
        if (intent.flags and Intent.FLAG_ACTIVITY_LAUNCHED_FROM_HISTORY != 0) return null
        return intent.data?.takeIf(::isWidgetLink)?.toString()
    }

    /** The app's activity, brought forward where it is; no link: as from its icon. */
    fun intent(ctx: Context, uri: Uri?): Intent =
        Intent(if (uri == null) Intent.ACTION_MAIN else Intent.ACTION_VIEW, uri, ctx, MainActivity::class.java)
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)

    /** One request code per widget and tap area ([slot] 0 the widget, 1–4 its rows). */
    fun pending(ctx: Context, widgetId: Int, slot: Int, uri: Uri?): PendingIntent =
        PendingIntent.getActivity(ctx, widgetId * 8 + slot, intent(ctx, uri), PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT)
}
