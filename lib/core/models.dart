import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:material_ui/material_ui.dart';

import './enums/user_role.dart';

DateTime? parseDate(dynamic v) {
  if (v == null) return null;
  if (v is Timestamp) return v.toDate();
  if (v is DateTime) return v;
  if (v is int)
    return DateTime.fromMillisecondsSinceEpoch(
      v < 1000000000000 ? v * 1000 : v,
    );
  if (v is String) {
    final s = v.trim();
    if (s.isEmpty || s == 'Invalid Date' || s.contains('NaN')) return null;
    return DateTime.tryParse(s);
  }
  if (v is Map) {
    final sec = v['seconds'] ?? v['_seconds'];
    final nano = v['nanoseconds'] ?? v['_nanoseconds'] ?? 0;
    if (sec is num) {
      return DateTime.fromMillisecondsSinceEpoch(
        (sec * 1000).round() + (nano is num ? (nano / 1000000).round() : 0),
      );
    }
  }
  return null;
}

String ymd(DateTime? d) {
  if (d == null) return '';
  return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

String normalizeStatus(String? raw) {
  final s = (raw ?? '')
      .trim()
      .toLowerCase()
      .replaceAll('-', '_')
      .replaceAll(' ', '_');
  if (['completed', 'complete', 'closed', 'resolved', 'done'].contains(s))
    return 'completed';
  if (['in_progress', 'inprogress', 'working', 'in_process'].contains(s))
    return 'in_progress';
  if (['blocked', 'block', 'on_hold'].contains(s)) return 'blocked';
  if (['pending_review', 'pendingreview', 'in_review'].contains(s))
    return 'pending_review';
  if (['cancelled', 'canceled'].contains(s)) return 'cancelled';
  return 'pending';
}

String normalizePriority(String? raw) {
  final p = (raw ?? 'medium').trim().toLowerCase();
  if (p == 'urgent' || p == 'critical') return 'critical';
  if (p == 'high') return 'high';
  if (p == 'low') return 'low';
  return 'medium';
}

int priorityPoints(String? raw) {
  switch (normalizePriority(raw)) {
    case 'critical':
      return 8;
    case 'high':
      return 5;
    case 'low':
      return 1;
    default:
      return 3;
  }
}

class AppUser {
  AppUser({
    required this.id,
    required this.name,
    required this.email,
    required this.role,
    required this.campusId,
    required this.phone,
    required this.active,
    this.department,
    this.jobTitle,
    this.employeeId,
    this.profilePictureUrl,
    this.skills = const <String>[],
    this.bio,
    this.fcmToken,
    this.notificationPreferences,
    this.createdAt,
    this.lastLoginAt,
  });

  final String id;
  final String name;
  final String email;
  final UserRole role;
  final String campusId;
  final String phone;
  final bool active;
  final String? department;
  final String? jobTitle;
  final String? employeeId;
  final String? profilePictureUrl;
  final List<String> skills;
  final String? bio;
  final String? fcmToken;
  final Map<String, dynamic>? notificationPreferences;
  final DateTime? createdAt;
  final DateTime? lastLoginAt;

  String get displayName => name.isNotEmpty ? name : email;
  String get roleDisplayTitle => role.displayTitle;

  String get initials {
    final parts = name.trim().split(RegExp(r'\s+'));
    if (parts.length >= 2 && parts[0].isNotEmpty && parts[1].isNotEmpty) {
      return '${parts[0][0]}${parts[1][0]}'.toUpperCase();
    }
    if (name.isNotEmpty) return name[0].toUpperCase();
    return email.isNotEmpty ? email[0].toUpperCase() : '?';
  }

  bool get canCreateTasks => role.canCreateTasks;
  bool get canManageUsers => role.canManageUsers;
  bool get canApproveReports => role.canApproveReports;
  bool get canChangeRoles => role.canChangeRoles;
  bool get canAccessSettings => role.canAccessSettings;
  bool get canViewAnalysis => role.canViewAnalysis;
  bool get canViewUsers => role.canViewUsers;

  factory AppUser.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data() ?? <String, dynamic>{};
    return AppUser(
      id: snapshot.id,
      name: (data['name'] ?? data['fullName'] ?? '').toString(),
      email: (data['email'] ?? '').toString(),
      role: UserRole.fromCode(data['role']?.toString()),
      campusId: (data['campusId'] ?? data['campus'] ?? '').toString(),
      phone: (data['phone'] ?? '').toString(),
      active: data['active'] is bool ? data['active'] as bool : true,
      department: data['department']?.toString(),
      jobTitle: (data['jobTitle'] ?? data['title'])?.toString(),
      employeeId: (data['employeeId'] ?? data['empId'])?.toString(),
      profilePictureUrl: data['profilePictureUrl']?.toString(),
      skills: (data['skills'] is List)
          ? (data['skills'] as List).map((e) => e.toString()).toList()
          : <String>[],
      bio: data['bio']?.toString(),
      fcmToken: data['fcmToken']?.toString(),
      notificationPreferences: data['notificationPreferences'] is Map
          ? Map<String, dynamic>.from(data['notificationPreferences'] as Map)
          : null,
      createdAt: parseDate(data['createdAt']),
      lastLoginAt: parseDate(data['lastLoginAt']),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'name': name,
    'fullName': name,
    'email': email,
    'role': role.code,
    'campusId': campusId,
    'phone': phone,
    'active': active,
    'department': department ?? '',
    'jobTitle': jobTitle ?? '',
    'employeeId': employeeId ?? '',
    'profilePictureUrl': profilePictureUrl,
    'skills': skills,
    'bio': bio ?? '',
    'fcmToken': fcmToken,
    'notificationPreferences': notificationPreferences,
    'createdAt': createdAt != null
        ? Timestamp.fromDate(createdAt!)
        : FieldValue.serverTimestamp(),
    'lastLoginAt': lastLoginAt != null
        ? Timestamp.fromDate(lastLoginAt!)
        : null,
  };
}

class Campus {
  Campus({
    required this.id,
    required this.name,
    this.subName,
    this.location,
    this.isActive = true,
  });

  final String id;
  final String name;
  final String? subName;
  final String? location;
  final bool isActive;

  String get displayName {
    if (subName != null && subName!.isNotEmpty) return '$name ($subName)';
    return name;
  }

  factory Campus.fromSnapshot(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    final data = snapshot.data() ?? <String, dynamic>{};
    return Campus(
      id: snapshot.id,
      name: (data['name'] ?? '').toString(),
      subName: data['subName']?.toString(),
      location: data['location']?.toString(),
      isActive: data['isActive'] is bool ? data['isActive'] as bool : true,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'name': name,
    'subName': subName,
    'location': location,
    'isActive': isActive,
  };
}

class TaskAttachment {
  TaskAttachment({
    required this.url,
    required this.fileName,
    required this.fileSize,
    this.uploadedAt,
    this.uploadedBy,
  });

  final String url;
  final String fileName;
  final int fileSize;
  final DateTime? uploadedAt;
  final String? uploadedBy;

  factory TaskAttachment.fromMap(Map<String, dynamic> data) => TaskAttachment(
    url: (data['url'] ?? '').toString(),
    fileName: (data['fileName'] ?? '').toString(),
    fileSize: data['fileSize'] is num ? (data['fileSize'] as num).toInt() : 0,
    uploadedAt: parseDate(data['uploadedAt']),
    uploadedBy: data['uploadedBy']?.toString(),
  );

  Map<String, dynamic> toMap() => <String, dynamic>{
    'url': url,
    'fileName': fileName,
    'fileSize': fileSize,
    'uploadedAt': uploadedAt != null ? Timestamp.fromDate(uploadedAt!) : null,
    'uploadedBy': uploadedBy,
  };
}

class TaskItem {
  TaskItem({
    required this.id,
    required this.title,
    required this.description,
    required this.campusId,
    this.campusName,
    required this.assignedTo,
    this.assignedToName,
    this.createdBy = '',
    this.createdByName,
    this.assignedBy = '',
    this.assignedByName,
    required this.priority,
    required this.category,
    required this.status,
    required this.dueDate,
    required this.createdAt,
    required this.updatedAt,
    this.blockedReason = '',
    this.progressPercent = 0,
    this.estimatedHours,
    this.attachments = const <TaskAttachment>[],
    this.tags = const <String>[],
    required this.slaDeadline,
    this.slaBreach = false,
    this.slaHours,
    this.startedAt,
    this.firstUpdateAt,
    this.completedAt,
    this.completionNotes = '',
    this.reopened = false,
    this.reopenCount = 0,
    this.projectId = '',
  });

  final String id;
  final String title;
  final String description;
  final String campusId;
  final String? campusName;
  final String assignedTo;
  final String? assignedToName;
  final String createdBy;
  final String? createdByName;
  final String assignedBy;
  final String? assignedByName;
  final String priority;
  final String category;
  final String status;
  final DateTime dueDate;
  final DateTime createdAt;
  final DateTime updatedAt;
  final String blockedReason;
  final int progressPercent;
  final double? estimatedHours;
  final List<TaskAttachment> attachments;
  final List<String> tags;
  final DateTime slaDeadline;
  final bool slaBreach;
  final int? slaHours;
  final DateTime? startedAt;
  final DateTime? firstUpdateAt;
  final DateTime? completedAt;
  final String completionNotes;
  final bool reopened;
  final int reopenCount;
  final String projectId;

  Color get priorityColor {
    switch (normalizePriority(priority)) {
      case 'critical':
        return const Color(0xFFD32F2F);
      case 'high':
        return const Color(0xFFF57C00);
      case 'medium':
        return const Color(0xFF1976D2);
      default:
        return const Color(0xFF757575);
    }
  }

  Color get statusColor {
    switch (normalizeStatus(status)) {
      case 'pending':
        return const Color(0xFFF9A825);
      case 'in_progress':
        return const Color(0xFF1565C0);
      case 'completed':
        return const Color(0xFF2E7D32);
      case 'blocked':
        return const Color(0xFFC62828);
      default:
        return const Color(0xFF757575);
    }
  }

  bool get isCompleted => normalizeStatus(status) == 'completed';

  bool get isOverdue => !isCompleted && dueDate.isBefore(DateTime.now());

  bool get isDueSoon {
    if (isCompleted) return false;
    final now = DateTime.now();
    return dueDate.isAfter(now) &&
        dueDate.isBefore(now.add(const Duration(hours: 24)));
  }

  bool get isSlaBreached {
    if (isCompleted) {
      if (completedAt == null) return false;
      return completedAt!.isAfter(slaDeadline);
    }
    return DateTime.now().isAfter(slaDeadline);
  }

  String get slaChipLabel {
    final target = isCompleted ? (completedAt ?? updatedAt) : DateTime.now();
    final remaining = slaDeadline.difference(target);
    if (remaining.isNegative) {
      final overdue = remaining.abs();
      if (overdue.inHours >= 1) return 'BREACHED ${overdue.inHours}h ago';
      return 'BREACHED ${overdue.inMinutes}m ago';
    }
    if (remaining.inDays >= 1)
      return '${remaining.inDays}d ${remaining.inHours % 24}h left';
    if (remaining.inHours >= 1)
      return '${remaining.inHours}h ${remaining.inMinutes % 60}m left';
    return '${remaining.inMinutes}m left';
  }

  factory TaskItem.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data() ?? <String, dynamic>{};
    final createdAt = parseDate(data['createdAt']) ?? DateTime.now();
    final dueDate =
        parseDate(data['dueDate']) ??
        DateTime.now().add(const Duration(days: 1));
    final slaHoursVal = data['slaHours'] is num
        ? (data['slaHours'] as num).toInt()
        : (data['slaDurationHours'] is num
              ? (data['slaDurationHours'] as num).toInt()
              : 24);
    final slaDeadline = parseDate(data['slaDeadline']) ?? dueDate;
    return TaskItem(
      id: snapshot.id,
      title: (data['title'] ?? '').toString(),
      description: (data['description'] ?? '').toString(),
      campusId: (data['campusId'] ?? data['campus'] ?? '').toString(),
      campusName: (data['campusName'] ?? data['campus'])?.toString(),
      assignedTo:
          (data['assignedTo'] ?? data['assignedToId'] ?? data['userId'] ?? '')
              .toString(),
      assignedToName: (data['assignedToName'] ?? data['assigneeName'])
          ?.toString(),
      createdBy:
          (data['createdBy'] ?? data['createdById'] ?? data['assignedBy'] ?? '')
              .toString(),
      createdByName: (data['createdByName'] ?? data['assignedByName'])
          ?.toString(),
      assignedBy: (data['assignedBy'] ?? data['createdBy'] ?? '').toString(),
      assignedByName: (data['assignedByName'] ?? data['createdByName'])
          ?.toString(),
      priority: normalizePriority(data['priority']?.toString()),
      category: (data['category'] ?? data['categoryName'] ?? 'Other')
          .toString(),
      status: normalizeStatus(data['status']?.toString()),
      dueDate: dueDate,
      createdAt: createdAt,
      updatedAt: parseDate(data['updatedAt']) ?? createdAt,
      blockedReason: (data['blockedReason'] ?? '').toString(),
      progressPercent: data['progressPercent'] is num
          ? (data['progressPercent'] as num).toInt()
          : 0,
      estimatedHours: data['estimatedHours'] is num
          ? (data['estimatedHours'] as num).toDouble()
          : null,
      attachments: (data['attachments'] is List)
          ? (data['attachments'] as List)
                .whereType<Map>()
                .map(
                  (e) => TaskAttachment.fromMap(Map<String, dynamic>.from(e)),
                )
                .toList()
          : <TaskAttachment>[],
      tags: (data['tags'] is List)
          ? (data['tags'] as List).map((e) => e.toString()).toList()
          : <String>[],
      slaDeadline: slaDeadline,
      slaBreach: data['slaBreach'] is bool ? data['slaBreach'] as bool : false,
      slaHours: slaHoursVal,
      startedAt: parseDate(data['startedAt']),
      firstUpdateAt: parseDate(data['firstUpdateAt']),
      completedAt: parseDate(
        data['completedAt'] ??
            data['completed_at'] ??
            data['completionDate'] ??
            data['finishedAt'] ??
            data['closedAt'] ??
            data['resolvedAt'] ??
            data['doneAt'],
      ),
      completionNotes: (data['completionNotes'] ?? data['notes'] ?? '')
          .toString(),
      reopened: data['reopened'] == true,
      reopenCount: data['reopenCount'] is num
          ? (data['reopenCount'] as num).toInt()
          : 0,
      projectId: (data['projectId'] ?? '').toString(),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'title': title,
    'description': description,
    'campusId': campusId,
    'campusName': campusName ?? '',
    'assignedTo': assignedTo,
    'assignedToName': assignedToName ?? '',
    'createdBy': createdBy,
    'createdByName': createdByName ?? '',
    'assignedBy': assignedBy.isNotEmpty ? assignedBy : createdBy,
    'assignedByName': assignedByName ?? createdByName ?? '',
    'priority': normalizePriority(priority),
    'category': category,
    'status': normalizeStatus(status),
    'dueDate': Timestamp.fromDate(dueDate),
    'createdAt': Timestamp.fromDate(createdAt),
    'updatedAt': Timestamp.fromDate(updatedAt),
    'blockedReason': blockedReason,
    'progressPercent': progressPercent,
    'estimatedHours': estimatedHours,
    'attachments': attachments.map((e) => e.toMap()).toList(),
    'tags': tags,
    'slaDeadline': Timestamp.fromDate(slaDeadline),
    'slaBreach': slaBreach,
    'slaHours': slaHours ?? 24,
    'slaDurationHours': slaHours ?? 24,
    'startedAt': startedAt != null ? Timestamp.fromDate(startedAt!) : null,
    'firstUpdateAt': firstUpdateAt != null
        ? Timestamp.fromDate(firstUpdateAt!)
        : null,
    'completedAt': completedAt != null
        ? Timestamp.fromDate(completedAt!)
        : null,
    'completionNotes': completionNotes,
    'reopened': reopened,
    'reopenCount': reopenCount,
    'projectId': projectId,
  };
}

class ProjectItem {
  ProjectItem({
    required this.id,
    required this.name,
    required this.description,
    required this.campusId,
    required this.ownerId,
    required this.status,
    required this.startDate,
    required this.endDate,
  });

  final String id;
  final String name;
  final String description;
  final String campusId;
  final String ownerId;
  final String status;
  final DateTime startDate;
  final DateTime endDate;

  factory ProjectItem.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data() ?? <String, dynamic>{};
    return ProjectItem(
      id: snapshot.id,
      name: (data['name'] ?? '').toString(),
      description: (data['description'] ?? '').toString(),
      campusId: (data['campusId'] ?? '').toString(),
      ownerId: (data['ownerId'] ?? '').toString(),
      status: (data['status'] ?? 'Active').toString(),
      startDate: parseDate(data['startDate']) ?? DateTime.now(),
      endDate: parseDate(data['endDate']) ?? DateTime.now(),
    );
  }
}

class DailyReport {
  DailyReport({
    required this.id,
    required this.userId,
    required this.userDisplayName,
    required this.userRole,
    required this.campusId,
    this.campusName,
    required this.date,
    required this.submittedAt,
    this.status = 'submitted',
    this.approvedBy,
    this.approvedAt,
    this.rejectionReason,
    this.revisionCount = 0,
    required this.workDone,
    this.extraWork = '',
    this.issues = '',
    this.partsUsed = '',
    this.planForTomorrow = '',
    this.notes = '',
    required this.hoursWorked,
    this.attachments = const <TaskAttachment>[],
    this.completedTaskIds = const <String>[],
  });

  final String id;
  final String userId;
  final String userDisplayName;
  final String userRole;
  final String campusId;
  final String? campusName;
  final DateTime date;
  final DateTime submittedAt;
  final String status;
  final String? approvedBy;
  final DateTime? approvedAt;
  final String? rejectionReason;
  final int revisionCount;
  final String workDone;
  final String extraWork;
  final String issues;
  final String partsUsed;
  final String planForTomorrow;
  final String notes;
  final double hoursWorked;
  final List<TaskAttachment> attachments;
  final List<String> completedTaskIds;

  Color get statusColor {
    switch (status.toLowerCase()) {
      case 'approved':
        return const Color(0xFF2E7D32);
      case 'rejected':
        return const Color(0xFFD32F2F);
      case 'needs_revision':
      case 'needsrevision':
        return const Color(0xFFF57C00);
      default:
        return const Color(0xFF757575);
    }
  }

  String get statusBadgeText {
    switch (status.toLowerCase()) {
      case 'approved':
        return 'Approved';
      case 'rejected':
        return 'Rejected';
      case 'needs_revision':
      case 'needsrevision':
        return 'Needs Revision';
      default:
        return 'Submitted';
    }
  }

  factory DailyReport.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data() ?? <String, dynamic>{};
    final rawDate =
        parseDate(data['reportDate']) ??
        parseDate(data['date']) ??
        parseDate(data['createdAt']) ??
        DateTime.now();
    return DailyReport(
      id: snapshot.id,
      userId: (data['userId'] ?? data['ownerId'] ?? data['createdBy'] ?? '')
          .toString(),
      userDisplayName:
          (data['userDisplayName'] ??
                  data['userName'] ??
                  data['createdByName'] ??
                  '')
              .toString(),
      userRole: (data['userRole'] ?? 'user').toString(),
      campusId: (data['campusId'] ?? data['campus'] ?? '').toString(),
      campusName: (data['campusName'] ?? data['campus'])?.toString(),
      date: rawDate,
      submittedAt:
          parseDate(data['submittedAt'] ?? data['createdAt']) ?? rawDate,
      status: (data['status'] ?? 'submitted').toString().toLowerCase(),
      approvedBy: data['approvedBy']?.toString(),
      approvedAt: parseDate(data['approvedAt']),
      rejectionReason: data['rejectionReason']?.toString(),
      revisionCount: data['revisionCount'] is num
          ? (data['revisionCount'] as num).toInt()
          : 0,
      workDone:
          (data['completedWork'] ?? data['workDone'] ?? data['extraWork'] ?? '')
              .toString(),
      extraWork: (data['extraWork'] ?? '').toString(),
      issues: (data['issues'] ?? data['issuesEncountered'] ?? '').toString(),
      partsUsed: (data['partsUsed'] ?? '').toString(),
      planForTomorrow: (data['planForTomorrow'] ?? '').toString(),
      notes: (data['generalNotes'] ?? data['notes'] ?? '').toString(),
      hoursWorked: data['hoursWorked'] is num
          ? (data['hoursWorked'] as num).toDouble()
          : (data['hours'] is num ? (data['hours'] as num).toDouble() : 0),
      attachments: (data['attachments'] is List)
          ? (data['attachments'] as List)
                .whereType<Map>()
                .map(
                  (e) => TaskAttachment.fromMap(Map<String, dynamic>.from(e)),
                )
                .toList()
          : <TaskAttachment>[],
      completedTaskIds: (data['completedTaskIds'] is List)
          ? (data['completedTaskIds'] as List).map((e) => e.toString()).toList()
          : <String>[],
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'userId': userId,
    'userDisplayName': userDisplayName,
    'userName': userDisplayName,
    'userRole': userRole,
    'campusId': campusId,
    'campusName': campusName ?? '',
    'campus': campusName ?? '',
    'reportDate': Timestamp.fromDate(date),
    'date': Timestamp.fromDate(date),
    'submittedAt': Timestamp.fromDate(submittedAt),
    'createdAt': FieldValue.serverTimestamp(),
    'status': status,
    'approvedBy': approvedBy,
    'approvedAt': approvedAt != null ? Timestamp.fromDate(approvedAt!) : null,
    'rejectionReason': rejectionReason,
    'revisionCount': revisionCount,
    'completedWork': workDone,
    'workDone': workDone,
    'extraWork': extraWork,
    'issues': issues,
    'issuesEncountered': issues,
    'partsUsed': partsUsed,
    'planForTomorrow': planForTomorrow,
    'generalNotes': notes,
    'notes': notes,
    'hoursWorked': hoursWorked,
    'hours': hoursWorked,
    'attachments': attachments.map((e) => e.toMap()).toList(),
    'completedTaskIds': completedTaskIds,
  };
}

class TaskComment {
  TaskComment({
    required this.id,
    required this.taskId,
    required this.authorId,
    required this.authorName,
    this.authorAvatar,
    required this.authorRole,
    required this.text,
    required this.createdAt,
    this.editedAt,
    this.isDeleted = false,
  });

  final String id;
  final String taskId;
  final String authorId;
  final String authorName;
  final String? authorAvatar;
  final String authorRole;
  final String text;
  final DateTime createdAt;
  final DateTime? editedAt;
  final bool isDeleted;

  factory TaskComment.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data() ?? <String, dynamic>{};
    return TaskComment(
      id: snapshot.id,
      taskId: (data['taskId'] ?? '').toString(),
      authorId: (data['authorId'] ?? data['userId'] ?? '').toString(),
      authorName: (data['authorName'] ?? data['userName'] ?? '').toString(),
      authorAvatar: data['authorAvatar']?.toString(),
      authorRole: (data['authorRole'] ?? 'user').toString(),
      text: (data['text'] ?? '').toString(),
      createdAt: parseDate(data['createdAt']) ?? DateTime.now(),
      editedAt: parseDate(data['editedAt']),
      isDeleted: data['isDeleted'] == true,
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'taskId': taskId,
    'authorId': authorId,
    'userId': authorId,
    'authorName': authorName,
    'userName': authorName,
    'authorAvatar': authorAvatar,
    'authorRole': authorRole,
    'text': text,
    'createdAt': FieldValue.serverTimestamp(),
    'editedAt': editedAt != null ? Timestamp.fromDate(editedAt!) : null,
    'isDeleted': isDeleted,
  };
}

class ReportMessage {
  ReportMessage({
    required this.id,
    required this.reportId,
    required this.authorId,
    required this.authorName,
    required this.authorRole,
    required this.type,
    required this.text,
    required this.createdAt,
  });

  final String id;
  final String reportId;
  final String authorId;
  final String authorName;
  final String authorRole;
  final String type;
  final String text;
  final DateTime createdAt;

  factory ReportMessage.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data() ?? <String, dynamic>{};
    return ReportMessage(
      id: snapshot.id,
      reportId:
          snapshot.reference.parent.parent?.id ??
          (data['reportId'] ?? '').toString(),
      authorId: (data['authorId'] ?? data['userId'] ?? '').toString(),
      authorName: (data['authorName'] ?? data['userName'] ?? '').toString(),
      authorRole: (data['authorRole'] ?? 'user').toString(),
      type: (data['type'] ?? 'comment').toString(),
      text: (data['text'] ?? '').toString(),
      createdAt: parseDate(data['createdAt']) ?? DateTime.now(),
    );
  }

  Map<String, dynamic> toMap() => <String, dynamic>{
    'authorId': authorId,
    'authorName': authorName,
    'authorRole': authorRole,
    'type': type,
    'text': text,
    'createdAt': FieldValue.serverTimestamp(),
  };
}

