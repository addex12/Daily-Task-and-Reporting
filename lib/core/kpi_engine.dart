import 'package:material_ui/material_ui.dart';

import 'enums/user_role.dart';
import 'models.dart';

class KpiCaps {
  KpiCaps(this.reason, this.cap);
  final String reason;
  final int cap;
}

class KpiResult {
  KpiResult({
    required this.user,
    required this.period,
    required this.score,
    required this.rawScore,
    required this.capped,
    required this.caps,
    required this.components,
    required this.weights,
    required this.tasks,
    required this.completed,
    required this.pending,
    required this.inProgress,
    required this.blocked,
    required this.overdue,
    required this.reports,
    required this.onTime,
    required this.slaPct,
    required this.reportDays,
    required this.expectedWorkdays,
    required this.reopenRate,
    required this.avgResponseHours,
    required this.overdueRatio,
    required this.consistency,
    required this.insufficient,
  });

  final AppUser user;
  final String period;
  final int score;
  final int rawScore;
  final bool capped;
  final List<KpiCaps> caps;
  final Map<String, int> components;
  final Map<String, int> weights;
  final List<TaskItem> tasks;
  final List<TaskItem> completed;
  final List<TaskItem> pending;
  final List<TaskItem> inProgress;
  final List<TaskItem> blocked;
  final List<TaskItem> overdue;
  final List<DailyReport> reports;
  final int onTime;
  final int slaPct;
  final int reportDays;
  final int expectedWorkdays;
  final double reopenRate;
  final double? avgResponseHours;
  final double overdueRatio;
  final int consistency;
  final bool insufficient;
}

class KpiEngine {
  static const Map<String, int> weights = {
    'delivery': 25,
    'sla': 20,
    'overdue': 15,
    'reports': 10,
    'backlog': 10,
    'blocked': 5,
    'consistency': 5,
    'response': 4,
    'quality': 4,
    'priority': 2,
  };

  static String normalizeRole(String? r) =>
      (r ?? '').trim().toLowerCase().replaceAll('-', '_').replaceAll(' ', '_');

  static String rating(int score) {
    if (score >= 92) return 'Elite';
    if (score >= 85) return 'Outstanding';
    if (score >= 78) return 'Strong';
    if (score >= 70) return 'Meets expectations';
    if (score >= 60) return 'Developing';
    if (score >= 45) return 'Needs improvement';
    return 'Critical';
  }

  static Color ratingColor(int score) {
    if (score >= 85) return const Color(0xFF16A34A);
    if (score >= 70) return const Color(0xFF2563EB);
    if (score >= 60) return const Color(0xFFF59E0B);
    if (score >= 45) return const Color(0xFFF97316);
    return const Color(0xFFDC2626);
  }

  static bool isSuperAdminUser(AppUser u, AppUser? currentSuperAdmin) {
    if (u.role == UserRole.superAdmin) return true;
    final id = u.id.toLowerCase();
    final email = u.email.toLowerCase();
    final name = u.name.toLowerCase();
    if (currentSuperAdmin != null) {
      if (currentSuperAdmin.role == UserRole.superAdmin) {
        if (id == currentSuperAdmin.id.toLowerCase()) return true;
        if (email.isNotEmpty && email == currentSuperAdmin.email.toLowerCase()) return true;
        if (name.isNotEmpty && name == currentSuperAdmin.name.toLowerCase()) return true;
      }
    }
    return false;
  }

  static List<AppUser> eligibleUsers(List<AppUser> users, AppUser? currentSuperAdmin) {
    return users.where((u) => !isSuperAdminUser(u, currentSuperAdmin)).toList()
      ..sort((a, b) => a.displayName.compareTo(b.displayName));
  }

  static int _workdays(String period) {
    if (period == 'all') return 0;
    final days = int.tryParse(period) ?? 30;
    int count = 0;
    final now = DateTime.now();
    for (int i = 0; i < days; i++) {
      final d = DateTime(now.year, now.month, now.day).subtract(Duration(days: i));
      if (d.weekday != DateTime.saturday && d.weekday != DateTime.sunday) count++;
    }
    return count;
  }

  static bool _inRange(DateTime? d, String period) {
    if (d == null) return false;
    if (period == 'all') return true;
    final days = int.tryParse(period) ?? 30;
    final cutoff = DateTime.now().subtract(Duration(days: days));
    return d.isAfter(cutoff) || d.isAtSameMomentAs(cutoff);
  }

  static DateTime _taskPeriodDate(TaskItem t) =>
      t.completedAt ?? t.updatedAt ?? t.dueDate ?? t.createdAt;

  static DateTime _reportPeriodDate(DailyReport r) => r.date;

