import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';


enum UserRoles {
  technician,
  campusLead,
  admin,
  itSupportIntern,
  all,
}

/// About / Developer & System Info Screen.
///
/// Displays app overview, supported roles, developer credentials, and system
/// architecture notes.
class AboutScreen extends ConsumerWidget {
  const AboutScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(title: const Text('About & System Info')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  Icon(
                    Icons.engineering,
                    size: 56,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'IT Daily Tasks',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Version 1.0.0 • Multi-Campus IT Operations',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                  child: Text(
                    'Supported Roles',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                for (final role in UserRoles.values)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.verified_user_outlined),
                    title: Text(role.toString().split('.').last),
                    subtitle: Text(_roleDescription(role)),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          const Card(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ListTile(
                  leading: Icon(Icons.person_outline),
                  title: Text('Developer'),
                  subtitle: Text('Adugna Gizaw'),
                ),
                ListTile(
                  leading: Icon(Icons.email_outlined),
                  title: Text('Email'),
                  subtitle: Text('gizawadugna@gmail.com'),
                ),
                ListTile(
                  leading: Icon(Icons.phone_outlined),
                  title: Text('Phone'),
                  subtitle: Text('+251911144168'),
                ),
                ListTile(
                  leading: Icon(Icons.cloud_done_outlined),
                  title: Text('Backend & Sync'),
                  subtitle: Text(
                    'Firebase Authentication & Cloud Firestore (offline persistence enabled)',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _roleDescription(UserRoles role) {
    return switch (role) {
      UserRoles.admin =>
        'Full access to users, campuses, projects, tasks, reports & analytics',
      UserRoles.campusLead =>
        'Campus coordination, task management, reports & analytics',
      UserRoles.technician =>
        'Task execution & CRUD, daily reports, profile & analytics',
      UserRoles.itSupportIntern =>
        'IT Support Intern: task CRUD, daily reports, profile & analytics',
      _ =>
        UserRoles.admin.toString().split('.').last, // fallback, shouldn't happen
    };
  }
}
