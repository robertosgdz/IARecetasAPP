import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/timezone.dart' as tz;

/// Programa en el sistema las alarmas sonoras de los temporizadores de cocina.
class TimerAlarmService {
  TimerAlarmService();

  static final instance = TimerAlarmService();

  final _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  // Las operaciones van en cola para que un "pausar" inmediato
  // no se adelante a la alarma que se está programando.
  Future<void> _queue = Future.value();

  Future<void> schedule({
    required int id,
    required Duration after,
    required String title,
    required String body,
  }) {
    final endsAt = DateTime.now().add(after);
    return _enqueue(() async {
      await _ensureInitialized();
      final android = _plugin.resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin>();
      await android?.requestNotificationsPermission();
      final canBeExact = await android?.canScheduleExactNotifications() ?? true;

      // Si el usuario tardó en responder al permiso, puede que ya haya terminado
      final earliest = DateTime.now().add(const Duration(seconds: 1));
      final when = endsAt.isAfter(earliest) ? endsAt : earliest;

      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: body,
        scheduledDate: tz.TZDateTime.from(when, tz.UTC),
        notificationDetails: NotificationDetails(
          android: AndroidNotificationDetails(
            'cooking_timers',
            'Temporizadores de cocina',
            channelDescription: 'Avisa cuando termina un temporizador del Modo Cocina',
            importance: Importance.max,
            priority: Priority.high,
            category: AndroidNotificationCategory.alarm,
            audioAttributesUsage: AudioAttributesUsage.alarm,
            additionalFlags: Int32List.fromList([4]), // FLAG_INSISTENT: repite el sonido
            timeoutAfter: 60000, // Como máximo suena un minuto
          ),
          iOS: const DarwinNotificationDetails(presentSound: true),
        ),
        androidScheduleMode: canBeExact
            ? AndroidScheduleMode.exactAllowWhileIdle
            : AndroidScheduleMode.inexactAllowWhileIdle,
      );
    });
  }

  Future<void> cancel(int id) => _enqueue(() async {
        if (_initialized) await _plugin.cancel(id: id);
      });

  Future<void> _ensureInitialized() async {
    if (_initialized) return;
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_stat_pot'),
        iOS: DarwinInitializationSettings(),
      ),
    );
    _initialized = true;
  }

  Future<void> _enqueue(Future<void> Function() action) {
    return _queue = _queue.then((_) => action()).catchError((Object e) {
      // Sin alarma sonora el temporizador en pantalla sigue funcionando
      debugPrint('Error con la alarma del temporizador: $e');
    });
  }
}
