import 'dart:io';

import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as timezone_data;
import 'package:timezone/timezone.dart' as timezone;

import 'package:eva/models/eva_task.dart';

class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized || (!Platform.isAndroid && !Platform.isIOS)) return;

    timezone_data.initializeTimeZones();
    try {
      final localTimezone = await FlutterTimezone.getLocalTimezone();
      timezone.setLocalLocation(timezone.getLocation(localTimezone.identifier));
    } catch (_) {
      // Keep the timezone package default if the platform timezone is unavailable.
    }

    const settings = InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
      iOS: DarwinInitializationSettings(
        requestAlertPermission: false,
        requestBadgePermission: false,
        requestSoundPermission: false,
      ),
    );
    await _plugin.initialize(settings);
    _initialized = true;
  }

  Future<bool> requestPermission() async {
    await initialize();
    if (Platform.isAndroid) {
      final android = _plugin
          .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin
          >();
      final notificationPermission =
          await android?.requestNotificationsPermission() ?? true;
      await android?.requestExactAlarmsPermission();
      return notificationPermission;
    }
    if (Platform.isIOS) {
      final ios = _plugin
          .resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin
          >();
      return await ios?.requestPermissions(
            alert: true,
            badge: true,
            sound: true,
          ) ??
          false;
    }
    return false;
  }

  Future<void> schedule(EvaTask task) async {
    if (task.reminder == null || task.reminder!.isBefore(DateTime.now())) {
      await cancel(task.id);
      return;
    }
    await initialize();
    if (!_initialized) return;

    final reminder = task.reminder!;
    await _plugin.zonedSchedule(
      _notificationId(task.id),
      'A reminder from EVA',
      task.title,
      timezone.TZDateTime(
        timezone.local,
        reminder.year,
        reminder.month,
        reminder.day,
        reminder.hour,
        reminder.minute,
      ),
      const NotificationDetails(
        android: AndroidNotificationDetails(
          'eva_reminders',
          'Task reminders',
          channelDescription: 'Reminders for upcoming EVA tasks.',
          importance: Importance.high,
          priority: Priority.high,
        ),
        iOS: DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.exactAllowWhileIdle,
      payload: task.id,
    );
  }

  Future<void> cancel(String taskId) async {
    await initialize();
    if (!_initialized) return;
    await _plugin.cancel(_notificationId(taskId));
  }

  int _notificationId(String taskId) {
    final id = taskId.hashCode & 0x7fffffff;
    return id == 0 ? 1 : id;
  }
}
