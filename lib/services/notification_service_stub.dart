import '../models/reminder.dart';

class NotificationService {
  NotificationService._();
  static final NotificationService instance = NotificationService._();

  Future<void> initialize() async {}

  Future<void> scheduleReminderNotification(Reminder reminder) async {}

  Future<void> cancelReminderNotification(String id) async {}

  Future<void> cancelAllNotifications() async {}

  Future<void> showImmediateReminderNotification(Reminder reminder) async {}
}
