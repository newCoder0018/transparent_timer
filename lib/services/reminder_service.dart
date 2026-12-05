import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/reminder.dart';
import 'notification_service.dart';

class ReminderService extends ChangeNotifier {
  static final ReminderService _instance = ReminderService._internal();
  factory ReminderService() => _instance;
  ReminderService._internal() {
    _init();
  }

  List<Reminder> _reminders = [];
  bool _isLoaded = false;
  Reminder? _activeAlarm;
  Timer? _alarmCheckTimer;

  List<Reminder> get reminders => _reminders;
  bool get isLoaded => _isLoaded;
  Reminder? get activeAlarm => _activeAlarm;

  // Initialize service
  Future<void> _init() async {
    await loadReminders();
    await NotificationService.instance.initialize();
    await _scheduleStoredNotifications();
    _startAlarmCheckTimer();
  }

  // Schedule notifications for active reminders
  Future<void> _scheduleStoredNotifications() async {
    for (final reminder in _reminders) {
      if (!reminder.isCompleted && !reminder.isAlerted) {
        await NotificationService.instance.scheduleReminderNotification(reminder);
      }
    }
  }

  // Load reminders from SharedPreferences
  Future<void> loadReminders() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final String? jsonStr = prefs.getString('reminders_list');
      
      if (jsonStr != null) {
        final List<dynamic> decoded = json.decode(jsonStr);
        _reminders = decoded.map((item) => Reminder.fromMap(item)).toList();
      } else {
        // Seed default reminders on first run
        _seedDefaultReminders();
        await saveReminders();
      }
      _isLoaded = true;
      notifyListeners();
    } catch (e) {
      debugPrint("Error loading reminders: $e");
      // Fallback seed
      if (_reminders.isEmpty) {
        _seedDefaultReminders();
      }
      _isLoaded = true;
      notifyListeners();
    }
  }

  // Save reminders to SharedPreferences
  Future<void> saveReminders() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final List<Map<String, dynamic>> maps = _reminders.map((r) => r.toMap()).toList();
      await prefs.setString('reminders_list', json.encode(maps));
    } catch (e) {
      debugPrint("Error saving reminders: $e");
    }
  }

  // Seed a single default reminder for taking a break from the screen every 25 minutes
  void _seedDefaultReminders() {
    final now = DateTime.now();
    _reminders = [
      Reminder(
        id: 'seed_1',
        title: '🐱 Ekrandan kafanı kaldır',
        description: 'Her 25 dakikada bir kısa bir mola ver ve başını ekrandan kaldır.',
        dateTime: now.add(const Duration(minutes: 1)),
        category: ReminderCategory.kisisel,
        priority: ReminderPriority.orta,
        repeat: ReminderRepeat.her25Dakika,
      ),
    ];
  }

  // Start periodic timer to check for alarms
  void _startAlarmCheckTimer() {
    _alarmCheckTimer?.cancel();
    _alarmCheckTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      _checkForAlarms();
    });
  }

  // Check if any reminder is due
  void _checkForAlarms() {
    if (_activeAlarm != null) return; // Wait until current alarm is resolved

    final now = DateTime.now();
    for (int i = 0; i < _reminders.length; i++) {
      final r = _reminders[i];
      // Due condition: Active, not completed, not already alerted, and target time <= now
      if (!r.isCompleted && !r.isAlerted && r.dateTime.isBefore(now)) {
        // Trigger alarm!
        _activeAlarm = r;
        
        // Mark as alerted so it doesn't trigger again immediately
        _reminders[i] = r.copyWith(isAlerted: true);
        saveReminders();
        NotificationService.instance.showImmediateReminderNotification(r);
        notifyListeners();
        break; // Only trigger one alarm at a time
      }
    }
  }

  // Dismiss / Clear current alarm
  void dismissAlarm() {
    _activeAlarm = null;
    notifyListeners();
  }

  // Complete reminder
  Future<void> completeReminder(String id) async {
    final index = _reminders.indexWhere((r) => r.id == id);
    if (index != -1) {
      final r = _reminders[index];
      
      // If it's a repeating reminder, calculate next occurrence instead of just marking complete
      if (r.repeat != ReminderRepeat.tekSeferlik) {
        DateTime nextTime;
        switch (r.repeat) {
          case ReminderRepeat.gunluk:
            nextTime = r.dateTime.add(const Duration(days: 1));
            break;
          case ReminderRepeat.haftalik:
            nextTime = r.dateTime.add(const Duration(days: 7));
            break;
          case ReminderRepeat.aylik:
            // Approximate a month as 30 days
            nextTime = r.dateTime.add(const Duration(days: 30));
            break;
          case ReminderRepeat.her25Dakika:
            nextTime = r.dateTime.add(const Duration(minutes: 25));
            break;
          default:
            nextTime = r.dateTime.add(const Duration(days: 1));
        }
        
        // Update to next date, reset alerted state
        _reminders[index] = r.copyWith(
          dateTime: nextTime,
          isAlerted: false,
          snoozeCount: 0,
        );

        await NotificationService.instance.scheduleReminderNotification(_reminders[index]);
      } else {
        // One-time reminder: Mark completed
        _reminders[index] = r.copyWith(
          isCompleted: true,
          isAlerted: true,
        );

        await NotificationService.instance.cancelReminderNotification(id);
      }

      if (_activeAlarm?.id == id) {
        _activeAlarm = null;
      }
      
      await saveReminders();
      notifyListeners();
    }
  }

  // Complete one-time reminder explicitly (or toggle complete/incomplete)
  Future<void> toggleReminderCompletion(String id) async {
    final index = _reminders.indexWhere((r) => r.id == id);
    if (index != -1) {
      final r = _reminders[index];
      _reminders[index] = r.copyWith(
        isCompleted: !r.isCompleted,
        isAlerted: !r.isCompleted ? false : r.isAlerted, // reset alert if re-activating
      );
      
      if (_reminders[index].isCompleted) {
        await NotificationService.instance.cancelReminderNotification(id);
      } else {
        await NotificationService.instance.scheduleReminderNotification(_reminders[index]);
      }
      
      if (_activeAlarm?.id == id && _reminders[index].isCompleted) {
        _activeAlarm = null;
      }
      
      await saveReminders();
      notifyListeners();
    }
  }

  // Snooze reminder
  Future<void> snoozeReminder(String id, int minutes) async {
    final index = _reminders.indexWhere((r) => r.id == id);
    if (index != -1) {
      final r = _reminders[index];
      _reminders[index] = r.copyWith(
        dateTime: DateTime.now().add(Duration(minutes: minutes)),
        isAlerted: false,
        snoozeCount: r.snoozeCount + 1,
      );
      
      if (_activeAlarm?.id == id) {
        _activeAlarm = null;
      }

      await NotificationService.instance.scheduleReminderNotification(_reminders[index]);
      await saveReminders();
      notifyListeners();
    }
  }

  // Add a new reminder
  Future<void> addReminder(Reminder reminder) async {
    _reminders.add(reminder);
    // Sort reminders chronologically
    _sortReminders();
    await saveReminders();
    await NotificationService.instance.scheduleReminderNotification(reminder);
    notifyListeners();
  }

  // Update an existing reminder
  Future<void> updateReminder(Reminder updatedReminder) async {
    final index = _reminders.indexWhere((r) => r.id == updatedReminder.id);
    if (index != -1) {
      _reminders[index] = updatedReminder;
      _sortReminders();
      await saveReminders();
      await NotificationService.instance.scheduleReminderNotification(updatedReminder);
      notifyListeners();
    }
  }

  // Delete a reminder
  Future<void> deleteReminder(String id) async {
    _reminders.removeWhere((r) => r.id == id);
    await NotificationService.instance.cancelReminderNotification(id);
    if (_activeAlarm?.id == id) {
      _activeAlarm = null;
    }
    await saveReminders();
    notifyListeners();
  }

  void _sortReminders() {
    _reminders.sort((a, b) => a.dateTime.compareTo(b.dateTime));
  }

  @override
  void dispose() {
    _alarmCheckTimer?.cancel();
    super.dispose();
  }
}
