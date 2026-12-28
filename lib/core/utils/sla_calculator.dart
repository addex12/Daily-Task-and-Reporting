import 'package:material_ui/material_ui.dart';

import '../constants/app_colors.dart';
import '../enums/task_priority.dart';

/// SLA settings loaded from Firestore /settings/sla
class SlaSettings {
  final int urgentHours;
  final int highHours;
  final int mediumHours;
  final int lowHours;
  final bool pauseOnBlocked;

  const SlaSettings({
    required this.urgentHours,
    required this.highHours,
    required this.mediumHours,
    required this.lowHours,
    this.pauseOnBlocked = false,
  });

  factory SlaSettings.fromMap(Map<String, dynamic> data) {
    return SlaSettings(
      urgentHours: (data['urgent'] as num?)?.toInt() ?? 4,
      highHours: (data['high'] as num?)?.toInt() ?? 8,
      mediumHours: (data['medium'] as num?)?.toInt() ?? 24,
      lowHours: (data['low'] as num?)?.toInt() ?? 72,
      pauseOnBlocked: (data['pauseOnBlocked'] as bool?) ?? false,
    );
  }

  int hoursForPriority(TaskPriority priority) {
    switch (priority) {
      case TaskPriority.urgent:
        return urgentHours;
      case TaskPriority.high:
        return highHours;
      case TaskPriority.medium:
        return mediumHours;
      case TaskPriority.low:
        return lowHours;
    }
  }
}

/// Calculates SLA deadlines, remaining time, and breach status.
class SlaCalculator {
  /// Returns the SLA deadline given creation time, priority, and settings.
  static DateTime computeDeadline(
    DateTime createdAt,
    TaskPriority priority,
    SlaSettings settings,
  ) {
    return createdAt.add(Duration(hours: settings.hoursForPriority(priority)));
  }

  /// Duration remaining until SLA breach (negative if already breached).
  static Duration remaining(DateTime slaDeadline) {
    return slaDeadline.difference(DateTime.now());
  }

  /// Color based on urgency of remaining time.
  static Color statusColor(DateTime slaDeadline) {
    final remaining = slaDeadline.difference(DateTime.now());
    if (remaining.isNegative) return AppColors.slaBreach;
    if (remaining.inMinutes < 30) return AppColors.slaBreach;
    if (remaining.inHours < 2) return AppColors.slaWarning;
    return AppColors.slaSafe;
  }

  /// Formatted chip label: "2h 14m left" or "BREACHED 2h ago"
  static String formatChip(DateTime slaDeadline) {
    final remaining = slaDeadline.difference(DateTime.now());
    if (remaining.isNegative) {
      final overdue = remaining.abs();
      if (overdue.inHours >= 1) {
        return 'BREACHED ${overdue.inHours}h ago';
      }
      return 'BREACHED ${overdue.inMinutes}m ago';
    }
    if (remaining.inDays >= 1) {
      return '${remaining.inDays}d ${remaining.inHours % 24}h left';
    }
    if (remaining.inHours >= 1) {
      return '${remaining.inHours}h ${remaining.inMinutes % 60}m left';
    }
    return '${remaining.inMinutes}m left';
  }

  /// Large display format for task detail screen.
  static String formatLarge(DateTime slaDeadline) {
    final remaining = slaDeadline.difference(DateTime.now());
    if (remaining.isNegative) {
      final overdue = remaining.abs();
      final days = overdue.inDays;
      if (days >= 1) return '⚠️ SLA BREACHED — $days days ago';
      if (overdue.inHours >= 1) return '⚠️ SLA BREACHED — ${overdue.inHours}h ago';
      return '⚠️ SLA BREACHED — ${overdue.inMinutes}m ago';
    }
    final days = remaining.inDays;
    final hours = remaining.inHours % 24;
    final minutes = remaining.inMinutes % 60;
    if (days >= 1) return 'Time remaining: $days d $hours h $minutes m';
    if (hours >= 1) return 'Time remaining: $hours h $minutes m';
    return 'Time remaining: $minutes m';
  }
}