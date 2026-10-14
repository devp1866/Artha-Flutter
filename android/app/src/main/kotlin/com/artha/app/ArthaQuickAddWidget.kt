package com.artha.app

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import java.text.NumberFormat
import java.util.Locale

/**
 * Artha Quick Log & Spend Widget (Compact 2x1)
 */
class ArthaQuickAddWidget : AppWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        appWidgetIds.forEach { widgetId ->
            updateWidget(context, appWidgetManager, widgetId)
        }
    }

    companion object {
        private const val PREFS_NAME = "com.artha.app.widget"
        private const val KEY_MONTH_TOTAL = "month_total"
        private const val KEY_MONTH_LABEL = "month_label"

        fun updateWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            widgetId: Int,
        ) {
            val prefs: SharedPreferences =
                context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

            val total = try {
                prefs.getFloat(KEY_MONTH_TOTAL, 0f).toDouble()
            } catch (_: Exception) {
                try {
                    prefs.getString(KEY_MONTH_TOTAL, "0")?.toDoubleOrNull() ?: 0.0
                } catch (_: Exception) {
                    0.0
                }
            }

            val monthLabel = prefs.getString(KEY_MONTH_LABEL, "This Month") ?: "This Month"

            val fmt = NumberFormat.getCurrencyInstance(Locale("en", "IN"))
            val totalFormatted = fmt.format(total)

            val views = RemoteViews(context.packageName, R.layout.artha_quick_add_widget)
            views.setTextViewText(R.id.widget_quick_month_total, totalFormatted)
            views.setTextViewText(R.id.widget_quick_month_label, monthLabel)

            // Deep-link to Add Expense screen when button or widget is tapped
            val deepLinkIntent = Intent(
                Intent.ACTION_VIEW,
                Uri.parse("artha://add-expense"),
                context,
                MainActivity::class.java,
            ).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val pendingIntent = PendingIntent.getActivity(
                context, widgetId, deepLinkIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_quick_add_btn, pendingIntent)
            views.setOnClickPendingIntent(R.id.widget_quick_add_root, pendingIntent)

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
