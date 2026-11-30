import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;
import 'package:timezone/timezone.dart' as tz;

import '../../features/planning/domain/planning_models.dart' hide Priority;
import '../money/money.dart';

/// Aviso a programar (puro, testeable).
class PlannedNotification {
  const PlannedNotification({required this.id, required this.at, required this.title, required this.body});
  final int id;
  final DateTime at;
  final String title;
  final String body;
}

/// Hora a la que se avisa un recordatorio de "todo el día".
const allDayNotifyHour = 9;

/// Máximo de avisos programados (iOS permite 64).
const maxScheduled = 60;

/// Id estable por recordatorio y aviso: reprogramar nunca duplica.
int notificationId(String reminderId, int offsetMinutes) =>
    (reminderId.hashCode ^ (offsetMinutes * 2654435761)) & 0x7fffffff;

/// Calcula qué avisos programar: solo ocurrencias pendientes, en el futuro, ordenadas y limitadas.
List<PlannedNotification> planNotifications(List<Reminder> reminders, DateTime now) {
  final out = <PlannedNotification>[];
  for (final r in reminders) {
    if (r.done) continue;
    final base = r.allDay ? DateTime(r.dueAt.year, r.dueAt.month, r.dueAt.day, allDayNotifyHour) : r.dueAt;
    for (final offset in r.notifyOffsets) {
      final at = base.subtract(Duration(minutes: offset));
      if (!at.isAfter(now)) continue;
      final when = switch (offset) {
        0 => r.allDay ? 'Hoy' : 'Ahora',
        1440 => 'Mañana',
        _ => 'En ${offset ~/ 1440} días',
      };
      final amount = r.amount == null ? '' : ' · ${MoneyFormatter.format(r.amount!)}';
      out.add(
        PlannedNotification(
          id: notificationId(r.id, offset),
          at: at,
          title: r.title,
          body: '$when: ${r.kind.label}$amount',
        ),
      );
    }
  }
  out.sort((a, b) => a.at.compareTo(b.at));
  return out.take(maxScheduled).toList();
}

/// Envoltura de flutter_local_notifications. En pruebas y plataformas sin soporte no hace nada.
class NotificationService {
  final _plugin = FlutterLocalNotificationsPlugin();
  bool _ready = false;

  static bool get supported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isWindows || Platform.isMacOS);

  static const _channel = AndroidNotificationDetails(
    'finova_reminders',
    'Recordatorios',
    channelDescription: 'Pagos, cuotas, suscripciones y alertas de presupuesto',
    importance: Importance.high,
    priority: Priority.high,
  );
  static const _details = NotificationDetails(android: _channel, iOS: DarwinNotificationDetails());

  Future<void> init(String timezone) async {
    if (!supported || _ready) return;
    tzdata.initializeTimeZones();
    try {
      tz.setLocalLocation(tz.getLocation(timezone));
    } catch (_) {
      tz.setLocalLocation(tz.getLocation('America/Bogota'));
    }
    await _plugin.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@mipmap/ic_launcher'),
        iOS: DarwinInitializationSettings(),
        macOS: DarwinInitializationSettings(),
        windows: WindowsInitializationSettings(
          appName: 'FINOVA',
          appUserModelId: 'com.finova.finova',
          guid: '6f1b9a5e-3c1d-4c62-9a54-0f6c2d5b7e31',
        ),
      ),
    );
    _ready = true;
  }

  Future<void> requestPermission() async {
    if (!_ready) return;
    await _plugin
        .resolvePlatformSpecificImplementation<AndroidFlutterLocalNotificationsPlugin>()
        ?.requestNotificationsPermission();
    await _plugin.resolvePlatformSpecificImplementation<IOSFlutterLocalNotificationsPlugin>()?.requestPermissions(
      alert: true,
      badge: true,
      sound: true,
    );
  }

  /// Reemplaza todos los avisos programados por los de [reminders].
  Future<void> reschedule(List<Reminder> reminders) async {
    if (!_ready) return;
    await _plugin.cancelAllPendingNotifications();
    for (final n in planNotifications(reminders, DateTime.now())) {
      try {
        await _plugin.zonedSchedule(
          id: n.id,
          scheduledDate: tz.TZDateTime.from(n.at, tz.local),
          notificationDetails: _details,
          androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
          title: n.title,
          body: n.body,
        );
      } catch (e) {
        if (kDebugMode) debugPrint('No se pudo programar ${n.title}: $e');
      }
    }
  }

  Future<void> showNow(int id, String title, String body) async {
    if (!_ready) return;
    await _plugin.show(id: id, title: title, body: body, notificationDetails: _details);
  }
}
