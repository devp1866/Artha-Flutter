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
 * Artha Financial Pulse & Budget Widget (Expanded 4x2)
 */
class ArthaBudgetWidget : AppWidgetProvider() {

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
        private const val KEY_BUDGET_REMAINING = "budget_remaining"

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

            val remaining = try {
                prefs.getFloat(KEY_BUDGET_REMAINING, 0f).toDouble()
            } catch (_: Exception) {
                try {
                    prefs.getString(KEY_BUDGET_REMAINING, "0")?.toDoubleOrNull() ?: 0.0
                } catch (_: Exception) {
                    0.0
                }
            }

            val monthLabel = prefs.getString(KEY_MONTH_LABEL, "This Month") ?: "This Month"

            val fmt = NumberFormat.getCurrencyInstance(Locale("en", "IN"))
            val totalFormatted = fmt.format(total)
            val remainingFormatted = fmt.format(remaining)

            val views = RemoteViews(context.packageName, R.layout.artha_budget_widget)
            views.setTextViewText(R.id.widget_budget_spent_total, totalFormatted)
            views.setTextViewText(R.id.widget_budget_remaining_total, remainingFormatted)
            views.setTextViewText(R.id.widget_budget_month_label, monthLabel)

            // Deep-link 1: Add Expense
            val addExpenseIntent = Intent(
                Intent.ACTION_VIEW,
                Uri.parse("artha://add-expense"),
                context,
                MainActivity::class.java,
            ).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val addPendingIntent = PendingIntent.getActivity(
                context, widgetId * 10 + 1, addExpenseIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_budget_add_btn, addPendingIntent)

            // Deep-link 2: Insights
            val insightsIntent = Intent(
                Intent.ACTION_VIEW,
                Uri.parse("artha://insights"),
                context,
                MainActivity::class.java,
            ).apply {
                flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
            }
            val insightsPendingIntent = PendingIntent.getActivity(
                context, widgetId * 10 + 2, insightsIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            views.setOnClickPendingIntent(R.id.widget_budget_insights_btn, insightsPendingIntent)

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