class NotificationItem {
  NotificationItem({
    required this.id,
    required this.title,
    required this.body,
    required this.type,
    this.referenceId = '',
    this.referenceType = '',
    required this.isRead,
    required this.createdAt,
  });

  final String id;
  final String title;
  final String body;
  final String type;
  final String referenceId;
  final String referenceType;
  final bool isRead;
  final DateTime createdAt;

  factory NotificationItem.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data() ?? <String, dynamic>{};
    return NotificationItem(
      id: snapshot.id,
      title: (data['title'] ?? '').toString(),
      body: (data['body'] ?? '').toString(),
      type: (data['type'] ?? 'general').toString(),
      referenceId: (data['referenceId'] ?? '').toString(),
      referenceType: (data['referenceType'] ?? '').toString(),
      isRead: data['isRead'] == true || data['read'] == true,
      createdAt: parseDate(data['createdAt']) ?? DateTime.now(),
    );
  }
}

class AuditLog {
  AuditLog({
    required this.id,
    required this.timestamp,
    required this.actorId,
    required this.actorName,
    this.actorEmail = '',
    required this.actorRole,
    required this.action,
    required this.targetType,
    required this.targetId,
    this.targetName = '',
    this.description = '',
    this.details = const <String, dynamic>{},
  });

  final String id;
  final DateTime timestamp;
  final String actorId;
  final String actorName;
  final String actorEmail;
  final String actorRole;
  final String action;
  final String targetType;
  final String targetId;
  final String targetName;
  final String description;
  final Map<String, dynamic> details;

