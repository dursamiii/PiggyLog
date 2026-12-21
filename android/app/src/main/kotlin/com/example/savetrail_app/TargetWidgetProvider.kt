package com.example.savetrail_app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.os.Bundle
import android.view.View
import android.widget.RemoteViews
import java.text.NumberFormat
import java.util.Date
import java.util.Locale
import java.util.TimeZone
import kotlin.math.abs
import kotlin.math.roundToInt

class TargetWidgetProvider : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        for (appWidgetId in appWidgetIds) {
            val options = appWidgetManager.getAppWidgetOptions(appWidgetId)
            updateAppWidget(context, appWidgetManager, appWidgetId, options)
        }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
        updateAppWidget(context, appWidgetManager, appWidgetId, newOptions)
    }

    companion object {
        const val PREFS_NAME = "PiggyLogWidgetPrefs"
        const val KEY_CURRENT_IDR = "current_idr"
        const val KEY_TARGET_IDR = "target_idr"
        const val KEY_CITY_NAME = "city_name"
        const val KEY_TIMEZONE = "timezone"
        const val KEY_USE_24H = "use_24h"

        fun updateAllWidgets(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, TargetWidgetProvider::class.java)
            val ids = manager.getAppWidgetIds(component)
            for (id in ids) {
                val options = manager.getAppWidgetOptions(id)
                updateAppWidget(context, manager, id, options)
            }
        }

        private fun formatIdr(amount: Double): String {
            val formatter = NumberFormat.getNumberInstance(Locale("id", "ID"))
            formatter.maximumFractionDigits = 0
            return "Rp${formatter.format(amount.roundToInt())}"
        }

        private fun formatUtcOffset(timezoneId: String): String {
            val tz = TimeZone.getTimeZone(timezoneId)
            val offsetMs = tz.getOffset(Date().time)
            val totalMinutes = offsetMs / 60000
            val sign = if (totalMinutes >= 0) "+" else "-"
            val absMinutes = abs(totalMinutes)
            val hours = absMinutes / 60
            val mins = absMinutes % 60
            val utc = if (mins == 0) "UTC$sign$hours" else String.format(
                Locale.US,
                "UTC%s%d:%02d",
                sign,
                hours,
                mins
            )
            return when (timezoneId) {
                "Asia/Jakarta", "Asia/Pontianak" -> "WIB ($utc)"
                "Asia/Makassar" -> "WITA ($utc)"
                "Asia/Jayapura" -> "WIT ($utc)"
                else -> utc
            }
        }

        private fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
            options: Bundle?
        ) {
            val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
            val current = Double.fromBits(prefs.getLong(KEY_CURRENT_IDR, 0L))
            val target = Double.fromBits(prefs.getLong(KEY_TARGET_IDR, 0L))
            val city = (prefs.getString(KEY_CITY_NAME, "Madiun") ?: "Madiun").uppercase(Locale.US)
            val timezone = prefs.getString(KEY_TIMEZONE, "Asia/Jakarta") ?: "Asia/Jakarta"
            val use24h = prefs.getBoolean(KEY_USE_24H, true)

            val views = RemoteViews(context.packageName, R.layout.widget_target_progress)

            if (target > 0.0) {
                val percent = (current / target) * 100.0
                val clampedProgress = percent.coerceIn(0.0, 100.0).roundToInt()
                views.setTextViewText(
                    R.id.widget_percent,
                    String.format(Locale.US, "%.1f%%", percent)
                )
                views.setProgressBar(R.id.widget_progress, 100, clampedProgress, false)
                views.setTextViewText(R.id.widget_current, formatIdr(current))
                views.setTextViewText(R.id.widget_target, "of ${formatIdr(target)}")
            } else {
                views.setTextViewText(R.id.widget_percent, "0.0%")
                views.setProgressBar(R.id.widget_progress, 100, 0, false)
                views.setTextViewText(R.id.widget_current, formatIdr(current))
                views.setTextViewText(R.id.widget_target, "Set target in PiggyLog")
            }

            // World Clock configuration
            views.setTextViewText(R.id.widget_city, city)
            views.setString(R.id.widget_clock, "setTimeZone", timezone)
            views.setString(R.id.widget_date, "setTimeZone", timezone)
            val clockFormat = if (use24h) "HH:mm" else "hh:mm a"
            views.setCharSequence(R.id.widget_clock, "setFormat12Hour", clockFormat)
            views.setCharSequence(R.id.widget_clock, "setFormat24Hour", clockFormat)
            views.setTextViewText(R.id.widget_tz, formatUtcOffset(timezone))

            // Responsive layout adaptation (Compact / Medium / Expanded)
            val minWidth = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH) ?: 250
            val minHeight = options?.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT) ?: 130
            val isCompact = minWidth < 210 || minHeight < 95
            val isExpanded = minHeight >= 130

            views.setViewVisibility(R.id.widget_current, if (isCompact) View.GONE else View.VISIBLE)
            views.setViewVisibility(R.id.widget_target, if (isCompact) View.GONE else View.VISIBLE)
            views.setViewVisibility(R.id.widget_date, if (isExpanded) View.VISIBLE else View.GONE)
            views.setViewVisibility(R.id.widget_tz, if (isExpanded) View.VISIBLE else View.GONE)

            val launchIntent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pendingIntent = PendingIntent.getActivity(
                context,
                0,
                launchIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
            views.setOnClickPendingIntent(R.id.widget_root, pendingIntent)

            appWidgetManager.updateAppWidget(appWidgetId, views)
        }
    }
}
