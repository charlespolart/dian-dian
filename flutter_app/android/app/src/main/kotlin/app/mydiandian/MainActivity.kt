package app.mydiandian

import android.Manifest
import android.content.Intent
import android.os.Build
import android.os.Bundle
import app.mydiandian.widgets.Links
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    // The widgets' links (chantier 12): the tap that launched the app, kept
    // for Dart's takeLaunch (once); a tap while it runs is sent as `opened`.
    private var launchLink: String? = null
    private var widgetLinks: MethodChannel? = null

    override fun onCreate(savedInstanceState: Bundle?) {
        launchLink = Links.launchLink(intent, savedInstanceState != null)
        super.onCreate(savedInstanceState)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        val link = intent.data?.takeIf(Links::isWidgetLink)?.toString() ?: return
        widgetLinks?.invokeMethod("opened", link)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine) // the plugins
        // The Android restore key (chantier 9, lot 6).
        RestoreKeyChannel(applicationContext).attach(flutterEngine.dartExecutor.binaryMessenger)
        // The reminders (chantier 4): after a first refusal, Android wants the
        // second request explained first — the plugin does not say it.
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.mydiandian/notifications").setMethodCallHandler { call, result ->
            if (call.method == "shouldShowRationale") {
                result.success(Build.VERSION.SDK_INT >= 33 && shouldShowRequestPermissionRationale(Manifest.permission.POST_NOTIFICATIONS))
            } else {
                result.notImplemented()
            }
        }
        widgetLinks = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.mydiandian/widget_links").also {
            it.setMethodCallHandler { call, result ->
                if (call.method == "takeLaunch") {
                    result.success(launchLink)
                    launchLink = null
                } else {
                    result.notImplemented()
                }
            }
        }
    }

    override fun cleanUpFlutterEngine(flutterEngine: FlutterEngine) {
        widgetLinks?.setMethodCallHandler(null)
        widgetLinks = null
        super.cleanUpFlutterEngine(flutterEngine)
    }
}
