package com.artha.app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.view.View
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider
import org.json.JSONArray

/**
 * Artha Spending by Category Widget (4x2) - Matches iOS ArthaCategoryWidget.
 */
class ArthaCategoryWidget : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val topName = widgetData.getString("cat_top_name", "No Expenses") ?: "No Expenses"
        val topAmount = widgetData.getString("cat_top_amount", null)
            ?: widgetData.getString("month_total_formatted", "₹0")
            ?: "₹0"
        val topPercent = widgetData.getString("cat_top_percent", "0%") ?: "0%"
        val rawJson = widgetData.getString("cat_items_json", "[]") ?: "[]"

        data class CatRow(val name: String, val amount: String, val pct: Int)
        val rows = mutableListOf<CatRow>()
        try {
            val arr = JSONArray(rawJson)
            val limit = minOf(arr.length(), 3)
            for (i in 0 until limit) {
                val obj = arr.getJSONObject(i)
                val name = obj.optString("name", "Other")
                val amount = obj.optString("amount", "₹0")
                val pct = (obj.optDouble("percent", 0.0) * 100.0).toInt().coerceIn(0, 100)
                rows.add(CatRow(name, amount, pct))
            }
        } catch (_: Exception) {}

        val insightsIntent = HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse("artha://insights"),
        )

        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.artha_category_widget).apply {
                setTextViewText(R.id.widget_cat_top_name, topName)
                setTextViewText(R.id.widget_cat_top_amount, topAmount)
                setTextViewText(R.id.widget_cat_top_percent, "$topPercent top")
                setTextViewText(
                    R.id.widget_cat_subtitle,
                    if (rows.isEmpty()) "Log an expense to see splits" else "$topPercent of monthly spend",
                )

                val rowIds = listOf(
                    Triple(R.id.widget_cat_row_1, R.id.widget_cat_name_1, Pair(R.id.widget_cat_amt_1, R.id.widget_cat_bar_1)),
                    Triple(R.id.widget_cat_row_2, R.id.widget_cat_name_2, Pair(R.id.widget_cat_amt_2, R.id.widget_cat_bar_2)),
                    Triple(R.id.widget_cat_row_3, R.id.widget_cat_name_3, Pair(R.id.widget_cat_amt_3, R.id.widget_cat_bar_3)),
                )

                for (i in rowIds.indices) {
                    val (containerId, nameId, amtAndBar) = rowIds[i]
                    if (i < rows.size) {
                        val item = rows[i]
                        setViewVisibility(containerId, View.VISIBLE)
                        setTextViewText(nameId, item.name)
                        setTextViewText(amtAndBar.first, item.amount)
                        setProgressBar(amtAndBar.second, 100, maxOf(item.pct, 4), false)
                    } else if (i == 0 && rows.isEmpty()) {
                        setViewVisibility(containerId, View.VISIBLE)
                        setTextViewText(nameId, "No categories yet")
                        setTextViewText(amtAndBar.first, "—")
                        setProgressBar(amtAndBar.second, 100, 0, false)
                    } else {
                        setViewVisibility(containerId, View.GONE)
                    }
                }

                setOnClickPendingIntent(R.id.widget_cat_root, insightsIntent)
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
