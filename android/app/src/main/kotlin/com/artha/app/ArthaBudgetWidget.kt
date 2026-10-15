package com.artha.app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * Artha Financial Pulse & Budget Widget (Expanded 4x2)
 */
class ArthaBudgetWidget : HomeWidgetProvider() {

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
            val remainingFormatted = widgetData.getString("budget_remaining_formatted", null)
                ?: widgetData.getString("budget_remaining", null)?.let { "₹$it left" }
                ?: "₹0 left"
            val monthLabel = widgetData.getString("month_label", "This Month") ?: "This Month"

            val views = RemoteViews(context.packageName, R.layout.artha_budget_widget).apply {
                setTextViewText(R.id.widget_budget_spent_total, totalFormatted)
                setTextViewText(R.id.widget_budget_remaining_total, remainingFormatted)
                setTextViewText(R.id.widget_budget_month_label, monthLabel)

                // Deep-link 1: Add Expense
                val addPendingIntent = HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java,
                    Uri.parse("artha://add-expense"),
                )
                setOnClickPendingIntent(R.id.widget_budget_add_btn, addPendingIntent)

                // Deep-link 2: Insights / Analytics
                val insightsPendingIntent = HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java,
                    Uri.parse("artha://insights"),
                )
                setOnClickPendingIntent(R.id.widget_budget_insights_btn, insightsPendingIntent)

                // Root click: Open app
                val rootPendingIntent = HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java,
                    Uri.parse("artha:///"),
                )
                setOnClickPendingIntent(R.id.widget_budget_root, rootPendingIntent)
            }

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
