package app.athinkthings.athinkthings

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.TimeZone

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app.athinkthings/host")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    // Private to this app, and kept until it is uninstalled.
                    "dataDirectory" -> result.success(filesDir.absolutePath)
                    // The default zone follows the phone's setting; the cached
                    // value is dropped so a change made while the app ran shows.
                    "timeZone" -> {
                        TimeZone.setDefault(null)
                        result.success(TimeZone.getDefault().id)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
