package com.fittycoach.weightloss

import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "fitty/widget")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "update" -> {
                        val done = call.argument<String>("done") ?: ""
                        val start = (call.argument<Number>("start") ?: -1).toLong()
                        StreakWidget.save(applicationContext, done, start)
                        result.success(null)
                    }
                    else -> result.notImplemented()
                }
            }
    }
}
