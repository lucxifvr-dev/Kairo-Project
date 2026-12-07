package dev.lucxifvr.kairo

import android.content.ComponentName
import android.content.pm.PackageManager
import io.flutter.embedding.android.FlutterFragmentActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// FlutterFragmentActivity: necesaria para la huella (local_auth).
class MainActivity : FlutterFragmentActivity() {
    private val icons = listOf("IconCrimson", "IconLight", "IconMono")

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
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
