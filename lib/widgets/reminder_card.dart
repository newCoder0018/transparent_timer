import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../models/reminder.dart';
import '../theme/app_theme.dart';

class ReminderCard extends StatelessWidget {
  final Reminder reminder;
  final VoidCallback onToggleComplete;
  final VoidCallback onDelete;
  final VoidCallback onEdit;
  final VoidCallback onTestAlarm;

  const ReminderCard({
    super.key,
    required this.reminder,
    required this.onToggleComplete,
    required this.onDelete,
    required this.onEdit,
    required this.onTestAlarm,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final catColor = AppTheme.getCategoryColor(reminder.category.name);
    final catIcon = AppTheme.getCategoryIcon(reminder.category.name);
    final catTitle = AppTheme.getCategoryTitle(reminder.category.name);
    final priColor = AppTheme.getPriorityColor(reminder.priority.name);
    final priTitle = AppTheme.getPriorityTitle(reminder.priority.name);

    // Format target time beautifully in Turkish
    String formattedTime = '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final reminderDate = DateTime(reminder.dateTime.year, reminder.dateTime.month, reminder.dateTime.day);

    if (reminderDate == today) {
      formattedTime = 'Bugün, ${DateFormat('HH:mm').format(reminder.dateTime)}';
    } else if (reminderDate == today.add(const Duration(days: 1))) {
      formattedTime = 'Yarın, ${DateFormat('HH:mm').format(reminder.dateTime)}';
    } else {
      formattedTime = DateFormat('dd MMMM yyyy, HH:mm', 'tr_TR').format(reminder.dateTime);
    }

    // Is missed/overdue check
    final isOverdue = !reminder.isCompleted && reminder.dateTime.isBefore(now);

    return Dismissible(
      key: Key(reminder.id),
      direction: DismissDirection.horizontal,
      onDismissed: (direction) {
        if (direction == DismissDirection.endToStart) {
          onDelete();
        } else if (direction == DismissDirection.startToEnd) {
          onToggleComplete();
        }
      },
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.endToStart) {
          return await showDialog<bool>(
            context: context,
            builder: (context) => AlertDialog(
              title: const Text('Silme Onayı'),
              content: const Text('Bu hatırlatıcıyı silmek istediğinize emin misiniz?'),
              actions: [
                TextButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  child: const Text('İptal', style: TextStyle(color: Colors.grey)),
                ),
                TextButton(
                  onPressed: () => Navigator.of(context).pop(true),
                  child: const Text('Sil', style: TextStyle(color: AppTheme.accentRose)),
                ),
              ],
            ),
          );
        }
        return true;
      },
      background: Container(
        alignment: Alignment.centerLeft,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: reminder.isCompleted ? AppTheme.accentAmber.withOpacity(0.8) : AppTheme.accentGreen.withOpacity(0.8),
          borderRadius: BorderRadius.circular(20),
        ),
        child: Row(
          children: [
            Icon(
              reminder.isCompleted ? Icons.undo_rounded : Icons.check_rounded,
              color: Colors.white,
              size: 28,
            ),
            const SizedBox(width: 8),
            Text(
              reminder.isCompleted ? 'Aktif Yap' : 'Tamamla',
              style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
            ),
          ],
        ),
      ),
      secondaryBackground: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          color: AppTheme.accentRose.withOpacity(0.8),
          borderRadius: BorderRadius.circular(20),
        ),
        child: const Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              'Sil',
              style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 16),
            ),
            SizedBox(width: 8),
            Icon(
              Icons.delete_outline_rounded,
              color: Colors.white,
              size: 28,
            ),
          ],
        ),
      ),
      child: AnimatedOpacity(
        duration: const Duration(milliseconds: 300),
        opacity: reminder.isCompleted ? 0.65 : 1.0,
        child: Container(
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: isDark ? AppTheme.darkCard : Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isOverdue 
                  ? AppTheme.accentRose.withOpacity(0.4)
                  : (isDark ? AppTheme.darkCardBorder : AppTheme.lightCardBorder),
              width: isOverdue ? 1.5 : 1.0,
            ),
            boxShadow: isDark
                ? []
                : [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.03),
                      blurRadius: 8,
                      offset: const Offset(0, 4),
                    ),
                  ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(20),
            child: Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                leading: GestureDetector(
                  onTap: onToggleComplete,
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 250),
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: reminder.isCompleted
                          ? catColor.withOpacity(0.1)
                          : Colors.transparent,
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: reminder.isCompleted ? catColor : catColor.withOpacity(0.5),
                        width: 2.5,
                      ),
                    ),
                    child: Center(
                      child: reminder.isCompleted
                          ? Icon(Icons.check_rounded, color: catColor, size: 22)
                          : Icon(catIcon, color: catColor.withOpacity(0.8), size: 20),
                    ),
                  ),
                ),
                title: Row(
                  children: [
                    Expanded(
                      child: Text(
                        reminder.title,
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          decoration: reminder.isCompleted ? TextDecoration.lineThrough : null,
                          color: reminder.isCompleted
                              ? (isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary)
                              : (isDark ? AppTheme.darkTextPrimary : AppTheme.lightTextPrimary),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    // Priority Badge
                    if (!reminder.isCompleted)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: priColor.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          priTitle,
                          style: TextStyle(
                            color: priColor,
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                  ],
                ),
                subtitle: Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Row(
                    children: [
                      Icon(
                        Icons.access_time_rounded,
                        size: 14,
                        color: isOverdue
                            ? AppTheme.accentRose
                            : (isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary),
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          formattedTime,
                          style: TextStyle(
                            fontSize: 12.5,
                            fontWeight: isOverdue ? FontWeight.bold : FontWeight.normal,
                            color: isOverdue
                                ? AppTheme.accentRose
                                : (isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary),
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (reminder.repeat != ReminderRepeat.tekSeferlik && !reminder.isCompleted) ...[
                        const SizedBox(width: 10),
                        Container(
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            color: isDark ? Colors.white10 : Colors.black.withOpacity(0.1),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            Icons.repeat_rounded,
                            size: 11,
                            color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                children: [
                  Padding(
                    padding: const EdgeInsets.only(left: 20, right: 20, bottom: 16, top: 4),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (reminder.description.isNotEmpty) ...[
                          Text(
                            reminder.description,
                            style: TextStyle(
                              fontSize: 14,
                              color: isDark ? AppTheme.darkTextSecondary : AppTheme.lightTextSecondary,
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        // Info Row details
                        Wrap(
                          spacing: 8.0,
                          runSpacing: 8.0,
                          children: [
                            _buildInfoChip(
                              context,
                              'Kategori: $catTitle',
                              catColor.withOpacity(0.15),
                              catColor,
                              isDark,
                            ),
                            if (reminder.repeat != ReminderRepeat.tekSeferlik)
                              _buildInfoChip(
                                context,
                                'Tekrar: ${_getRepeatTitle(reminder.repeat)}',
                                (isDark ? Colors.white10 : Colors.black.withOpacity(0.1)),
                                (isDark ? AppTheme.darkTextPrimary : AppTheme.lightTextPrimary),
                                isDark,
                              ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        const Divider(height: 1, color: Colors.grey),
                        const SizedBox(height: 12),
                        // Actions row
                        Row(
                          mainAxisAlignment: MainAxisAlignment.end,
                          children: [
                            // Test Alarm Simulator Button
                            if (!reminder.isCompleted)
                              TextButton.icon(
                                onPressed: onTestAlarm,
                                icon: const Icon(Icons.play_circle_outline_rounded, size: 18, color: Colors.amber),
                                label: const Text('Alarmı Test Et', style: TextStyle(color: Colors.amber)),
                                style: TextButton.styleFrom(
                                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                                ),
                              ),
                            const SizedBox(width: 8),
                            TextButton.icon(
                              onPressed: onEdit,
                              icon: const Icon(Icons.edit_outlined, size: 18),
                              label: const Text('Düzenle'),
                              style: TextButton.styleFrom(
                                foregroundColor: AppTheme.primary,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              ),
                            ),
                            const SizedBox(width: 8),
                            TextButton.icon(
                              onPressed: onDelete,
                              icon: const Icon(Icons.delete_outline_rounded, size: 18),
                              label: const Text('Sil'),
                              style: TextButton.styleFrom(
                                foregroundColor: AppTheme.accentRose,
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildInfoChip(
    BuildContext context,
    String label,
    Color bgColor,
    Color textColor,
    bool isDark,
  ) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: textColor,
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  String _getRepeatTitle(ReminderRepeat repeat) {
    switch (repeat) {
      case ReminderRepeat.tekSeferlik:
        return 'Tek Seferlik';
      case ReminderRepeat.gunluk:
        return 'Günlük';
      case ReminderRepeat.haftalik:
        return 'Haftalık';
      case ReminderRepeat.aylik:
        return 'Aylık';
      case ReminderRepeat.her25Dakika:
        return '25 Dakikada Bir';
    }
  }
}
