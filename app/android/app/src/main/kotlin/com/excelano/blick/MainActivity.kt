// Author: David M. Anderson
// Built with AI assistance (Claude, Anthropic)

package com.excelano.blick

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel
import java.util.TimeZone

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "com.excelano.blick/time-zone")
            .setMethodCallHandler { call, result ->
                if (call.method == "name") result.success(TimeZone.getDefault().id)
                else result.notImplemented()
            }
    }
}
