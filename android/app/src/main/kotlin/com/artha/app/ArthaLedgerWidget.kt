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
 * Artha Personal Ledger Widget (3x2 / 4x2) - Dynamic green/crimson net colors.
 */
class ArthaLedgerWidget : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val netFormatted = widgetData.getString("ledger_net_formatted", "₹0") ?: "₹0"
        val receiveFormatted = widgetData.getString("ledger_receive_formatted", "₹0") ?: "₹0"
        val payFormatted = widgetData.getString("ledger_pay_formatted", "₹0") ?: "₹0"
        val status = widgetData.getString("ledger_status", "All settled up") ?: "All settled up"
        val netValue = widgetData.getString("ledger_net", "0")?.toDoubleOrNull() ?: 0.0

        val netColor = when {
            netValue > 0.009 -> Color.parseColor("#10B981")
            netValue < -0.009 -> Color.parseColor("#F43F5E")
            else -> Color.parseColor("#FFFFFF")
        }

        val openIntent = HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse("artha://ledger"),
        )
        val addEntryIntent = HomeWidgetLaunchIntent.getActivity(
            context,
            MainActivity::class.java,
            Uri.parse("artha://add-entry"),
        )

        appWidgetIds.forEach { widgetId ->
            val views = RemoteViews(context.packageName, R.layout.artha_ledger_widget).apply {
                setTextViewText(R.id.widget_ledger_net_total, netFormatted)
                setTextColor(R.id.widget_ledger_net_total, netColor)
                setTextViewText(R.id.widget_ledger_status, status)
                setTextViewText(R.id.widget_ledger_receive_total, receiveFormatted)
                setTextViewText(R.id.widget_ledger_pay_total, payFormatted)

                setOnClickPendingIntent(R.id.widget_ledger_open_btn, openIntent)
                setOnClickPendingIntent(R.id.widget_ledger_add_entry_btn, addEntryIntent)
                setOnClickPendingIntent(R.id.widget_ledger_root, openIntent)
            }
            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