  factory AuditLog.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data() ?? <String, dynamic>{};
    final rawTs = data['createdAt'] ?? data['timestamp'] ?? data['time'];
    return AuditLog(
      id: snapshot.id,
      timestamp: parseDate(rawTs) ?? DateTime.now(),
      actorId: (data['actorId'] ?? data['userId'] ?? '').toString(),
      actorName:
          (data['actorName'] ??
                  data['userName'] ??
                  data['actorEmail'] ??
                  'System')
              .toString(),
      actorEmail: (data['actorEmail'] ?? data['userEmail'] ?? '').toString(),
      actorRole: (data['actorRole'] ?? 'user').toString(),
      action: (data['action'] ?? data['type'] ?? 'activity')
          .toString()
          .toLowerCase(),
      targetType:
          (data['resource'] ??
                  data['targetType'] ??
                  data['collection'] ??
                  'system')
              .toString()
              .toLowerCase(),
      targetId: (data['resourceId'] ?? data['targetId'] ?? data['docId'] ?? '')
          .toString(),
      targetName: (data['targetName'] ?? data['target'] ?? '').toString(),
      description: (data['description'] ?? data['message'] ?? '').toString(),
      details: data['details'] is Map
          ? Map<String, dynamic>.from(data['details'] as Map)
          : <String, dynamic>{},
    );
  }
}

