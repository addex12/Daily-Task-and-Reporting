import 'package:intl/intl.dart';

/// Date/time formatting helpers for the app.
class DateUtils {
  static final _dateFormatter = DateFormat('yyyy-MM-dd');
  static final _dateTimeFormatter = DateFormat('yyyy-MM-dd HH:mm');
  static final _relativeFormatter = DateFormat.yMMMd().add_jm();
  static final _dayFormatter = DateFormat('EEE dd');
  static final _monthFormatter = DateFormat('MMM');

  /// Format as YYYY-MM-DD
  static String date(DateTime dateTime) => _dateFormatter.format(dateTime);

  /// Format as YYYY-MM-DD HH:mm
  static String dateTime(DateTime dateTime) => _dateTimeFormatter.format(dateTime);

  /// Format for display: "Nov 28, 2026 at 14:32"
  static String display(DateTime dateTime) => _relativeFormatter.format(dateTime);

  /// Format day label for charts: "Mon 28"
  static String dayLabel(DateTime dateTime) => _dayFormatter.format(dateTime);

  /// Format month label: "Nov"
  static String monthLabel(DateTime dateTime) => _monthFormatter.format(dateTime);

  /// Check if two dates are the same day
  static bool isSameDay(DateTime a, DateTime b) {
    return a.year == b.year && a.month == b.month && a.day == b.day;
  }

  /// Check if date is today
  static bool isToday(DateTime dateTime) {
    final now = DateTime.now();
    return isSameDay(dateTime, now);
  }

  /// Check if date is yesterday
  static bool isYesterday(DateTime dateTime) {
    final yesterday = DateTime.now().subtract(const Duration(days: 1));
    return isSameDay(dateTime, yesterday);
  }

  /// Relative time: "2 minutes ago", "3 hours ago", "Yesterday", etc.
  static String relative(DateTime dateTime) {
    final now = DateTime.now();
    final diff = now.difference(dateTime);

    if (diff.inSeconds < 60) return 'Just now';
    if (diff.inMinutes < 60) return '${diff.inMinutes} minute${diff.inMinutes > 1 ? 's' : ''} ago';
    if (diff.inHours < 24) return '${diff.inHours} hour${diff.inHours > 1 ? 's' : ''} ago';
    if (diff.inDays == 1) return 'Yesterday';
    if (diff.inDays < 7) return '${diff.inDays} days ago';
    return date(dateTime);
  }

  /// Start of day
  static DateTime startOfDay(DateTime dateTime) =>
      DateTime(dateTime.year, dateTime.month, dateTime.day);

  /// End of day
  static DateTime endOfDay(DateTime dateTime) =>
      DateTime(dateTime.year, dateTime.month, dateTime.day, 23, 59, 59);

  /// Add business hours (skips weekends) — simplified
  static DateTime addBusinessHours(DateTime start, int hours) {
    var result = start;
    var remaining = hours;
    while (remaining > 0) {
      if (result.weekday >= DateTime.monday && result.weekday <= DateTime.friday) {
        final endOfWorkDay = DateTime(result.year, result.month, result.day, 17, 0);
        if (result.isBefore(endOfWorkDay)) {
          final canWork = endOfWorkDay.difference(result).inHours;
          final workNow = remaining < canWork ? remaining : canWork;
          result = result.add(Duration(hours: workNow));
          remaining -= workNow;
        }
      }
      if (remaining > 0) {
        result = DateTime(result.year, result.month, result.day + 1, 9, 0);
      }
    }
    return result;
  }
}