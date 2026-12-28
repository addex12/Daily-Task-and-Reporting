import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/providers.dart';
import '../users/users_screen.dart';

const int kCurrentAppBuild = 1;
const String kCurrentAppVersion = '1.0.0';

class AnalysisScreen extends ConsumerWidget {
  const AnalysisScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentUser = ref.watch(appUserProvider).value;
    final isAdmin = currentUser?.role.isAdmin ?? false;
    final tasksAsync = ref.watch(tasksProvider);
    final reportsAsync = ref.watch(reportsProvider);
    final campuses = ref.watch(campusesProvider).value ?? const <Campus>[];
    final users = ref.watch(usersProvider).value ?? const <AppUser>[];
    final projects = ref.watch(projectsProvider).value ?? const <ProjectItem>[];
    final now = DateTime.now();

    return Scaffold(
      appBar: AppBar(
        title: Text(isAdmin ? 'Analysis & Admin' : 'Task Analysis'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () {
              ref.invalidate(tasksProvider);
              ref.invalidate(reportsProvider);
              ref.invalidate(campusesProvider);
              ref.invalidate(usersProvider);
              ref.invalidate(projectsProvider);
            },
            icon: const Icon(Icons.refresh),
          ),
          if (isAdmin) ...[
            IconButton(
              tooltip: 'Manage campuses',
              onPressed: () => _openSheet(context, const _CampusManagerSheet()),
              icon: const Icon(Icons.location_city),
            ),
            IconButton(
              tooltip: 'Manage projects',
              onPressed: () => _openSheet(context, const _ManageProjectsSheet()),
              icon: const Icon(Icons.work_outline),
            ),
            IconButton(
              tooltip: 'Manage users',
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => const UsersScreen()),
              ),
              icon: const Icon(Icons.manage_accounts),
            ),
            IconButton(
              tooltip: 'Publish app update',
              onPressed: () => _openSheet(context, const PublishUpdateSheet()),
              icon: const Icon(Icons.system_update),
            ),
          ],
        ],
      ),
      body: tasksAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => Center(child: Text('Error: $error')),
        data: (tasks) {
          final today = tasks.where((task) {
            final d = task.dueDate;
            return d.year == now.year && d.month == now.month && d.day == now.day;
          }).length;
          final completed = tasks
              .where((t) => normalizeStatus(t.status) == 'completed')
              .length;
          final inProgress = tasks
              .where((t) => normalizeStatus(t.status) == 'in_progress')
              .length;
          final pendingOnly = tasks
              .where((t) => normalizeStatus(t.status) == 'pending')
              .length;
          final blocked = tasks
              .where((t) => normalizeStatus(t.status) == 'blocked')
              .length;
          final overdue = tasks.where((t) => t.isOverdue).length;
          final slaBreaches = tasks.where((t) => t.isSlaBreached).length;
          final slaCompliance = tasks.isEmpty
              ? 100
              : (((tasks.length - slaBreaches) / tasks.length) * 100)
                  .round()
                  .clamp(0, 100);

          final statusCounts = <String, int>{
            'Pending': pendingOnly,
            'Progress': inProgress,
            'Completed': completed,
            'Blocked': blocked,
          };
          const statusColors = <String, Color>{
            'Pending': Colors.amber,
            'Progress': Colors.blue,
            'Completed': Colors.green,
            'Blocked': Colors.red,
          };

          final priorityCounts = <String, int>{
            'Critical': tasks
                .where((t) => normalizePriority(t.priority) == 'critical')
                .length,
            'High': tasks
                .where((t) => normalizePriority(t.priority) == 'high')
                .length,
            'Medium': tasks
                .where((t) => normalizePriority(t.priority) == 'medium')
                .length,
            'Low': tasks
                .where((t) => normalizePriority(t.priority) == 'low')
                .length,
          };

          final categoryCounts = <String, int>{};
          for (final t in tasks) {
            categoryCounts[t.category] = (categoryCounts[t.category] ?? 0) + 1;
          }
          final sortedCategories = categoryCounts.entries.toList()
            ..sort((a, b) => b.value.compareTo(a.value));

          final reports = reportsAsync.value ?? const <DailyReport>[];
          final last7Days = List.generate(7, (i) {
            final day = now.subtract(Duration(days: 6 - i));
            return DateTime(day.year, day.month, day.day);
          });
          final hoursByDay = <double>[
            for (final day in last7Days)
              reports
                  .where(
                    (r) =>
                        r.date.year == day.year &&
                        r.date.month == day.month &&
                        r.date.day == day.day,
                  )
                  .fold<double>(0, (total, r) => total + r.hoursWorked),
          ];

          return RefreshIndicator(
            onRefresh: () async {
              ref.invalidate(tasksProvider);
              ref.invalidate(reportsProvider);
              await Future<void>.delayed(const Duration(milliseconds: 300));
            },
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
              children: [
                if (isAdmin) ...[
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      ActionChip(
                        avatar: const Icon(Icons.location_city, size: 18),
                        label: const Text('Campuses'),
                        onPressed: () =>
                            _openSheet(context, const _CampusManagerSheet()),
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.work_outline, size: 18),
                        label: const Text('Projects'),
                        onPressed: () =>
                            _openSheet(context, const _ManageProjectsSheet()),
                      ),
                      ActionChip(
                        avatar: const Icon(Icons.system_update, size: 18),
                        label: const Text('Notify App Update'),
                        onPressed: () =>
                            _openSheet(context, const PublishUpdateSheet()),
                      ),
                      if (currentUser?.role.isSuperAdmin == true) ...[
                        ActionChip(
                          avatar: const Icon(Icons.apartment, size: 18),
                          label: const Text('Departments'),
                          onPressed: () => _openSheet(
                            context,
                            const _LookupCatalogSheet(
                              collection: 'departments',
                              title: 'Departments',
                            ),
                          ),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.badge_outlined, size: 18),
                          label: const Text('Job Titles'),
                          onPressed: () => _openSheet(
                            context,
                            const _LookupCatalogSheet(
                              collection: 'job_titles',
                              title: 'Job Titles',
                            ),
                          ),
                        ),
                        ActionChip(
                          avatar: const Icon(Icons.category_outlined, size: 18),
                          label: const Text('Task Types'),
                          onPressed: () => _openSheet(
                            context,
                            const _LookupCatalogSheet(
                              collection: 'task_types',
                              title: 'Task Types',
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 12),
                ],
                GridView.count(
                  crossAxisCount:
                      MediaQuery.sizeOf(context).width > 700 ? 4 : 2,
                  crossAxisSpacing: 10,
                  mainAxisSpacing: 10,
                  childAspectRatio: 1.35,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  children: [
                    _MetricCard('Total Tasks', '${tasks.length}', Icons.list_alt),
                    _MetricCard('Due Today', '$today', Icons.today),
                    _MetricCard(
                      'Completed',
                      '$completed',
                      Icons.check_circle_outline,
                    ),
                    _MetricCard('In Progress', '$inProgress', Icons.autorenew),
                    _MetricCard('Pending', '$pendingOnly', Icons.pending_outlined),
                    _MetricCard(
                      'Overdue',
                      '$overdue',
                      Icons.warning_amber_outlined,
                    ),
                    _MetricCard(
                      'SLA Compliance',
                      '$slaCompliance%',
                      Icons.verified_outlined,
                    ),
                    _MetricCard(
                      'Team Members',
                      '${users.where((u) => u.active).length}',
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
                          'Task Status Analysis',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 200,
                          child: BarChart(
                            BarChartData(
                              borderData: FlBorderData(show: false),
                              gridData: const FlGridData(show: true),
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
                                      final idx = value.toInt();
                                      if (idx < 0 || idx >= labels.length) {
                                        return const SizedBox.shrink();
                                      }
                                      return Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: Text(
                                          labels[idx],
                                          style: const TextStyle(fontSize: 11),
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
                                        width: 26,
                                        color: statusColors[
                                            statusCounts.keys.elementAt(i)],
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                          ),
                        ),
                        if (tasks.isNotEmpty) ...[
                          const SizedBox(height: 16),
                          SizedBox(
                            height: 150,
                            child: Row(
                              children: [
                                Expanded(
                                  child: PieChart(
                                    PieChartData(
                                      sectionsSpace: 2,
                                      centerSpaceRadius: 26,
                                      sections: [
                                        for (final entry in statusCounts.entries)
                                          if (entry.value > 0)
                                            PieChartSectionData(
                                              value: entry.value.toDouble(),
                                              color: statusColors[entry.key],
                                              title:
                                                  '${((entry.value / tasks.length) * 100).round()}%',
                                              radius: 40,
                                              titleStyle: const TextStyle(
                                                fontSize: 11,
                                                fontWeight: FontWeight.bold,
                                                color: Colors.white,
                                              ),
                                            ),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    for (final entry in statusCounts.entries)
                                      Padding(
                                        padding: const EdgeInsets.symmetric(
                                          vertical: 3,
                                        ),
                                        child: Row(
                                          children: [
                                            Container(
                                              width: 10,
                                              height: 10,
                                              decoration: BoxDecoration(
                                                color: statusColors[entry.key],
                                                shape: BoxShape.circle,
                                              ),
                                            ),
                                            const SizedBox(width: 6),
                                            Text(
                                              '${entry.key}: ${entry.value}',
                                              style: Theme.of(
                                                context,
                                              ).textTheme.bodySmall,
                                            ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Priority Breakdown',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 10),
                        for (final entry in priorityCounts.entries)
                          _BreakdownRow(
                            label: entry.key,
                            count: entry.value,
                            total: tasks.length,
                            color: switch (entry.key) {
                              'Critical' => Colors.red,
                              'High' => Colors.orange,
                              'Low' => Colors.green,
                              _ => Colors.blue,
                            },
                          ),
                      ],
                    ),
                  ),
                ),
                if (sortedCategories.isNotEmpty) ...[
                  const SizedBox(height: 12),
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Tasks by Category',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 10),
                          for (final entry in sortedCategories)
                            _BreakdownRow(
                              label: entry.key,
                              count: entry.value,
                              total: tasks.length,
                              color: Theme.of(context).colorScheme.primary,
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Hours Logged (Last 7 Days)',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          height: 160,
                          child: BarChart(
                            BarChartData(
                              borderData: FlBorderData(show: false),
                              gridData: const FlGridData(show: true),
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
                                      final idx = value.toInt();
                                      if (idx < 0 || idx >= last7Days.length) {
                                        return const SizedBox.shrink();
                                      }
                                      return Padding(
                                        padding: const EdgeInsets.only(top: 6),
                                        child: Text(
                                          DateFormat('E').format(last7Days[idx]),
                                          style: const TextStyle(fontSize: 10),
                                        ),
                                      );
                                    },
                                  ),
                                ),
                              ),
                              barGroups: [
                                for (var i = 0; i < hoursByDay.length; i++)
                                  BarChartGroupData(
                                    x: i,
                                    barRods: [
                                      BarChartRodData(
                                        toY: hoursByDay[i],
                                        width: 20,
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.tertiary,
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
                  Builder(
                    builder: (_) {
                      final campusTasks =
                          tasks.where((t) => t.campusId == campus.id).toList();
                      final campusDone = campusTasks
                          .where((t) => normalizeStatus(t.status) == 'completed')
                          .length;
                      return Card(
                        child: ListTile(
                          leading: const Icon(Icons.location_on_outlined),
                          title: Text(campus.displayName),
                          subtitle: Text(
                            '${campus.location ?? ''} • $campusDone/${campusTasks.length} completed',
                          ),
                          trailing: Text('${campusTasks.length} tasks'),
                        ),
                      );
                    },
                  ),
                const SizedBox(height: 12),
                Text(
                  'Team performance',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                for (final member in users.where((u) => u.active))
                  Builder(
                    builder: (_) {
                      final memberTasks =
                          tasks.where((t) => t.assignedTo == member.id).toList();
                      final memberDone = memberTasks
                          .where((t) => normalizeStatus(t.status) == 'completed')
                          .length;
                      final memberOverdue =
                          memberTasks.where((t) => t.isOverdue).length;
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(child: Text(member.initials)),
                          title: Text(member.displayName),
                          subtitle: Text(
                            '${member.role.displayTitle} • '
                            '$memberDone completed • $memberOverdue overdue',
                          ),
                          trailing: Text('${memberTasks.length} tasks'),
                        ),
                      );
                    },
                  ),
                const SizedBox(height: 12),
                Text(
                  'Active projects',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (projects.where((p) => p.status == 'Active').isEmpty)
                  const Card(
                    child: ListTile(
                      leading: Icon(Icons.timeline),
                      title: Text('No active projects'),
                    ),
                  ),
                for (final project
                    in projects.where((project) => project.status == 'Active'))
                  Card(
                    child: ListTile(
                      leading: const Icon(Icons.timeline),
                      title: Text(project.name),
                      subtitle: Text(
                        'Ends ${DateFormat('yyyy-MM-dd').format(project.endDate)}',
                      ),
                    ),
                  ),
              ],
            ),
          );
        },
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

class _BreakdownRow extends StatelessWidget {
  const _BreakdownRow({
    required this.label,
    required this.count,
    required this.total,
    required this.color,
  });

  final String label;
  final int count;
  final int total;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final ratio = total == 0 ? 0.0 : count / total;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(label),
              Text('$count (${(ratio * 100).round()}%)'),
            ],
          ),
          const SizedBox(height: 4),
          LinearProgressIndicator(
            value: ratio,
            color: color,
            minHeight: 6,
            borderRadius: BorderRadius.circular(4),
          ),
        ],
      ),
    );
  }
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
            Text(
              title,
              style: Theme.of(context).textTheme.bodySmall,
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}

/// Admin sheet to publish an app update notification to all users in real time.
class PublishUpdateSheet extends StatefulWidget {
  const PublishUpdateSheet({super.key});

  @override
  State<PublishUpdateSheet> createState() => _PublishUpdateSheetState();
}

class _PublishUpdateSheetState extends State<PublishUpdateSheet> {
  final _version = TextEditingController(text: '1.0.1');
  final _build = TextEditingController(text: '${kCurrentAppBuild + 1}');
  final _notes = TextEditingController(
    text: 'New features, profile editing, and performance improvements.',
  );
  final _url = TextEditingController();
  bool _force = false;
  bool _saving = false;

  @override
  void dispose() {
    _version.dispose();
    _build.dispose();
    _notes.dispose();
    _url.dispose();
    super.dispose();
  }

  Future<void> _publish() async {
    final buildNum = int.tryParse(_build.text.trim()) ?? (kCurrentAppBuild + 1);
    setState(() => _saving = true);
    try {
      await FirebaseFirestore.instance
          .collection('app_config')
          .doc('version')
          .set({
        'latestVersion': _version.text.trim(),
        'latestBuild': buildNum,
        'releaseNotes': _notes.text.trim(),
        'downloadUrl': _url.text.trim(),
        'forceUpdate': _force,
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Update notification published to all users'),
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to publish update: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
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
            Text(
              'Publish App Update Notification',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              'Current build: v$kCurrentAppVersion ($kCurrentAppBuild)',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _version,
                    decoration: const InputDecoration(labelText: 'Version'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: _build,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(labelText: 'Build number'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _notes,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Release notes'),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _url,
              decoration: const InputDecoration(
                labelText: 'Download URL (optional)',
                hintText: 'https://...',
              ),
            ),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Force update'),
              value: _force,
              onChanged: (v) => setState(() => _force = v),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _saving ? null : _publish,
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Publish Update'),
            ),
          ],
        ),
      ),
    );
  }
}

class _CampusManagerSheet extends ConsumerStatefulWidget {
  const _CampusManagerSheet();
  @override
  ConsumerState<_CampusManagerSheet> createState() =>
      _CampusManagerSheetState();
}

class _CampusManagerSheetState extends ConsumerState<_CampusManagerSheet> {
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
                  title: Text(campus.displayName),
                  subtitle: Text(campus.location ?? ''),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => FirebaseFirestore.instance
                        .collection('campuses')
                        .doc(campus.id)
                        .delete(),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ManageProjectsSheet extends ConsumerStatefulWidget {
  const _ManageProjectsSheet();
  @override
  ConsumerState<_ManageProjectsSheet> createState() =>
      _ManageProjectsSheetState();
}

class _ManageProjectsSheetState extends ConsumerState<_ManageProjectsSheet> {
  final _name = TextEditingController();
  final _description = TextEditingController();
  String _campusId = '';
  final DateTime _startDate = DateTime.now();
  final DateTime _endDate = DateTime.now().add(const Duration(days: 30));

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
                      child: Text(campus.displayName),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(() => _campusId = value ?? ''),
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
                    '${project.status} • ends ${DateFormat('yyyy-MM-dd').format(project.endDate)}',
                  ),
                  trailing: IconButton(
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => FirebaseFirestore.instance
                        .collection('projects')
                        .doc(project.id)
                        .delete(),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Generic CRUD sheet for web lookup collections (`departments`, `job_titles`,
/// `task_types`).
class _LookupCatalogSheet extends StatefulWidget {
  const _LookupCatalogSheet({required this.collection, required this.title});
  final String collection;
  final String title;

  @override
  State<_LookupCatalogSheet> createState() => _LookupCatalogSheetState();
}

class _LookupCatalogSheetState extends State<_LookupCatalogSheet> {
  final _name = TextEditingController();

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final name = _name.text.trim();
    if (name.isEmpty) return;
    await FirebaseFirestore.instance.collection(widget.collection).add({
      'name': name,
      'active': true,
      'createdAt': FieldValue.serverTimestamp(),
    });
    _name.clear();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: SizedBox(
        height: 420,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Manage ${widget.title}',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _name,
                    decoration: InputDecoration(
                      labelText: 'New ${widget.title} name',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                FilledButton(onPressed: _add, child: const Text('Add')),
              ],
            ),
            const SizedBox(height: 12),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection(widget.collection)
                    .snapshots(),
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final docs = snap.data?.docs ?? const [];
                  if (docs.isEmpty) {
                    return Center(child: Text('No ${widget.title} yet.'));
                  }
                  return ListView.builder(
                    itemCount: docs.length,
                    itemBuilder: (context, i) {
                      final d = docs[i];
                      final label = (d.data()['name'] ?? d.id).toString();
                      return Card(
                        child: ListTile(
                          title: Text(label),
                          trailing: IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => d.reference.delete(),
                          ),
                        ),
                      );
                    },
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }
}