class TaskTemplate {
  TaskTemplate({
    required this.id,
    required this.title,
    required this.description,
    required this.campusId,
    required this.assignedTo,
    required this.priority,
    required this.category,
    required this.frequency,
    required this.interval,
    required this.startDate,
    this.endDate,
    this.weekdays = const <int>[],
    this.slaHours = 24,
    this.active = true,
    this.createdBy = '',
    this.createdAt,
    this.lastGeneratedAt,
  });

  final String id;
  final String title;
  final String description;
  final String campusId;
  final String assignedTo;
  final String priority;
  final String category;
  final String frequency;
  final int interval;
  final DateTime startDate;
  final DateTime? endDate;
  final List<int> weekdays;
  final int slaHours;
  final bool active;
  final String createdBy;
  final DateTime? createdAt;
  final DateTime? lastGeneratedAt;

  factory TaskTemplate.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data() ?? <String, dynamic>{};
    return TaskTemplate(
      id: snapshot.id,
      title: (data['title'] ?? '').toString(),
      description: (data['description'] ?? '').toString(),
      campusId: (data['campusId'] ?? '').toString(),
      assignedTo: (data['assignedTo'] ?? '').toString(),
      priority: normalizePriority(data['priority']?.toString()),
      category: (data['category'] ?? 'Other').toString(),
      frequency: (data['frequency'] ?? 'daily').toString().toLowerCase(),
      interval: data['interval'] is num ? (data['interval'] as num).toInt() : 1,
      startDate: parseDate(data['startDate']) ?? DateTime.now(),
      endDate: parseDate(data['endDate']),
      weekdays: (data['weekdays'] is List)
          ? (data['weekdays'] as List)
                .map((e) => e is num ? e.toInt() : 1)
                .toList()
          : <int>[],
      slaHours: data['slaHours'] is num
          ? (data['slaHours'] as num).toInt()
          : 24,
      active: data['active'] is bool ? data['active'] as bool : true,
      createdBy: (data['createdBy'] ?? '').toString(),
      createdAt: parseDate(data['createdAt']),
      lastGeneratedAt: parseDate(data['lastGeneratedAt']),
    );
  }
}

