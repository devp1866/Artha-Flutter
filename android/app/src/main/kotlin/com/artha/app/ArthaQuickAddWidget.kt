package com.artha.app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * Artha Quick Shortcuts & Live Spend Widget (iOS-aligned).
 */
class ArthaQuickAddWidget : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val totalFormatted = widgetData.getString("month_total_formatted", null)
            ?: widgetData.getString("month_total", null)?.let { "₹$it" }
            ?: "₹0"
        val monthLabel = (widgetData.getString("month_label", null) ?: "This Month").uppercase()

        val addIntent = HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse("artha://add-expense"),
        )
        val splitIntent = HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse("artha://add-entry"),
        )
        val insightsIntent = HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse("artha://insights"),
        )
        val homeIntent = HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse("artha:///"),
        )

        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.artha_quick_add_widget).apply {
                setTextViewText(R.id.widget_quick_month_total, totalFormatted)
                setTextViewText(R.id.widget_quick_month_label, monthLabel)

                setOnClickPendingIntent(R.id.widget_quick_add_btn, addIntent)
                setOnClickPendingIntent(R.id.widget_quick_ledger_btn, splitIntent)
                setOnClickPendingIntent(R.id.widget_quick_insights_btn, insightsIntent)
                setOnClickPendingIntent(R.id.widget_quick_add_root, homeIntent)
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
