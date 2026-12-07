package app.mydiandian

import android.Manifest
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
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
    }
}