  static KpiResult calculate({
    required AppUser user,
    required List<TaskItem> allTasks,
    required List<DailyReport> allReports,
    required String period,
  }) {
    final uid = user.id;
    final tasks = allTasks.where((t) {
      final ownerMatch = t.assignedTo == uid || t.assignedToName == user.displayName;
      return ownerMatch && _inRange(_taskPeriodDate(t), period);
    }).toList();

    final reports = allReports.where((r) {
      final ownerMatch = r.userId == uid || r.userDisplayName == user.displayName;
      return ownerMatch && _inRange(_reportPeriodDate(r), period);
    }).toList();

    final completed = tasks.where((t) => t.status == 'completed').toList();
    final pending = tasks.where((t) => t.status == 'pending').toList();
    final inProgress = tasks.where((t) => t.status == 'in_progress').toList();
    final blocked = tasks.where((t) => t.status == 'blocked').toList();
    final overdue = tasks.where((t) => t.isOverdue).toList();

    final taskCount = tasks.length;
    final completedCount = completed.length;

    final insufficient = taskCount < 3 && completedCount < 2;

    // Delivery
    double possible = 0;
    double delivered = 0;
    int onTimeCount = 0;
    int reopenedCount = 0;
    int documented = 0;
    final activeDates = <String>{};
    final responseHours = <double>[];

    for (final t in tasks) {
      final pts = priorityPoints(t.priority);
      possible += pts * 1.2;
      if (t.status == 'completed') {
        final due = t.dueDate;
        final done = t.completedAt ?? t.updatedAt;
        final onTime = !done.isAfter(due);
        if (onTime) onTimeCount++;
        double mult = onTime ? 1.2 : 0.75;
        if (t.reopened || t.reopenCount > 0) {
          mult *= 0.6;
          reopenedCount++;
        }
        delivered += pts * mult;
        activeDates.add(ymd(done));
        final a = t.createdAt;
        final u = t.firstUpdateAt ?? done;
        final diff = u.difference(a).inMinutes / 60.0;
        if (diff > 0) responseHours.add(diff);
        if (t.completionNotes.trim().length >= 10) documented++;
      }
    }

    final deliveryScore = possible > 0 ? ((delivered / possible) * 100).clamp(0, 100).round() : (taskCount > 0 ? 0 : 50);
    final slaScore = completedCount > 0 ? ((onTimeCount / completedCount) * 100).round() : (taskCount > 0 ? 0 : 50);

    // Reports
    final expDays = _workdays(period);
    final reportDates = <String>{};
    for (final r in reports) {
      final ds = ymd(r.date);
      if (ds.isNotEmpty) {
        reportDates.add(ds);
        activeDates.add(ds);
      }
    }
    final reportCount = reportDates.length;
    final reportScore = expDays > 0 ? ((reportCount / expDays) * 100).clamp(0, 100).round() : (reports.isNotEmpty ? 100 : 50);

    // Backlog
    final openCount = pending.length + inProgress.length + blocked.length;
    final stale = pending.where((t) => DateTime.now().difference(t.createdAt).inDays > 3).length;
    final backlogScore = taskCount > 0
        ? (100 - (openCount / taskCount) * 70 - (stale / taskCount) * 30).clamp(0, 100).round()
        : 50;

    // Overdue
    double overduePenalty = 0;
    for (final t in overdue) {
      overduePenalty += priorityPoints(t.priority) * 8;
    }
    final overdueScore = taskCount > 0 ? (100 - overduePenalty).clamp(0, 100).round() : 100;

    // Blocked
    final documentedBlocked = blocked.where((t) => t.blockedReason.trim().length >= 8).length;
    final blockedScore = blocked.isNotEmpty
        ? ((documentedBlocked / blocked.length) * 70 + (1 - blocked.length / (taskCount == 0 ? 1 : taskCount)) * 30).clamp(0, 100).round()
        : 100;

    // Consistency
    final consistencyScore = expDays > 0
        ? ((activeDates.length / expDays) * 100).clamp(0, 100).round()
        : (activeDates.isNotEmpty ? 75 : 50);

    // Response time
    double? avgHours;
    if (responseHours.isNotEmpty) {
      avgHours = responseHours.reduce((a, b) => a + b) / responseHours.length;
    }
    final responseScore = avgHours == null
        ? 60
        : avgHours < 4
            ? 100
            : avgHours < 12
                ? 85
                : avgHours < 24
                    ? 70
                    : avgHours < 72
                        ? 50
                        : 25;

    // Quality
    final reopenRate = completedCount > 0 ? reopenedCount / completedCount : 0.0;
    final docRate = completedCount > 0 ? documented / completedCount : 0.0;
    final qualityScore = completedCount > 0
        ? (((1 - reopenRate) * 60 + docRate * 40)).clamp(0, 100).round()
        : 50;

    // Priority focus
    final highTasks = tasks.where((t) => t.priority == 'critical' || t.priority == 'high').toList();
    final highDone = highTasks.where((t) => t.status == 'completed').length;
    final priorityScore = highTasks.isNotEmpty ? ((highDone / highTasks.length) * 100).round() : 50;

    final components = <String, int>{
      'delivery': deliveryScore,
      'sla': slaScore,
      'overdue': overdueScore,
      'reports': reportScore,
      'backlog': backlogScore,
      'blocked': blockedScore,
      'consistency': consistencyScore,
      'response': responseScore,
      'quality': qualityScore,
      'priority': priorityScore,
    };

    int score = 0;
    weights.forEach((k, w) {
      score += ((components[k] ?? 0) * w / 100).round();
    });
    score = score.clamp(0, 100);

    final caps = <KpiCaps>[];
    if (taskCount >= 4) {
      final ratio = overdue.length / taskCount;
      if (ratio > 0.30) {
        caps.add(KpiCaps('Overdue workload > 30% of tasks', 55));
      } else if (ratio > 0.15) {
        caps.add(KpiCaps('Overdue workload > 15% of tasks', 70));
      }
    }
    if (completedCount >= 5) {
      if (slaScore < 15) {
        caps.add(KpiCaps('SLA compliance below 15%', 65));
      } else if (slaScore < 30) {
        caps.add(KpiCaps('SLA compliance below 30%', 75));
      }
    }
    if (completedCount >= 3) {
      if (reopenRate > 0.30) {
        caps.add(KpiCaps('Reopen rate > 30%', 60));
      } else if (reopenRate > 0.15) {
        caps.add(KpiCaps('Reopen rate > 15%', 75));
      }
    }
    if (period != 'all' && (int.tryParse(period) ?? 0) >= 7) {
      if (reports.isEmpty && (int.tryParse(period) ?? 0) >= 14) {
        caps.add(KpiCaps('No daily reports in the last $period days', 65));
      } else if (reports.isEmpty) {
        caps.add(KpiCaps('No daily reports in the last 7 days', 75));
      }
    }
    if (expDays >= 5 && consistencyScore < 25) {
      caps.add(KpiCaps('Work consistency below 25%', 75));
    }

    final rawScore = score;
    bool capped = false;
    if (caps.isNotEmpty) {
      final lowest = caps.map((c) => c.cap).reduce((a, b) => a < b ? a : b);
      if (lowest < score) {
        score = lowest;
        capped = true;
      }
    }

    return KpiResult(
      user: user,
      period: period,
      score: insufficient ? 0 : score,
      rawScore: rawScore,
      capped: capped,
      caps: caps,
      components: components,
      weights: weights,
      tasks: tasks,
      completed: completed,
      pending: pending,
      inProgress: inProgress,
      blocked: blocked,
      overdue: overdue,
      reports: reports,
      onTime: onTimeCount,
      slaPct: slaScore,
      reportDays: reportCount,
      expectedWorkdays: expDays,
      reopenRate: reopenRate,
      avgResponseHours: avgHours,
      overdueRatio: taskCount > 0 ? overdue.length / taskCount : 0,
      consistency: consistencyScore,
      insufficient: insufficient,
    );
  }

  static List<KpiResult> teamRanking({
    required List<AppUser> users,
    required List<TaskItem> allTasks,
    required List<DailyReport> allReports,
    required String period,
    required AppUser? currentSuperAdmin,
  }) {
    final list = eligibleUsers(users, currentSuperAdmin).map((u) {
      return calculate(user: u, allTasks: allTasks, allReports: allReports, period: period);
    }).toList();
    list.sort((a, b) => b.score.compareTo(a.score));
    return list;
  }

  static int streakWeeks(AppUser user, List<TaskItem> allTasks, int targetCompletion) {
    int streak = 0;
    final now = DateTime.now();
    for (int w = 0; w < 4; w++) {
      final end = now.subtract(Duration(days: w * 7));
      final start = end.subtract(const Duration(days: 6));
      final tasks = allTasks.where((t) {
        if (t.assignedTo != user.id) return false;
        final d = t.completedAt ?? t.updatedAt;
        return !d.isBefore(start) && !d.isAfter(end);
      }).toList();
      final done = tasks.where((t) => t.status == 'completed').length;
      final ratio = tasks.isEmpty ? 0 : done / tasks.length;
      if (ratio >= targetCompletion / 100) {
        streak++;
      } else {
        break;
      }
    }
    return streak;
  }
}
