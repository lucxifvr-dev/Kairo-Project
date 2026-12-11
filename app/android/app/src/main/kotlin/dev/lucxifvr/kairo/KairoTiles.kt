package dev.lucxifvr.kairo

import android.app.PendingIntent
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.service.quicksettings.Tile
import android.service.quicksettings.TileService
import es.antonborri.home_widget.HomeWidgetLaunchIntent

/// Mosaicos de los ajustes rápidos (desliza la barra de notificaciones → editar → arrastra los de Kairo).
/// Cada uno abre Kairo con la orden; la app la ejecuta con las mismas comprobaciones que el resto.
abstract class KairoTile(private val uri: String) : TileService() {
    override fun onStartListening() {
        qsTile?.let {
            it.state = Tile.STATE_INACTIVE
            it.updateTile()
        }
    }

    override fun onClick() {
        val i = Intent(this, MainActivity::class.java)
            .setAction(HomeWidgetLaunchIntent.HOME_WIDGET_LAUNCH_ACTION)
            .setData(Uri.parse(uri))
            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
        if (Build.VERSION.SDK_INT >= 34) {
            startActivityAndCollapse(PendingIntent.getActivity(this, uri.hashCode(), i, PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT))
        } else {
            @Suppress("DEPRECATION", "StartActivityAndCollapseDeprecated")
            startActivityAndCollapse(i)
        }
    }
}

class TileLock : KairoTile("kairo://lock")
class TilePanic : KairoTile("kairo://panic")
class TileWake : KairoTile("kairo://wake")
class TileAsk : KairoTile("kairo://voice")
class TilePlay : KairoTile("kairo://media/play_pause")
