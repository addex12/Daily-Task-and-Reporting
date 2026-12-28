import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audit_service.dart';
import '../../core/providers.dart';
import '../about/about_screen.dart';
import '../analysis/analysis_screen.dart';
import '../users/users_screen.dart';

class ProfileScreen extends ConsumerWidget {
  const ProfileScreen({super.key, required this.onThemeModeChanged});
  final ValueChanged<ThemeMode> onThemeModeChanged;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final userAsync = ref.watch(appUserProvider);
    final tasks = ref.watch(tasksProvider).value ?? const [];
    final reports = ref.watch(reportsProvider).value ?? const [];
    final campuses = ref.watch(campusesProvider).value ?? const [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('My Profile'),
        actions: [
          if (userAsync.value != null)
            IconButton(
              tooltip: 'Edit profile',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => EditUserSheet(user: userAsync.value!),
              ),
            ),
        ],
      ),
      body: userAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('$error')),
        data: (user) {
          if (user == null) return const Center(child: Text('No profile'));
          final assigned = tasks.where((t) => t.assignedTo == user.id).length;
          final completed = tasks.where((t) => t.assignedTo == user.id && t.status == 'completed').length;
          final overdue = tasks.where((t) => t.assignedTo == user.id && t.isOverdue).length;
          final myReports = reports.where((r) => r.userId == user.id).length;
          final campusName = campuses.where((c) => c.id == user.campusId).map((c) => c.name).firstOrNull ?? user.campusId;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(
                    children: [
                      CircleAvatar(
                        radius: 36,
                        child: Text(user.initials, style: const TextStyle(fontSize: 24, fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(height: 10),
                      Text(user.displayName, style: Theme.of(context).textTheme.titleLarge),
                      Text(user.email, style: Theme.of(context).textTheme.bodySmall),
                      const SizedBox(height: 8),
                      Chip(label: Text(user.role.displayTitle)),
                      const SizedBox(height: 12),
                      FilledButton.tonalIcon(
                        onPressed: () => showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          builder: (_) => EditUserSheet(user: user),
                        ),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('Edit Full Profile'),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 10),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: 2.2,
                crossAxisSpacing: 8,
                mainAxisSpacing: 8,
                children: [
                  _stat('Assigned', '$assigned', Colors.blue),
                  _stat('Completed', '$completed', Colors.green),
                  _stat('Overdue', '$overdue', Colors.red),
                  _stat('Reports', '$myReports', Colors.purple),
                ],
              ),
              const SizedBox(height: 10),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.badge_outlined),
                      title: const Text('Role'),
                      subtitle: Text(user.role.displayTitle),
                    ),
                    ListTile(
                      leading: const Icon(Icons.location_on_outlined),
                      title: const Text('Campus'),
                      subtitle: Text(campusName),
                    ),
                    if (user.phone.isNotEmpty)
                      ListTile(
                        leading: const Icon(Icons.phone_outlined),
                        title: const Text('Phone'),
                        subtitle: Text(user.phone),
                      ),
                    if ((user.employeeId ?? '').isNotEmpty)
                      ListTile(
                        leading: const Icon(Icons.numbers),
                        title: const Text('Employee / Intern ID'),
                        subtitle: Text(user.employeeId!),
                      ),
                    if ((user.department ?? '').isNotEmpty)
                      ListTile(
                        leading: const Icon(Icons.apartment),
                        title: const Text('Department'),
                        subtitle: Text(user.department!),
                      ),
                    if ((user.jobTitle ?? '').isNotEmpty)
                      ListTile(
                        leading: const Icon(Icons.work_outline),
                        title: const Text('Job title'),
                        subtitle: Text(user.jobTitle!),
                      ),
                    if (user.skills.isNotEmpty)
                      ListTile(
                        leading: const Icon(Icons.build_outlined),
                        title: const Text('Skills'),
                        subtitle: Text(user.skills.join(', ')),
                      ),
                    if ((user.bio ?? '').isNotEmpty)
                      ListTile(
                        leading: const Icon(Icons.notes_outlined),
                        title: const Text('Bio'),
                        subtitle: Text(user.bio!),
                      ),
                    if (user.role.isAdmin)
                      ListTile(
                        leading: const Icon(Icons.system_update_outlined),
                        title: const Text('Publish app update notification'),
                        subtitle: const Text('Notify all users of a new APK'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          builder: (_) => const PublishUpdateSheet(),
                        ),
                      ),
                    ListTile(
                      leading: const Icon(Icons.info_outline),
                      title: const Text('About & System Info'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const AboutScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              Card(
                child: Column(
                  children: [
                    ListTile(
                      leading: const Icon(Icons.brightness_6_outlined),
                      title: const Text('Theme'),
                      trailing: DropdownButton<ThemeMode>(
                        value: ThemeMode.system,
                        underline: const SizedBox.shrink(),
                        items: const [
                          DropdownMenuItem(value: ThemeMode.system, child: Text('System')),
                          DropdownMenuItem(value: ThemeMode.light, child: Text('Light')),
                          DropdownMenuItem(value: ThemeMode.dark, child: Text('Dark')),
                        ],
                        onChanged: (mode) {
                          if (mode != null) onThemeModeChanged(mode);
                        },
                      ),
                    ),
                    ListTile(
                      leading: const Icon(Icons.lock_reset),
                      title: const Text('Account security'),
                      subtitle: const Text('Send a password-reset email'),
                      trailing: OutlinedButton(
                        onPressed: () async {
                          await FirebaseAuth.instance.sendPasswordResetEmail(email: user.email);
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Password reset email sent')));
                          }
                        },
                        child: const Text('Send reset'),
                      ),
                    ),
                    if (user.role.isAdmin)
                      ListTile(
                        leading: const Icon(Icons.system_update_outlined),
                        title: const Text('Publish app update notification'),
                        subtitle: const Text('Notify all users of a new APK'),
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => showModalBottomSheet<void>(
                          context: context,
                          isScrollControlled: true,
                          builder: (_) => const PublishUpdateSheet(),
                        ),
                      ),
                    ListTile(
                      leading: const Icon(Icons.info_outline),
                      title: const Text('About & System Info'),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => const AboutScreen(),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              OutlinedButton.icon(
                onPressed: () => AuditService.signOut(),
                icon: const Icon(Icons.logout, color: Colors.red),
                label: const Text('Sign out', style: TextStyle(color: Colors.red)),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _stat(String label, String value, Color color) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(value, style: TextStyle(fontSize: 22, fontWeight: FontWeight.bold, color: color)),
            Text(label, style: const TextStyle(fontSize: 12)),
          ],
        ),
      ),
    );
  }
}
