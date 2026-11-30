package com.finova.finova

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/**
 * Widget de FINOVA: dinero disponible, gastos del mes y próximo pago.
 * Solo lee un resumen ya calculado por la app (nunca la base de datos).
 * Si la app tiene PIN, la app guarda "locked" y el widget no muestra importes.
 */
class FinovaWidgetProvider : HomeWidgetProvider() {
    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
        widgetData: SharedPreferences,
    ) {
        val locked = widgetData.getBoolean("locked", false)
        for (id in appWidgetIds) {
            val views = RemoteViews(context.packageName, R.layout.finova_widget).apply {
                val ready = widgetData.contains("available")
                setTextViewText(R.id.widget_available_label, if (locked) "FINOVA" else "Disponible")
                setTextViewText(
                    R.id.widget_available,
                    when {
                        locked -> "Protegido con PIN"
                        ready -> widgetData.getString("available", "")
                        else -> "Abre FINOVA"
                    },
                )
                setTextViewText(R.id.widget_expenses, if (locked || !ready) "" else "Gastos del mes: " + widgetData.getString("expenses", ""))
                setTextViewText(R.id.widget_next, if (locked || !ready) "" else widgetData.getString("next", ""))
                setOnClickPendingIntent(
                    R.id.widget_root,
                    HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("finova://home")),
                )
            }
            appWidgetManager.updateAppWidget(id, views)
        }
    }
}
