import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';

import '../core/audit_service.dart';
import '../core/providers.dart';
import 'analysis/analysis_screen.dart';
import 'audit/audit_logs_screen.dart';
import 'management_reports/management_reports_screen.dart';
import 'notifications/notifications_screen.dart';
import 'performance/performance_screen.dart';
import 'profile/profile_screen.dart';
import 'recurring/recurring_tasks_screen.dart';
import 'reports/reports_screen.dart';
import 'tasks/tasks_screen.dart';
import 'users/users_screen.dart';

class AppShell extends ConsumerStatefulWidget {
  const AppShell({super.key, required this.onThemeModeChanged});
  final ValueChanged<ThemeMode> onThemeModeChanged;

  @override
  ConsumerState<AppShell> createState() => _AppShellState();
}

class _AppShellState extends ConsumerState<AppShell> {
  int _index = 0;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _updateSub;
  int? _lastNotifiedBuild;
  final FlutterLocalNotificationsPlugin _notifications =
      FlutterLocalNotificationsPlugin();

  @override
  void initState() {
    super.initState();
    _initAutoUpdateListener();
  }

  Future<void> _initAutoUpdateListener() async {
    if (!kIsWeb) {
      try {
        const androidInit = AndroidInitializationSettings('@mipmap/ic_launcher');
        await _notifications.initialize(
          settings: const InitializationSettings(android: androidInit),
        );
      } catch (_) {}
    }

    _updateSub = FirebaseFirestore.instance
        .collection('app_config')
        .doc('version')
        .snapshots()
        .listen((doc) {
      if (!doc.exists || !mounted) return;
      final data = doc.data() ?? <String, dynamic>{};
      final latestBuild = (data['latestBuild'] as num?)?.toInt() ?? 0;
      final latestVersion = (data['latestVersion'] ?? '').toString();
      final notes = (data['releaseNotes'] ?? '').toString();
      final downloadUrl = (data['downloadUrl'] ?? '').toString();
      final force = data['forceUpdate'] == true;

      if (latestBuild > kCurrentAppBuild && _lastNotifiedBuild != latestBuild) {
        _lastNotifiedBuild = latestBuild;
        _showLocalUpdateNotification(latestVersion, notes);
        _showInAppUpdateDialog(latestVersion, notes, downloadUrl, force);
      }
    });
  }

  Future<void> _showLocalUpdateNotification(String version, String notes) async {
    if (kIsWeb) return;
    try {
      const androidDetails = AndroidNotificationDetails(
        'app_updates',
        'App Updates',
        channelDescription: 'Notifications when a new app version is available',
        importance: Importance.high,
        priority: Priority.high,
      );
      await _notifications.show(
        id: 1001,
        title: 'IT Daily Tasks Update Available (v$version)',
        body: notes.isNotEmpty ? notes : 'A new version is ready to install.',
        notificationDetails: const NotificationDetails(android: androidDetails),
      );
    } catch (_) {}
  }

