import 'dart:typed_data';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

/// Avisos locales (Android) y servicio en primer plano que mantiene viva la conexión con la PC.
class Notifier with WidgetsBindingObserver {
  Notifier._();
  static final instance = Notifier._();
  final _p = FlutterLocalNotificationsPlugin();
  bool _ready = false;
  bool foreground = true; // solo se avisa cuando la app no está a la vista
  int _n = 100;

  AndroidFlutterLocalNotificationsPlugin? get _a => _p.resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>();

  static const _st = FlutterSecureStorage();
  final enabled = ValueNotifier<bool>(true); // notificación fija / conexión en segundo plano
  bool _wanted = false;
  final status = ValueNotifier<String>(''); // estado del servicio, visible en la pantalla del móvil
  Future<void>? _initF;

  /// Botones de las notificaciones (Permitir / Rechazar). Lo asigna la sesión.
  void Function(String action, String payload)? onAction;

  Future<void> init() => _initF ??= _init();

  Future<void> _init() async {
    if (!Platform.isAndroid) return;
    WidgetsBinding.instance.addObserver(this);
    try {
      enabled.value = await _st.read(key: 'k_svc') != '0';
    } catch (_) {}
    try {
      await _p.initialize(
        settings: const InitializationSettings(android: AndroidInitializationSettings('@mipmap/ic_launcher')),
        onDidReceiveNotificationResponse: (r) => onAction?.call(r.actionId ?? 'open', r.payload ?? ''),
      );
      await _a?.requestNotificationsPermission();
      _ready = true;
    } catch (_) {}
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) => foreground = state == AppLifecycleState.resumed;

  /// Activa o desactiva la notificación fija (y con ella la conexión en segundo plano).
  Future<void> setEnabled(bool v) async {
    enabled.value = v;
    try {
      await _st.write(key: 'k_svc', value: v ? '1' : '0');
    } catch (_) {}
    if (v) {
      if (_wanted) await startService();
    } else {
      await _stop();
    }
  }

  Future<void> startService() async {
    _wanted = true;
    await init();
    if (!enabled.value) return;
    if (!_ready) {
      if (Platform.isAndroid) status.value = 'Servicio en segundo plano no disponible (no se inició las notificaciones)';
      return;
    }
    try {
      await _a?.startForegroundService(
        id: 1,
        title: 'Kairo',
        body: 'Conectado a la PC',
        notificationDetails: const AndroidNotificationDetails('kairo_service', 'Conexión con la PC',
            channelDescription: 'Mantiene Kairo conectado con la PC', importance: Importance.low, priority: Priority.low, ongoing: true, playSound: false),
        foregroundServiceTypes: {AndroidServiceForegroundType.foregroundServiceTypeRemoteMessaging},
      );
      status.value = 'Servicio en segundo plano activo';
    } catch (e) {
      status.value = 'Servicio en segundo plano falló: ${'$e'.replaceAll(RegExp(r'\s+'), ' ')}';
    }
  }

  Future<void> stopService() async {
    _wanted = false;
    await _stop();
  }

  Future<void> _stop() async {
    await init();
    if (!_ready) return;
    try {
      await _a?.stopForegroundService();
      status.value = '';
    } catch (_) {}
  }

  /// «Busca mi móvil»: alarma insistente (suena hasta que se quita), aunque el móvil esté en silencio de notificaciones.
  Future<void> ring() async {
    await init();
    if (!_ready) return;
    try {
      await _p.show(
        id: 9999,
        title: '📱 Kairo te está buscando',
        body: 'La PC pidió que sonara este móvil. Toca para apagar.',
        notificationDetails: NotificationDetails(
            android: AndroidNotificationDetails('kairo_ring', 'Buscar el móvil',
                channelDescription: 'Suena cuando la PC busca este móvil',
                importance: Importance.max,
                priority: Priority.max,
                category: AndroidNotificationCategory.alarm,
                audioAttributesUsage: AudioAttributesUsage.alarm,
                fullScreenIntent: true,
                additionalFlags: Int32List.fromList([4 /* FLAG_INSISTENT */]))),
      );
    } catch (_) {}
  }

  Future<void> show(String title, String body) async {
    await init();
    if (!_ready || foreground) return;
    try {
      await _p.show(
        id: _n++,
        title: title,
        body: body.length > 140 ? '${body.substring(0, 140)}…' : body,
        notificationDetails: const NotificationDetails(
            android: AndroidNotificationDetails('kairo_events', 'Avisos de Kairo',
                channelDescription: 'Tareas terminadas y peticiones de ayuda', importance: Importance.high, priority: Priority.high, visibility: NotificationVisibility.private)),
      );
    } catch (_) {}
  }

  /// Petición de confirmación con botones. «Rechazar» funciona sin abrir la app;
  /// «Permitir» abre Kairo (para pedir huella si está activada).
  Future<void> showConfirm(String id, String summary) async {
    await init();
    if (!_ready) return;
    try {
      await _p.show(
        id: 900 + (id.hashCode & 0xff),
        title: 'Kairo necesita tu confirmación',
        body: summary.length > 140 ? '${summary.substring(0, 140)}…' : summary,
        payload: '$id|$summary',
        notificationDetails: const NotificationDetails(
          android: AndroidNotificationDetails('kairo_confirm', 'Confirmaciones',
              channelDescription: 'Acciones delicadas que necesitan tu permiso',
              importance: Importance.max,
              priority: Priority.max,
              visibility: NotificationVisibility.private,
              timeoutAfter: 120000,
              actions: [
                AndroidNotificationAction('reject', 'Rechazar', cancelNotification: true),
                AndroidNotificationAction('approve', 'Permitir', showsUserInterface: true, cancelNotification: true),
              ]),
        ),
      );
    } catch (_) {}
  }
}
