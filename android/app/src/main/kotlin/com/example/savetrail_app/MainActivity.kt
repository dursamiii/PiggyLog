package com.example.savetrail_app

import android.content.Context
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            "com.example.savetrail_app/widget"
        ).setMethodCallHandler { call, result ->
            if (call.method == "updateWidget") {
                val prefs = getSharedPreferences(
                    TargetWidgetProvider.PREFS_NAME,
                    Context.MODE_PRIVATE
                )
                val editor = prefs.edit()
                call.argument<Number>("currentIdr")?.let {
                    editor.putLong(TargetWidgetProvider.KEY_CURRENT_IDR, it.toDouble().toBits())
                }
                call.argument<Number>("targetIdr")?.let {
                    editor.putLong(TargetWidgetProvider.KEY_TARGET_IDR, it.toDouble().toBits())
                }
                call.argument<String>("cityName")?.let {
                    editor.putString(TargetWidgetProvider.KEY_CITY_NAME, it)
                }
                call.argument<String>("timezone")?.let {
                    editor.putString(TargetWidgetProvider.KEY_TIMEZONE, it)
                }
                call.argument<Boolean>("use24Hour")?.let {
                    editor.putBoolean(TargetWidgetProvider.KEY_USE_24H, it)
                }
                editor.apply()
                TargetWidgetProvider.updateAllWidgets(this)
                result.success(null)
            } else {
                result.notImplemented()
            }
        }
    }
}
