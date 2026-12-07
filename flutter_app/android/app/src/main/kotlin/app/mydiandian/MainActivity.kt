package app.mydiandian

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine) // the plugins
        // The Android restore key (chantier 9, lot 6): the app's only native channel.
        RestoreKeyChannel(applicationContext).attach(flutterEngine.dartExecutor.binaryMessenger)
    }
}
