import 'dart:io';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import '../models/reminder.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  final FlutterLocalNotificationsPlugin _plugin = FlutterLocalNotificationsPlugin();
  bool _initialized = false;
  bool get _isSupported => Platform.isAndroid || Platform.isIOS || Platform.isMacOS;

  Future<void> initialize() async {
    if (!_isSupported) {
      _initialized = true;
      return;
    }
    if (_initialized) return;

    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');
    final darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    final settings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
      macOS: darwinSettings,
    );

    await _plugin.initialize(settings);
    await _requestPermissions();
    _initialized = true;
  }

  Future<void> _requestPermissions() async {
    if (!_isSupported) return;
    if (Platform.isAndroid) {
      final dynamic androidImpl = _plugin.resolvePlatformSpecificImplementation();
      await androidImpl?.requestPermission();
    } else if (Platform.isIOS || Platform.isMacOS) {
      final dynamic darwinImpl = _plugin.resolvePlatformSpecificImplementation();
      await darwinImpl?.requestPermissions(alert: true, badge: true, sound: true);
    }
  }

  int _idFrom(String id) => id.hashCode & 0x7fffffff;

  NotificationDetails _notificationDetails() {
    return NotificationDetails(
      android: AndroidNotificationDetails(
        'reminder_channel',
        '🐱 Kedi Hatırlatıcıları',
        channelDescription: 'Kedi temalı ekrandan kalkma hatırlatıcıları',
        importance: Importance.max,
        priority: Priority.high,
        playSound: true,
        ticker: '🐱',
        styleInformation: const BigTextStyleInformation(
          'Ekran başında biraz mola ver, tatlı bir kedi seni bekliyor. 🐱',
        ),
      ),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
      macOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
      ),
    );
  }

  String _bodyFor(Reminder reminder) {
    if (reminder.description.isEmpty) {
      return 'Ekrandan ara ver ve kısa bir mola ver.';
    }
    return reminder.description;
  }

  Future<void> scheduleReminderNotification(Reminder reminder) async {
    await initialize();
    if (!_isSupported) return;
    final id = _idFrom(reminder.id);
    final scheduledDate = reminder.dateTime.isBefore(DateTime.now())
        ? DateTime.now().add(const Duration(seconds: 1))
        : reminder.dateTime;

    await _plugin.cancel(id);
    await _plugin.schedule(
      id,
      '🐱 ${reminder.title}',
      _bodyFor(reminder),
      scheduledDate,
      _notificationDetails(),
      androidAllowWhileIdle: true,
    );
  }

  Future<void> showImmediateReminderNotification(Reminder reminder) async {
    await initialize();
    if (!_isSupported) return;
    await _plugin.show(
      _idFrom(reminder.id),
      '🐱 ${reminder.title}',
      _bodyFor(reminder),
      _notificationDetails(),
      payload: reminder.id,
    );
  }

  Future<void> cancelReminderNotification(String id) async {
    await initialize();
    if (!_isSupported) return;
    await _plugin.cancel(_idFrom(id));
  }

  Future<void> cancelAllNotifications() async {
    await initialize();
    if (!_isSupported) return;
    await _plugin.cancelAll();
  }
}
