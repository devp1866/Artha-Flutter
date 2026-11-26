package com.artha.app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Color
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * Artha Monthly Spend Widget (3x2) - iOS-aligned design & dynamic status.
 */
class ArthaWidget : HomeWidgetProvider() {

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
        val remainingFormatted = widgetData.getString("budget_remaining_formatted", "No Budget")
            ?: "No Budget"
        val percentUsed = widgetData.getString("budget_percent", "0")?.toIntOrNull() ?: 0
        val hasBudget = widgetData.getString("budget_has_budget", "false") == "true"

        val dotColor = when {
            !hasBudget -> Color.parseColor("#8B5CF6")
            percentUsed > 90 -> Color.parseColor("#F43F5E")
            percentUsed > 75 -> Color.parseColor("#F59E0B")
            else -> Color.parseColor("#10B981")
        }

        val addIntent = HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse("artha://add-expense"),
        )
        val insightsIntent = HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse("artha://insights"),
        )

        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.artha_widget).apply {
                setTextViewText(R.id.widget_month_total, totalFormatted)
                setTextViewText(R.id.widget_month_label, monthLabel)
                setTextViewText(R.id.widget_budget_remaining, remainingFormatted)
                setInt(R.id.widget_budget_dot, "setColorFilter", dotColor)

                setOnClickPendingIntent(R.id.widget_add_expense_btn, addIntent)
                setOnClickPendingIntent(R.id.widget_root, insightsIntent)
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
