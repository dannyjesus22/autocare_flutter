import 'package:flutter_local_notifications/flutter_local_notifications.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _inicializado = false;

  Future<void> initialize() async {
    if (_inicializado) return;

    const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
    const initSettings = InitializationSettings(android: androidInit);

    await _plugin.initialize(initSettings);

    // Solicitar permiso de notificaciones en Android 13+
    final androidImpl = _plugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
    await androidImpl?.requestNotificationsPermission();

    _inicializado = true;
  }

  Future<void> mostrarNotificacionMantenimiento({
    required int id,
    required String titulo,
    required String cuerpo,
  }) async {
    if (!_inicializado) {
      await initialize();
    }

    const androidDetails = AndroidNotificationDetails(
      'autocare_recordatorios_channel',
      'Recordatorios de Mantenimiento',
      channelDescription:
          'Alertas preventivas por kilometraje de mantenimiento vehicular',
      importance: Importance.high,
      priority: Priority.high,
      icon: '@mipmap/ic_launcher',
    );

    const details = NotificationDetails(android: androidDetails);

    await _plugin.show(id, titulo, cuerpo, details);
  }
}