class ManagementReportDoc {
  ManagementReportDoc({
    required this.id,
    required this.title,
    required this.periodType,
    this.startStr = '',
    this.endStr = '',
    this.startDate,
    this.endDate,
    this.department = 'all',
    this.campus = 'all',
    this.status = 'draft',
    this.generatedBy = '',
    this.generatedByEmail = '',
    this.generatedByName = '',
    this.createdAt,
    this.summary = const <String, dynamic>{},
    this.narrative,
    this.approvedBy = '',
    this.approvedAt,
  });

  final String id;
  final String title;
  final String periodType;
  final String startStr;
  final String endStr;
  final DateTime? startDate;
  final DateTime? endDate;
  final String department;
  final String campus;
  final String status;
  final String generatedBy;
  final String generatedByEmail;
  final String generatedByName;
  final DateTime? createdAt;
  final Map<String, dynamic> summary;
  final Map<String, dynamic>? narrative;
  final String approvedBy;
  final DateTime? approvedAt;

  bool get isApproved => status == 'approved';

  factory ManagementReportDoc.fromSnapshot(
    DocumentSnapshot<Map<String, dynamic>> snapshot,
  ) {
    final data = snapshot.data() ?? <String, dynamic>{};
    return ManagementReportDoc(
      id: snapshot.id,
      title: (data['title'] ?? '').toString(),
      periodType: (data['periodType'] ?? 'custom').toString(),
      startStr: (data['startStr'] ?? '').toString(),
      endStr: (data['endStr'] ?? '').toString(),
      startDate: parseDate(data['startDate']),
      endDate: parseDate(data['endDate']),
      department: (data['department'] ?? 'all').toString(),
      campus: (data['campus'] ?? 'all').toString(),
      status: (data['status'] ?? 'draft').toString(),
      generatedBy: (data['generatedBy'] ?? '').toString(),
      generatedByEmail: (data['generatedByEmail'] ?? '').toString(),
      generatedByName: (data['generatedByName'] ?? '').toString(),
      createdAt: parseDate(data['createdAt'] ?? data['generatedAt']),
      summary: data['summary'] is Map
          ? Map<String, dynamic>.from(data['summary'] as Map)
          : <String, dynamic>{},
      narrative: data['narrative'] is Map
          ? Map<String, dynamic>.from(data['narrative'] as Map)
          : null,
      approvedBy: (data['approvedBy'] ?? '').toString(),
      approvedAt: parseDate(data['approvedAt']),
    );
  }
}

