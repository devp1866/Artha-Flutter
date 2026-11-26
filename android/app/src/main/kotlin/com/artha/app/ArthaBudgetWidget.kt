package com.artha.app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.graphics.Color
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * Artha Budget Pulse Widget (4x2) - Live gauge bar, pace & deep links.
 */
class ArthaBudgetWidget : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val totalFormatted = widgetData.getString("month_total_formatted", null)
            ?: widgetData.getString("month_total", null)?.let { "₹$it" }
            ?: "₹0"
        val remainingFormatted = widgetData.getString("budget_remaining_formatted", "No Budget")
            ?: "No Budget"
        val monthLabel = (widgetData.getString("month_label", null) ?: "This Month").uppercase()
        val hasBudget = widgetData.getString("budget_has_budget", "false") == "true"
        val percent = (widgetData.getString("budget_percent", "0")?.toIntOrNull() ?: 0).coerceIn(0, 100)
        val statusLabel = widgetData.getString("budget_status_label", null)
            ?: if (hasBudget) "Optimal Pace" else "Set a Budget"

        val accentColor = when {
            !hasBudget -> Color.parseColor("#8B5CF6")
            percent > 90 -> Color.parseColor("#F43F5E")
            percent > 75 -> Color.parseColor("#F59E0B")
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
        val rootIntent = HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse("artha:///"),
        )

        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.artha_budget_widget).apply {
                setTextViewText(R.id.widget_budget_spent_total, totalFormatted)
                setTextViewText(R.id.widget_budget_remaining_total, remainingFormatted)
                setTextViewText(R.id.widget_budget_month_label, monthLabel)
                setTextViewText(R.id.widget_budget_status_text, statusLabel)
                setTextViewText(
                    R.id.widget_budget_percent_badge,
                    if (hasBudget) "$percent% used" else "No budget",
                )

                setTextColor(R.id.widget_budget_health_label, accentColor)
                setTextColor(R.id.widget_budget_status_text, accentColor)

                val showCrimson = hasBudget && percent > 90
                val showAmber = hasBudget && percent in 76..90
                val showEmerald = !showCrimson && !showAmber

                setViewVisibility(
                    R.id.widget_budget_progress_emerald,
                    if (showEmerald) View.VISIBLE else View.GONE,
                )
                setViewVisibility(
                    R.id.widget_budget_progress_amber,
                    if (showAmber) View.VISIBLE else View.GONE,
                )
                setViewVisibility(
                    R.id.widget_budget_progress_crimson,
                    if (showCrimson) View.VISIBLE else View.GONE,
                )

                val gaugeVal = if (hasBudget) percent else 0
                setProgressBar(R.id.widget_budget_progress_emerald, 100, gaugeVal, false)
                setProgressBar(R.id.widget_budget_progress_amber, 100, gaugeVal, false)
                setProgressBar(R.id.widget_budget_progress_crimson, 100, gaugeVal, false)

                setOnClickPendingIntent(R.id.widget_budget_add_btn, addIntent)
                setOnClickPendingIntent(R.id.widget_budget_insights_btn, insightsIntent)
                setOnClickPendingIntent(R.id.widget_budget_root, rootIntent)
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
