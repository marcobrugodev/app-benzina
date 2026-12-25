package com.appbenzina.app_benzina

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "app_benzina/widget")
            .setMethodCallHandler { chiamata, esito ->
                if (chiamata.method == "aggiorna") {
                    WidgetPreferiti.disegnaTutti(applicationContext)
                    esito.success(null)
                } else {
                    esito.notImplemented()
                }
            }
    }
}
