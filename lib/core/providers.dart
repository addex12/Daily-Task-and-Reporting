import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'models.dart';

final authProvider = StreamProvider<User?>((ref) {
  return FirebaseAuth.instance.authStateChanges();
});

final appUserProvider = StreamProvider<AppUser?>((ref) {
  final auth = ref.watch(authProvider).value;
  if (auth == null) return Stream<AppUser?>.value(null);
  return FirebaseFirestore.instance
      .collection('users')
      .doc(auth.uid)
      .snapshots()
      .map((snapshot) => snapshot.exists ? AppUser.fromSnapshot(snapshot) : null);
});

final campusesProvider = StreamProvider<List<Campus>>((ref) {
  return FirebaseFirestore.instance.collection('campuses').snapshots().map((s) {
    final list = s.docs.map(Campus.fromSnapshot).toList();
    list.sort((a, b) => a.name.compareTo(b.name));
    return list;
  });
});

final usersProvider = StreamProvider<List<AppUser>>((ref) {
  return FirebaseFirestore.instance.collection('users').snapshots().map((s) {
    final list = s.docs.map(AppUser.fromSnapshot).toList();
    list.sort((a, b) => a.displayName.compareTo(b.displayName));
    return list;
  });
});

final tasksProvider = StreamProvider<List<TaskItem>>((ref) {
  final user = ref.watch(appUserProvider).value;
  if (user == null) return const Stream.empty();
  return FirebaseFirestore.instance.collection('tasks').snapshots().map((s) {
    final all = s.docs.map(TaskItem.fromSnapshot).toList();
    final visible = user.role.isAdmin
        ? all
        : all.where((t) => t.assignedTo == user.id || t.createdBy == user.id || t.campusId == user.campusId).toList();
    visible.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    return visible;
  });
});

final projectsProvider = StreamProvider<List<ProjectItem>>((ref) {
  final user = ref.watch(appUserProvider).value;
  if (user == null) return const Stream.empty();
  return FirebaseFirestore.instance.collection('projects').snapshots().map((s) {
    final all = s.docs.map(ProjectItem.fromSnapshot).toList();
    final filtered = user.role.isAdmin ? all : all.where((p) => p.ownerId == user.id).toList();
    filtered.sort((a, b) => a.endDate.compareTo(b.endDate));
    return filtered;
  });
});

final reportsProvider = StreamProvider<List<DailyReport>>((ref) {
  final user = ref.watch(appUserProvider).value;
  if (user == null) return const Stream.empty();
  return FirebaseFirestore.instance.collection('reports').snapshots().map((s) {
    final all = s.docs.map(DailyReport.fromSnapshot).toList();
    final filtered = user.role.isAdmin ? all : all.where((r) => r.userId == user.id).toList();
    filtered.sort((a, b) => b.date.compareTo(a.date));
    return filtered;
  });
});

final auditLogsProvider = StreamProvider<List<AuditLog>>((ref) {
  return FirebaseFirestore.instance.collection('audit_logs').snapshots().map((s) {
    final list = s.docs.map(AuditLog.fromSnapshot).toList();
    list.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return list;
  });
});

final managementReportsProvider = StreamProvider<List<ManagementReportDoc>>((ref) {
  return FirebaseFirestore.instance.collection('management_reports').snapshots().map((s) {
    final list = s.docs.map(ManagementReportDoc.fromSnapshot).toList();
    list.sort((a, b) => (b.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0))
        .compareTo(a.createdAt ?? DateTime.fromMillisecondsSinceEpoch(0)));
    return list;
  });
});

final taskTemplatesProvider = StreamProvider<List<TaskTemplate>>((ref) {
  return FirebaseFirestore.instance.collection('task_templates').snapshots().map((s) {
    return s.docs.map(TaskTemplate.fromSnapshot).toList();
  });
});

final notificationsProvider = StreamProvider<List<NotificationItem>>((ref) {
  final user = ref.watch(appUserProvider).value;
  if (user == null) return const Stream.empty();
  return FirebaseFirestore.instance.collection('notifications').snapshots().map((s) {
    final filtered = s.docs.where((d) {
      final data = d.data();
      final uid = (data['userId'] ?? '').toString();
      return uid == user.id || user.role.isAdmin;
    }).map(NotificationItem.fromSnapshot).toList();
    filtered.sort((a, b) => b.createdAt.compareTo(a.createdAt));
    return filtered;
  });
});

FirebaseOptions webFirebaseOptions() {
  return const FirebaseOptions(
    apiKey: String.fromEnvironment('FIREBASE_API_KEY'),
    authDomain: String.fromEnvironment('FIREBASE_AUTH_DOMAIN'),
    projectId: String.fromEnvironment('FIREBASE_PROJECT_ID'),
    storageBucket: String.fromEnvironment('FIREBASE_STORAGE_BUCKET'),
    messagingSenderId: String.fromEnvironment('FIREBASE_MESSAGING_SENDER_ID'),
    appId: String.fromEnvironment('FIREBASE_APP_ID'),
  );
}