  void _showInAppUpdateDialog(
    String version,
    String notes,
    String downloadUrl,
    bool force,
  ) {
    if (!mounted) return;
    showDialog<void>(
      context: context,
      barrierDismissible: !force,
      builder: (ctx) => AlertDialog(
        title: Text('Update Available (v$version)'),
        content: Text(
          notes.isNotEmpty
              ? notes
              : 'A new version of IT Daily Tasks is available.',
        ),
        actions: [
          if (!force)
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Later'),
            ),
          if (downloadUrl.isNotEmpty)
            FilledButton(
              onPressed: () async {
                final uri = Uri.tryParse(downloadUrl);
                if (uri != null) {
                  await launchUrl(uri, mode: LaunchMode.externalApplication);
                }
                if (ctx.mounted && !force) Navigator.pop(ctx);
              },
              child: const Text('Download Update'),
            )
          else
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('OK'),
            ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _updateSub?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final userAsync = ref.watch(appUserProvider);
    return userAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (error, _) => Scaffold(
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Text('Could not load profile: $error'),
          ),
        ),
      ),
      data: (user) {
        if (user == null) {
          return Scaffold(
            body: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('No user profile found.'),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => AuditService.signOut(),
                    child: const Text('Sign out'),
                  ),
                ],
              ),
            ),
          );
        }

        final role = user.role;
        final isAdmin = role.isAdmin;

        final pages = <Widget>[
          const TasksScreen(),
          const ReportsScreen(),
          const PerformanceScreen(),
          const AnalysisScreen(),
          ProfileScreen(onThemeModeChanged: widget.onThemeModeChanged),
          const RecurringTasksScreen(),
          if (isAdmin) const UsersScreen(),
          if (isAdmin) const AuditLogsScreen(),
          if (isAdmin) const ManagementReportsScreen(),
        ];
        if (_index >= pages.length) _index = 0;

        final notifs = ref.watch(notificationsProvider).value ?? const [];
        final unreadCount = notifs.where((n) => !n.isRead).length;

        return Scaffold(
          appBar: AppBar(
            title: const Text('IT Task & Report System'),
            actions: [
              IconButton(
                tooltip: 'Notifications',
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute<void>(
                    builder: (_) => const NotificationsScreen(),
                  ),
                ),
                icon: Badge(
                  isLabelVisible: unreadCount > 0,
                  label: Text('$unreadCount'),
                  child: const Icon(Icons.notifications_outlined),
                ),
              ),
              IconButton(
                tooltip: 'Refresh',
                onPressed: () {
                  ref.invalidate(tasksProvider);
                  ref.invalidate(reportsProvider);
                  ref.invalidate(usersProvider);
                  ref.invalidate(campusesProvider);
                  ref.invalidate(auditLogsProvider);
                  ref.invalidate(managementReportsProvider);
                  ref.invalidate(taskTemplatesProvider);
                  ref.invalidate(notificationsProvider);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Refreshed')),
                  );
                },
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          drawer: Drawer(
            child: SafeArea(
              child: ListView(
                padding: const EdgeInsets.symmetric(vertical: 8),
                children: [
                  ListTile(
                    leading: CircleAvatar(child: Text(user.initials)),
                    title: Text(user.displayName),
                    subtitle: Text('${user.role.displayTitle} • ${user.campusId}'),
                  ),
                  const Divider(),
                  _drawerItem(0, Icons.task_outlined, 'Tasks'),
                  _drawerItem(5, Icons.repeat, 'Recurring Tasks'),
                  _drawerItem(1, Icons.description_outlined, 'Reports'),
                  _drawerItem(2, Icons.speed_outlined, 'Team Performance (KPI)'),
                  _drawerItem(3, Icons.analytics_outlined, 'Analysis & Admin'),
                  _drawerItem(4, Icons.person_outline, 'Profile'),
                  if (isAdmin) ...[
                    _drawerItem(6, Icons.people_outline, 'Users'),
                    _drawerItem(7, Icons.history, 'Audit logs'),
                    _drawerItem(8, Icons.assessment_outlined, 'Management reports'),
                  ],
                  const Divider(),
                  ListTile(
                    leading: const Icon(Icons.notifications_outlined),
                    title: Text(
                      unreadCount > 0
                          ? 'Notifications ($unreadCount)'
                          : 'Notifications',
                    ),
                    onTap: () {
                      Navigator.of(context).pop();
                      Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const NotificationsScreen(),
                        ),
                      );
                    },
                  ),
                  ListTile(
                    leading: const Icon(Icons.logout, color: Colors.red),
                    title: const Text('Sign out'),
                    onTap: () => AuditService.signOut(),
                  ),
                ],
              ),
            ),
          ),
          body: IndexedStack(index: _index, children: pages),
          bottomNavigationBar: _index >= 5 ? null : NavigationBar(
            selectedIndex: _index < 5 ? _index : 0,
            onDestinationSelected: (value) => setState(() => _index = value),
            destinations: const [
              NavigationDestination(
                icon: Icon(Icons.task_outlined),
                selectedIcon: Icon(Icons.task),
                label: 'Tasks',
              ),
              NavigationDestination(
                icon: Icon(Icons.description_outlined),
                selectedIcon: Icon(Icons.description),
                label: 'Reports',
              ),
              NavigationDestination(
                icon: Icon(Icons.speed_outlined),
                selectedIcon: Icon(Icons.speed),
                label: 'KPI',
              ),
              NavigationDestination(
                icon: Icon(Icons.analytics_outlined),
                selectedIcon: Icon(Icons.analytics),
                label: 'Analysis',
              ),
              NavigationDestination(
                icon: Icon(Icons.person_outline),
                selectedIcon: Icon(Icons.person),
                label: 'Profile',
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _drawerItem(int index, IconData icon, String label) {
    return ListTile(
      leading: Icon(icon),
      title: Text(label),
      selected: _index == index,
      onTap: () {
        setState(() => _index = index);
        Navigator.of(context).pop();
      },
    );
  }
}
