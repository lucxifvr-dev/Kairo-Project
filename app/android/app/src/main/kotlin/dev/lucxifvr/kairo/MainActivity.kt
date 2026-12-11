package dev.lucxifvr.kairo

import android.content.ComponentName
import android.content.Intent
import android.net.Uri
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity: necesaria para la huella (local_auth).
class MainActivity : FlutterFragmentActivity() {
    private val icons = listOf("IconCrimson", "IconLight", "IconMono")

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Abre en el navegador solo enlaces de las releases de GitHub (descarga del APK nuevo).
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kairo/sys").setMethodCallHandler { call, result ->
            val url = call.argument<String>("url") ?: ""
            if (call.method == "accent") {
                // Material You (Android 12+): color de acento sacado del fondo de pantalla.
                result.success(if (android.os.Build.VERSION.SDK_INT >= 31) getColor(android.R.color.system_accent1_400) else null)
            } else if (call.method == "battery") {
                // Batería del móvil para mostrarla en la PC.
                val bm = getSystemService(android.content.Context.BATTERY_SERVICE) as android.os.BatteryManager
                result.success(mapOf("level" to bm.getIntProperty(android.os.BatteryManager.BATTERY_PROPERTY_CAPACITY), "charging" to bm.isCharging))
            } else if (call.method == "openUrl" && url.startsWith("https://github.com/")) {
                try {
                    startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)).addFlags(Intent.FLAG_ACTIVITY_NEW_TASK))
                    result.success(true)
                } catch (e: Exception) {
                    result.success(false)
                }
            } else {
                result.notImplemented()
            }
        }
        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "kairo/icon").setMethodCallHandler { call, result ->
            when (call.method) {
                "set" -> {
                    val name = call.argument<String>("name")
                    if (name == null || name !in icons) {
                        result.error("bad", "icono no válido", null)
                    } else {
                        // Activa el alias elegido y desactiva los demás (el sistema cambia el icono del lanzador).
                        for (n in icons) {
                            packageManager.setComponentEnabledSetting(
                                ComponentName(this, "$packageName.$n"),
                                if (n == name) PackageManager.COMPONENT_ENABLED_STATE_ENABLED else PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                                PackageManager.DONT_KILL_APP
                            )
                        }
                        result.success(true)
                    }
                }
                "get" -> {
                    val on = icons.firstOrNull {
                        packageManager.getComponentEnabledSetting(ComponentName(this, "$packageName.$it")) == PackageManager.COMPONENT_ENABLED_STATE_ENABLED
                    } ?: "IconCrimson"
                    result.success(on)
                }
                else -> result.notImplemented()
            }
        }
    }
}
