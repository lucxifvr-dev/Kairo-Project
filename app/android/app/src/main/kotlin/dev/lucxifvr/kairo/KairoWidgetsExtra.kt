package dev.lucxifvr.kairo

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.SharedPreferences
import android.net.Uri
import android.widget.RemoteViews
import es.antonborri.home_widget.HomeWidgetLaunchIntent
import es.antonborri.home_widget.HomeWidgetProvider

private fun Context.go(uri: String) = HomeWidgetLaunchIntent.getActivity(this, MainActivity::class.java, Uri.parse(uri))

/// Widget mínimo (1×1): estado de la PC; un toque la enciende o, si ya está encendida, abre un chat.
class KairoWidgetMini : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        val on = widgetData.getString("status", "") == "PC conectada"
        for (id in appWidgetIds) {
            val v = RemoteViews(context.packageName, R.layout.kairo_widget_mini)
            v.setTextViewText(R.id.wm_label, if (on) "Chat" else "Encender")
            v.setInt(R.id.wm_dot, "setBackgroundResource", if (on) R.drawable.widget_dot_on else R.drawable.widget_dot_off)
            v.setOnClickPendingIntent(R.id.wm_root, context.go(if (on) "kairo://new" else "kairo://wake"))
            appWidgetManager.updateAppWidget(id, v)
        }
    }
}

/// Mando de música y pantalla (4×1): anterior, reproducir/pausa, siguiente, silenciar y bloquear.
class KairoWidgetMedia : HomeWidgetProvider() {
    override fun onUpdate(context: Context, appWidgetManager: AppWidgetManager, appWidgetIds: IntArray, widgetData: SharedPreferences) {
        for (id in appWidgetIds) {
            val v = RemoteViews(context.packageName, R.layout.kairo_widget_media)
            // Lo que suena en la PC (lo guarda la app cada 30 s mientras está abierta).
            val song = widgetData.getString("song", "") ?: ""
            v.setTextViewText(R.id.wd_song, song)
            v.setViewVisibility(R.id.wd_song, if (song.isEmpty()) android.view.View.GONE else android.view.View.VISIBLE)
            v.setOnClickPendingIntent(R.id.wd_prev, context.go("kairo://media/previous"))
            v.setOnClickPendingIntent(R.id.wd_play, context.go("kairo://media/play_pause"))
            v.setOnClickPendingIntent(R.id.wd_next, context.go("kairo://media/next"))
            v.setOnClickPendingIntent(R.id.wd_mute, context.go("kairo://mute"))
            v.setOnClickPendingIntent(R.id.wd_lock, context.go("kairo://lock"))
            appWidgetManager.updateAppWidget(id, v)
        }
    }
}
