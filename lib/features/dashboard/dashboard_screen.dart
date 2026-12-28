import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/enums/user_role.dart';
import '../../core/models.dart';
import '../../core/providers.dart';

class DashboardScreen extends ConsumerWidget {
  const DashboardScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tasksAsync = ref.watch(tasksProvider);
    final reportsAsync = ref.watch(reportsProvider);
    final campuses = ref.watch(campusesProvider).value ?? const <Campus>[];
    final users = ref.watch(usersProvider).value ?? const <AppUser>[];
    final projects = ref.watch(projectsProvider).value ?? const <ProjectItem>[];
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Admin Dashboard'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () {
              ref.invalidate(tasksProvider);
              ref.invalidate(reportsProvider);
              ref.invalidate(campusesProvider);
              ref.invalidate(usersProvider);
              ref.invalidate(projectsProvider);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Dashboard refreshed')),
              );
            },
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Manage campuses',
            onPressed: () => _openSheet(context, const CampusManagerSheet()),
            icon: const Icon(Icons.location_city),
          ),
          IconButton(
            tooltip: 'Manage users',
            onPressed: () => _openSheet(context, const ManageUsersSheet()),
            icon: const Icon(Icons.manage_accounts),
          ),
          IconButton(
            tooltip: 'Manage projects',
            onPressed: () => _openSheet(context, const ManageProjectsSheet()),
            icon: const Icon(Icons.work_outline),
          ),
        ],
      ),
      body: tasksAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('Error: $error')),
        data: (tasks) {
          final today = tasks.where((task) {
            final date = task.dueDate;
            return date.year == now.year &&
                date.month == now.month &&
                date.day == now.day;
          }).length;
          final completed = tasks
              .where((task) => task.status == 'Completed')
              .length;
          final pending = tasks
              .where(
                (task) =>
                    task.status == 'Pending' || task.status == 'In Progress',
              )
              .length;
          final overdue = tasks
              .where(
                (task) =>
                    task.status != 'Completed' && task.dueDate.isBefore(now),
              )
              .length;
          final slaBreaches = tasks.where((task) {
            if (task.status == 'Completed') {
              if (task.completedAt == null) return false;
              return task.completedAt!.difference(task.createdAt).inHours > 24;
            }
            return task.dueDate.isBefore(now);
          }).length;

          final statusCounts = <String, int>{
            'Pending': tasks.where((task) => task.status == 'Pending').length,
            'Progress': tasks
                .where((task) => task.status == 'In Progress')
                .length,
            'Completed': tasks
                .where((task) => task.status == 'Completed')
                .length,
            'Blocked': tasks.where((task) => task.status == 'Blocked').length,
          };

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(tasksProvider);
              ref.invalidate(reportsProvider);
              await Future<void>.delayed(const Duration(milliseconds: 300));
            },
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                GridView.count(
                  crossAxisCount: MediaQuery.sizeOf(context).width > 700
                      ? 4
                      : 2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 1.35,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _MetricCard('Today', '$today', Icons.today),
                    _MetricCard(
                      'Completed',
                      '$completed',
                      Icons.check_circle_outline,
                    ),
                    _MetricCard('Pending', '$pending', Icons.pending_outlined),
                    _MetricCard(
                      'Overdue',
                      '$overdue',
                      Icons.warning_amber_outlined,
                    ),
                    _MetricCard(
                      'SLA breaches',
                      '$slaBreaches',
                      Icons.timer_off_outlined,
                    ),
                    _MetricCard(
                      'Projects',
                      '${projects.length}',
                      Icons.work_outline,
                    ),
                    _MetricCard(
                      'Reports',
                      '${reportsAsync.value?.length ?? 0}',
                      Icons.description_outlined,
                    ),
                    _MetricCard(
                      'Users',
                      '${users.length}',
                      Icons.group_outlined,
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Task analysis',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 220,
                          child: BarChart(
                            BarChartData(
                              borderData: FlBorderData(show: false),
                              gridData: const FlGridData(show: false),
                              titlesData: FlTitlesData(
                                topTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                rightTitles: const AxisTitles(
                                  sideTitles: SideTitles(showTitles: false),
                                ),
                                bottomTitles: AxisTitles(
                                  sideTitles: SideTitles(
                                    showTitles: true,
                                    getTitlesWidget: (value, meta) {
                                      final labels = statusCounts.keys.toList();
                                      final index = value.toInt();
                                      if (index < 0 || index >= labels.length) {
                                        return const SizedBox.shrink();
                                      }
                                      return Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: Text(
                                          labels[index],
                                          style: const TextStyle(fontSize: 10),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                              barGroups: [
                                for (var i = 0; i < statusCounts.length; i++)
                                  BarChartGroupData(
                                    x: i,
                                    barRods: [
                                      BarChartRodData(
                                        toY: statusCounts.values
                                            .elementAt(i)
                                            .toDouble(),
                                        width: 24,
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Campus summary',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                for (final campus in campuses)
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.location_on_outlined),
                      title: Text(campus.name),
                      subtitle: Text(campus.location ?? ""),
                      trailing: Text(
                        '${tasks.where((task) => task.campusId == campus.id).length} tasks',
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Text(
                  'Technician performance',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                for (final technician in users.where(
                  (user) => user.role == UserRole.user,
                ))
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.engineering),
                      title: Text(
                        technician.name.isEmpty
                            ? technician.email
                            : technician.name,
                      ),
                      subtitle: Text(
                        '${tasks.where((task) => task.assignedTo == technician.id && task.status == 'Completed').length} completed • ${tasks.where((task) => task.assignedTo == technician.id && task.status != 'Completed' && task.dueDate.isBefore(now)).length} overdue',
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                Text(
                  'Active projects',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                for (final project in projects.where(
                  (project) => project.status == 'Active',
                ))
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.timeline),
                      title: Text(project.name),
                      subtitle: Text(
                        'Ends ${project.endDate.year}-${project.endDate.month.toString().padLeft(2, '0')}-${project.endDate.day.toString().padLeft(2, '0')}',
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openSheet(context, const CreateUserSheet()),
        icon: const Icon(Icons.person_add),
        label: const Text('Add user'),
      ),
    );
  }
}

void _openSheet(BuildContext context, Widget sheet) {
  showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => sheet,
  );
}

class _MetricCard extends StatelessWidget {
  const _MetricCard(this.title, this.value, this.icon);
  final String title;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon),
            const SizedBox(height: 4),
            Text(value, style: Theme.of(context).textTheme.headlineSmall),
            Text(title, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

class CampusManagerSheet extends ConsumerStatefulWidget {
  const CampusManagerSheet({super.key});
  @override
  ConsumerState<CampusManagerSheet> createState() => _CampusManagerSheetState();
}

class _CampusManagerSheetState extends ConsumerState<CampusManagerSheet> {
  final _name = TextEditingController();
  final _location = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    _location.dispose();
    super.dispose();
  }

  Future<void> _addOrUpdate([Campus? campus]) async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    final data = {'name': name, 'location': _location.text.trim()};
    if (campus == null) {
      await FirebaseFirestore.instance.collection('campuses').add(data);
    } else {
      await FirebaseFirestore.instance
          .collection('campuses')
          .doc(campus.id)
          .update(data);
    }
    _name.clear();
    _location.clear();
  }

  @override
  Widget build(BuildContext context) {
    final campuses = ref.watch(campusesProvider).value ?? const <Campus>[];
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Manage campuses',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Campus name'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _location,
              decoration: const InputDecoration(labelText: 'Location'),
            ),
            const SizedBox(height: 8),
            FilledButton(
              onPressed: _addOrUpdate,
              child: const Text('Add campus'),
            ),
            const SizedBox(height: 12),
            for (final campus in campuses)
              Card(
                child: ListTile(
                  title: Text(campus.name),
                  subtitle: Text(campus.location ?? ""),
                  trailing: PopupMenuButton<String>(
                    onSelected: (action) async {
                      if (action == 'edit') {
                        _name.text = campus.name;
                        _location.text = campus.location ?? "";
                        await showDialog<void>(
                          context: context,
                          builder: (dialogContext) => AlertDialog(
                            title: const Text('Edit campus'),
                            content: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                TextField(
                                  controller: _name,
                                  decoration: const InputDecoration(
                                    labelText: 'Name',
                                  ),
                                ),
                                TextField(
                                  controller: _location,
                                  decoration: const InputDecoration(
                                    labelText: 'Location',
                                  ),
                                ),
                              ],
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(dialogContext),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () async {
                                  await _addOrUpdate(campus);
                                  if (dialogContext.mounted) {
                                    Navigator.pop(dialogContext);
                                  }
                                },
                                child: const Text('Save'),
                              ),
                            ],
                          ),
                        );
                      } else if (action == 'delete') {
                        await FirebaseFirestore.instance
                            .collection('campuses')
                            .doc(campus.id)
                            .delete();
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(value: 'edit', child: Text('Edit')),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class CreateUserSheet extends ConsumerStatefulWidget {
  const CreateUserSheet({super.key});
  @override
  ConsumerState<CreateUserSheet> createState() => _CreateUserSheetState();
}

class _CreateUserSheetState extends ConsumerState<CreateUserSheet> {
  final _name = TextEditingController();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _phone = TextEditingController();
  UserRole _role = UserRole.user;
  String _campusId = '';
  bool _saving = false;

  @override
  void dispose() {
    _name.dispose();
    _email.dispose();
    _password.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_name.text.trim().isEmpty ||
        !_email.text.contains('@') ||
        _password.text.length < 6 ||
        _campusId.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Name, valid email, password and campus are required'),
        ),
      );
      return;
    }
    setState(() => _saving = true);
    FirebaseApp? secondary;
    try {
      secondary = await Firebase.initializeApp(
        name: 'user_creator_${DateTime.now().millisecondsSinceEpoch}',
        options: Firebase.app().options,
      );
      final credential = await FirebaseAuth.instanceFor(app: secondary)
          .createUserWithEmailAndPassword(
            email: _email.text.trim(),
            password: _password.text,
          );
      await FirebaseFirestore.instance
          .collection('users')
          .doc(credential.user!.uid)
          .set({
            'name': _name.text.trim(),
            'email': _email.text.trim(),
            'role': _role,
            'campusId': _campusId,
            'phone': _phone.text.trim(),
            'active': true,
          });
      await secondary.delete();
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (secondary != null) await secondary.delete();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not create user: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final campuses = ref.watch(campusesProvider).value ?? const <Campus>[];
    if (_campusId.isEmpty && campuses.isNotEmpty) {
      _campusId = campuses.first.id;
    }
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Create user', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Full name'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _password,
              obscureText: true,
              decoration: const InputDecoration(labelText: 'Password'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone'),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<UserRole>(
              initialValue: _role,
              decoration: const InputDecoration(labelText: 'Role'),
              items: const [
                DropdownMenuItem(
                  value: UserRole.user,
                  child: Text('IT Support Intern'),
                ),
                DropdownMenuItem(
                  value: UserRole.admin,
                  child: Text('System Administrator'),
                ),
                DropdownMenuItem(
                  value: UserRole.superAdmin,
                  child: Text('IT Manager'),
                ),
              ],
              onChanged: (value) =>
                  setState(() => _role = value ?? UserRole.user),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _campusId.isEmpty ? null : _campusId,
              decoration: const InputDecoration(labelText: 'Campus'),
              items: campuses
                  .map(
                    (campus) => DropdownMenuItem(
                      value: campus.id,
                      child: Text(campus.name),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(() => _campusId = value ?? ''),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _saving ? null : _create,
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Create account'),
            ),
          ],
        ),
      ),
    );
  }
}

class ManageUsersSheet extends ConsumerWidget {
  const ManageUsersSheet({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final users = ref.watch(usersProvider).value ?? const <AppUser>[];
    final campuses = ref.watch(campusesProvider).value ?? const <Campus>[];
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Manage users', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            for (final user in users)
              Card(
                child: ListTile(
                  leading: Icon(
                    user.active ? Icons.person : Icons.person_off_outlined,
                  ),
                  title: Text(user.name.isEmpty ? user.email : user.name),
                  subtitle: Text(
                    '${user.role} • ${campuses.where((campus) => campus.id == user.campusId).firstOrNull?.name ?? 'No campus'}',
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (action) async {
                      if (action == 'edit') {
                        await showDialog<void>(
                          context: context,
                          builder: (_) =>
                              _EditUserDialog(user: user, campuses: campuses),
                        );
                      } else if (action == 'activate') {
                        await FirebaseFirestore.instance
                            .collection('users')
                            .doc(user.id)
                            .update({'active': true});
                      } else if (action == 'deactivate') {
                        await FirebaseFirestore.instance
                            .collection('users')
                            .doc(user.id)
                            .update({'active': false});
                      } else if (action == 'delete') {
                        await FirebaseFirestore.instance
                            .collection('users')
                            .doc(user.id)
                            .delete();
                      }
                    },
                    itemBuilder: (_) => [
                      const PopupMenuItem(
                        value: 'edit',
                        child: Text('Edit role/campus'),
                      ),
                      PopupMenuItem(
                        value: user.active ? 'deactivate' : 'activate',
                        child: Text(user.active ? 'Deactivate' : 'Activate'),
                      ),
                      const PopupMenuItem(
                        value: 'delete',
                        child: Text('Delete profile'),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EditUserDialog extends StatefulWidget {
  const _EditUserDialog({required this.user, required this.campuses});
  final AppUser user;
  final List<Campus> campuses;

  @override
  State<_EditUserDialog> createState() => _EditUserDialogState();
}

class _EditUserDialogState extends State<_EditUserDialog> {
  late UserRole _role;
  late String _campusId;

  @override
  void initState() {
    super.initState();
    _role = widget.user.role;
    _campusId = widget.user.campusId;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit user'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<UserRole>(
            initialValue: _role,
            decoration: const InputDecoration(labelText: 'Role'),
            items: const [
              DropdownMenuItem(value: UserRole.user, child: Text('IT Support Intern')),
              DropdownMenuItem(value: UserRole.admin, child: Text('System Administrator')),
              DropdownMenuItem(value: UserRole.superAdmin, child: Text('IT Manager')),
            ],
            onChanged: (value) => setState(() => _role = value ?? _role),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            initialValue: _campusId.isEmpty ? null : _campusId,
            decoration: const InputDecoration(labelText: 'Campus'),
            items: widget.campuses
                .map(
                  (campus) => DropdownMenuItem(
                    value: campus.id,
                    child: Text(campus.name),
                  ),
                )
                .toList(),
            onChanged: (value) =>
                setState(() => _campusId = value ?? _campusId),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () async {
            await FirebaseFirestore.instance
                .collection('users')
                .doc(widget.user.id)
                .update({'role': _role.code, 'campusId': _campusId});
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class ManageProjectsSheet extends ConsumerStatefulWidget {
  const ManageProjectsSheet({super.key});
  @override
  ConsumerState<ManageProjectsSheet> createState() =>
      _ManageProjectsSheetState();
}

class _ManageProjectsSheetState extends ConsumerState<ManageProjectsSheet> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  String _campusId = '';
  DateTime _startDate = DateTime.now();
  DateTime _endDate = DateTime.now().add(const Duration(days: 30));

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  Future<void> _create() async {
    if (_name.text.trim().isEmpty || _campusId.isEmpty) return;
    await FirebaseFirestore.instance.collection('projects').add({
      'name': _name.text.trim(),
      'description': _description.text.trim(),
      'campusId': _campusId,
      'ownerId': FirebaseAuth.instance.currentUser?.uid,
      'status': 'Active',
      'startDate': Timestamp.fromDate(_startDate),
      'endDate': Timestamp.fromDate(_endDate),
      'createdAt': FieldValue.serverTimestamp(),
    });
    _name.clear();
    _description.clear();
  }

  @override
  Widget build(BuildContext context) {
    final campuses = ref.watch(campusesProvider).value ?? const <Campus>[];
    final projects = ref.watch(projectsProvider).value ?? const <ProjectItem>[];
    if (_campusId.isEmpty && campuses.isNotEmpty) {
      _campusId = campuses.first.id;
    }
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Manage projects',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              decoration: const InputDecoration(labelText: 'Project name'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _description,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            const SizedBox(height: 8),
            DropdownButtonFormField<String>(
              initialValue: _campusId.isEmpty ? null : _campusId,
              decoration: const InputDecoration(labelText: 'Campus'),
              items: campuses
                  .map(
                    (campus) => DropdownMenuItem(
                      value: campus.id,
                      child: Text(campus.name),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(() => _campusId = value ?? ''),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final date = await showDatePicker(
                        context: context,
                        initialDate: _startDate,
                        firstDate: DateTime(2020),
                        lastDate: DateTime(2100),
                      );
                      if (date != null) setState(() => _startDate = date);
                    },
                    child: Text(
                      'Start ${_startDate.year}-${_startDate.month.toString().padLeft(2, '0')}-${_startDate.day.toString().padLeft(2, '0')}',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton(
                    onPressed: () async {
                      final date = await showDatePicker(
                        context: context,
                        initialDate: _endDate,
                        firstDate: _startDate,
                        lastDate: DateTime(2100),
                      );
                      if (date != null) setState(() => _endDate = date);
                    },
                    child: Text(
                      'End ${_endDate.year}-${_endDate.month.toString().padLeft(2, '0')}-${_endDate.day.toString().padLeft(2, '0')}',
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            FilledButton(
              onPressed: _create,
              child: const Text('Create project'),
            ),
            const SizedBox(height: 12),
            for (final project in projects)
              Card(
                child: ListTile(
                  title: Text(project.name),
                  subtitle: Text(
                    '${project.status} • ends ${project.endDate.year}-${project.endDate.month.toString().padLeft(2, '0')}-${project.endDate.day.toString().padLeft(2, '0')}',
                  ),
                  trailing: PopupMenuButton<String>(
                    onSelected: (action) async {
                      if (action == 'complete') {
                        await FirebaseFirestore.instance
                            .collection('projects')
                            .doc(project.id)
                            .update({'status': 'Completed'});
                      } else if (action == 'delete') {
                        await FirebaseFirestore.instance
                            .collection('projects')
                            .doc(project.id)
                            .delete();
                      }
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'complete',
                        child: Text('Mark completed'),
                      ),
                      PopupMenuItem(value: 'delete', child: Text('Delete')),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}
