package com.artha.app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * Artha Quick Log & Spend Widget (Compact 2x1)
 */
class ArthaQuickAddWidget : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        appWidgetIds.forEach { widgetId ->
            val totalFormatted = widgetData.getString("month_total_formatted", null)
                ?: widgetData.getString("month_total", null)?.let { "₹$it" }
                ?: "₹0"
            val monthLabel = widgetData.getString("month_label", "This Month") ?: "This Month"

            val views = RemoteViews(context.packageName, R.layout.artha_quick_add_widget).apply {
                setTextViewText(R.id.widget_quick_month_total, totalFormatted)
                setTextViewText(R.id.widget_quick_month_label, monthLabel)

                // Launch Add Expense screen via official HomeWidgetLaunchIntent
                val pendingIntent = HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java,
                    Uri.parse("artha://add-expense"),
                )
                setOnClickPendingIntent(R.id.widget_quick_add_btn, pendingIntent)
                setOnClickPendingIntent(R.id.widget_quick_add_root, pendingIntent)
            }

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
