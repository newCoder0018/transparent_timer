import 'dart:convert';

enum ReminderCategory {
  isCalisma, // Work
  kisisel,   // Personal
  saglik,    // Health
  egitim,    // Education
  alisveris, // Shopping
  diger      // Other
}

enum ReminderPriority {
  dusuk,    // Low
  orta,     // Medium
  yuksek    // High
}

enum ReminderRepeat {
  tekSeferlik, // One-time
  gunluk,      // Daily
  haftalik,    // Weekly
  aylik,       // Monthly
  her25Dakika  // Every 25 minutes
}

class Reminder {
  final String id;
  final String title;
  final String description;
  final DateTime dateTime;
  final ReminderCategory category;
  final ReminderPriority priority;
  final bool isCompleted;
  final ReminderRepeat repeat;
  final int snoozeCount;
  final bool soundEnabled;
  final bool isAlerted;

  Reminder({
    required this.id,
    required this.title,
    required this.description,
    required this.dateTime,
    required this.category,
    required this.priority,
    this.isCompleted = false,
    this.repeat = ReminderRepeat.tekSeferlik,
    this.snoozeCount = 0,
    this.soundEnabled = true,
    this.isAlerted = false,
  });

  Reminder copyWith({
    String? id,
    String? title,
    String? description,
    DateTime? dateTime,
    ReminderCategory? category,
    ReminderPriority? priority,
    bool? isCompleted,
    ReminderRepeat? repeat,
    int? snoozeCount,
    bool? soundEnabled,
    bool? isAlerted,
  }) {
    return Reminder(
      id: id ?? this.id,
      title: title ?? this.title,
      description: description ?? this.description,
      dateTime: dateTime ?? this.dateTime,
      category: category ?? this.category,
      priority: priority ?? this.priority,
      isCompleted: isCompleted ?? this.isCompleted,
      repeat: repeat ?? this.repeat,
      snoozeCount: snoozeCount ?? this.snoozeCount,
      soundEnabled: soundEnabled ?? this.soundEnabled,
      isAlerted: isAlerted ?? this.isAlerted,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'id': id,
      'title': title,
      'description': description,
      'dateTime': dateTime.toIso8601String(),
      'category': category.name,
      'priority': priority.name,
      'isCompleted': isCompleted,
      'repeat': repeat.name,
      'snoozeCount': snoozeCount,
      'soundEnabled': soundEnabled,
      'isAlerted': isAlerted,
    };
  }

  factory Reminder.fromMap(Map<String, dynamic> map) {
    return Reminder(
      id: map['id'] ?? '',
      title: map['title'] ?? '',
      description: map['description'] ?? '',
      dateTime: DateTime.parse(map['dateTime']),
      category: ReminderCategory.values.firstWhere(
        (e) => e.name == map['category'] || (e.name == 'isCalisma' && map['category'] == 'is'),
        orElse: () => ReminderCategory.diger,
      ),
      priority: ReminderPriority.values.firstWhere(
        (e) => e.name == map['priority'],
        orElse: () => ReminderPriority.orta,
      ),
      isCompleted: map['isCompleted'] ?? false,
      repeat: ReminderRepeat.values.firstWhere(
        (e) => e.name == map['repeat'],
        orElse: () => ReminderRepeat.tekSeferlik,
      ),
      snoozeCount: map['snoozeCount'] ?? 0,
      soundEnabled: map['soundEnabled'] ?? true,
      isAlerted: map['isAlerted'] ?? false,
    );
  }

  String toJson() => json.encode(toMap());

  factory Reminder.fromJson(String source) => Reminder.fromMap(json.decode(source));
}
