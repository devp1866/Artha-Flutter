package com.artha.app

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * Artha Personal Ledger Widget (3x2 / 4x2)
 */
class ArthaLedgerWidget : HomeWidgetProvider() {

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        appWidgetIds.forEach { widgetId ->
            val netFormatted = widgetData.getString("ledger_net_formatted", "₹0.00") ?: "₹0.00"
            val receiveFormatted = widgetData.getString("ledger_receive_formatted", "₹0.00") ?: "₹0.00"
            val payFormatted = widgetData.getString("ledger_pay_formatted", "₹0.00") ?: "₹0.00"
            val status = widgetData.getString("ledger_status", "All settled up") ?: "All settled up"

            val views = RemoteViews(context.packageName, R.layout.artha_ledger_widget).apply {
                setTextViewText(R.id.widget_ledger_net_total, netFormatted)
                setTextViewText(R.id.widget_ledger_status, status)
                setTextViewText(R.id.widget_ledger_receive_total, receiveFormatted)
                setTextViewText(R.id.widget_ledger_pay_total, payFormatted)

                // Deep-link 1: Open Ledger
                val openPendingIntent = HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java,
                    Uri.parse("artha://ledger"),
                )
                setOnClickPendingIntent(R.id.widget_ledger_open_btn, openPendingIntent)

                // Deep-link 2: Add Entry
                val addEntryPendingIntent = HomeWidgetLaunchIntent.getActivity(
                    context,
                    MainActivity::class.java,
                    Uri.parse("artha://ledger/add-entry"),
                )
                setOnClickPendingIntent(R.id.widget_ledger_add_entry_btn, addEntryPendingIntent)

                // Root click: Open Ledger
                setOnClickPendingIntent(R.id.widget_ledger_root, openPendingIntent)
            }

            appWidgetManager.updateAppWidget(widgetId, views)
        }
    }
}