class AppSettings {
  AppSettings({
    required this.campuses,
    required this.taskCategories,
    required this.reportReminderTime,
    required this.sessionTimeoutMinutes,
    required this.maxLoginAttempts,
    required this.lockoutDurationMinutes,
    this.reportRetentionDays,
  });

  final List<Campus> campuses;
  final List<String> taskCategories;
  final String reportReminderTime;
  final int sessionTimeoutMinutes;
  final int maxLoginAttempts;
  final int lockoutDurationMinutes;
  final int? reportRetentionDays;
}

class SlaSettingsModel {
  SlaSettingsModel({
    required this.urgentHours,
    required this.highHours,
    required this.mediumHours,
    required this.lowHours,
    this.pauseOnBlocked = false,
  });

  final int urgentHours;
  final int highHours;
  final int mediumHours;
  final int lowHours;
  final bool pauseOnBlocked;

  factory SlaSettingsModel.fromMap(
    Map<String, dynamic> data,
  ) => SlaSettingsModel(
    urgentHours: data['urgent'] is num ? (data['urgent'] as num).toInt() : 4,
    highHours: data['high'] is num ? (data['high'] as num).toInt() : 8,
    mediumHours: data['medium'] is num ? (data['medium'] as num).toInt() : 24,
    lowHours: data['low'] is num ? (data['low'] as num).toInt() : 72,
    pauseOnBlocked: data['pauseOnBlocked'] == true,
  );
}
