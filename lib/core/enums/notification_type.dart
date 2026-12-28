import 'package:material_ui/material_ui.dart';

/// Notification type categories.
enum NotificationType {
  taskAssigned,
  taskStatusChanged,
  taskCommented,
  taskSlaBreach,
  taskSlaAtRisk,
  taskBlocked,
  reportSubmitted,
  reportApproved,
  reportRejected,
  reportNeedsRevision,
  dailyReportReminder,
  general;

  String get code {
    switch (this) {
      case NotificationType.taskAssigned:
        return 'task_assigned';
      case NotificationType.taskStatusChanged:
        return 'task_status_changed';
      case NotificationType.taskCommented:
        return 'task_commented';
      case NotificationType.taskSlaBreach:
        return 'task_sla_breach';
      case NotificationType.taskSlaAtRisk:
        return 'task_sla_at_risk';
      case NotificationType.taskBlocked:
        return 'task_blocked';
      case NotificationType.reportSubmitted:
        return 'report_submitted';
      case NotificationType.reportApproved:
        return 'report_approved';
      case NotificationType.reportRejected:
        return 'report_rejected';
      case NotificationType.reportNeedsRevision:
        return 'report_needs_revision';
      case NotificationType.dailyReportReminder:
        return 'daily_report_reminder';
      case NotificationType.general:
        return 'general';
    }
  }

  IconData get icon {
    switch (this) {
      case NotificationType.taskAssigned:
        return Icons.task_alt_outlined;
      case NotificationType.taskStatusChanged:
        return Icons.refresh_outlined;
      case NotificationType.taskCommented:
        return Icons.chat_bubble_outline;
      case NotificationType.taskSlaBreach:
        return Icons.timer_off_outlined;
      case NotificationType.taskSlaAtRisk:
        return Icons.warning_amber_outlined;
      case NotificationType.taskBlocked:
        return Icons.block_outlined;
      case NotificationType.reportSubmitted:
        return Icons.description_outlined;
      case NotificationType.reportApproved:
        return Icons.check_circle_outline;
      case NotificationType.reportRejected:
        return Icons.cancel;
      case NotificationType.reportNeedsRevision:
        return Icons.edit_outlined;
      case NotificationType.dailyReportReminder:
        return Icons.schedule_outlined;
      case NotificationType.general:
        return Icons.info_outline;
    }
  }

  Color get color {
    switch (this) {
      case NotificationType.taskAssigned:
      case NotificationType.taskStatusChanged:
      case NotificationType.taskCommented:
        return const Color(0xFF1976D2);
      case NotificationType.taskSlaBreach:
      case NotificationType.taskBlocked:
        return const Color(0xFFD32F2F);
      case NotificationType.taskSlaAtRisk:
        return const Color(0xFFF57C00);
      case NotificationType.reportSubmitted:
        return const Color(0xFF757575);
      case NotificationType.reportApproved:
        return const Color(0xFF2E7D32);
      case NotificationType.reportRejected:
      case NotificationType.reportNeedsRevision:
        return const Color(0xFFF57C00);
      case NotificationType.dailyReportReminder:
        return const Color(0xFF1565C0);
      case NotificationType.general:
        return const Color(0xFF757575);
    }
  }

  static NotificationType fromCode(String code) {
    switch (code.toLowerCase()) {
      case 'task_assigned':
        return NotificationType.taskAssigned;
      case 'task_status_changed':
        return NotificationType.taskStatusChanged;
      case 'task_commented':
        return NotificationType.taskCommented;
      case 'task_sla_breach':
        return NotificationType.taskSlaBreach;
      case 'task_sla_at_risk':
        return NotificationType.taskSlaAtRisk;
      case 'task_blocked':
        return NotificationType.taskBlocked;
      case 'report_submitted':
        return NotificationType.reportSubmitted;
      case 'report_approved':
        return NotificationType.reportApproved;
      case 'report_rejected':
        return NotificationType.reportRejected;
      case 'report_needs_revision':
        return NotificationType.reportNeedsRevision;
      case 'daily_report_reminder':
        return NotificationType.dailyReportReminder;
      case 'general':
      default:
        return NotificationType.general;
    }
  }
}