package dev.lucxifvr.kairo

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

/// Widget de la pantalla de inicio: estado de la PC y accesos (encender, detener todo, chat nuevo, mando).
class KairoWidget : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        for (id in appWidgetIds) {
            val v = RemoteViews(context.packageName, R.layout.kairo_widget)
            v.setTextViewText(R.id.w_status, widgetData.getString("status", "Kairo"))
            v.setOnClickPendingIntent(R.id.w_wake, HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("kairo://wake")))
            v.setOnClickPendingIntent(R.id.w_stop, HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("kairo://panic")))
            v.setOnClickPendingIntent(R.id.w_new, HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("kairo://new")))
            v.setOnClickPendingIntent(R.id.w_panel, HomeWidgetLaunchIntent.getActivity(context, MainActivity::class.java, Uri.parse("kairo://panel")))
            appWidgetManager.updateAppWidget(id, v)
        }
    }
}
