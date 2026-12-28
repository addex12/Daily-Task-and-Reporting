import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/audit_service.dart';
import '../../core/enums/user_role.dart';
import '../../core/export_utils.dart';
import '../../core/kpi_engine.dart';
import '../../core/models.dart';
import '../../core/providers.dart';

class PerformanceScreen extends ConsumerStatefulWidget {
  const PerformanceScreen({super.key});
  @override
  ConsumerState<PerformanceScreen> createState() => _PerformanceScreenState();
}

class _PerformanceScreenState extends ConsumerState<PerformanceScreen> {
  String _period = '30';
  String? _selectedUserId;
  int _goalScore = 75;
  int _goalSla = 85;
  int _goalCompletion = 90;

  @override
  void initState() {
    super.initState();
    _loadGoals();
  }

  Future<void> _loadGoals() async {
    final prefs = await SharedPreferences.getInstance();
    setState(() {
      _goalScore = prefs.getInt('kpi_goal_score') ?? 75;
      _goalSla = prefs.getInt('kpi_goal_sla') ?? 85;
      _goalCompletion = prefs.getInt('kpi_goal_completion') ?? 90;
    });
  }

  Future<void> _saveGoals() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt('kpi_goal_score', _goalScore);
    await prefs.setInt('kpi_goal_sla', _goalSla);
    await prefs.setInt('kpi_goal_completion', _goalCompletion);
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Goals saved')));
  }

  @override
  Widget build(BuildContext context) {
    final current = ref.watch(appUserProvider).value;
    final users = ref.watch(usersProvider).value ?? const <AppUser>[];
    final allTasks = ref.watch(tasksProvider).value ?? const <TaskItem>[];
    final allReports = ref.watch(reportsProvider).value ?? const <DailyReport>[];

    if (current == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final isAdmin = current.role.isAdmin;
    final eligible = KpiEngine.eligibleUsers(users, current);
    final selected = isAdmin
        ? eligible.where((u) => u.id == _selectedUserId).firstOrNull ?? (eligible.isNotEmpty ? eligible.first : current)
        : current;

    final ranking = KpiEngine.teamRanking(
      users: users,
      allTasks: allTasks,
      allReports: allReports,
      period: _period,
      currentSuperAdmin: current,
    );
    final result = KpiEngine.calculate(user: selected, allTasks: allTasks, allReports: allReports, period: _period);
    final rank = ranking.indexWhere((r) => r.user.id == selected.id) + 1;
    final teamAvg = ranking.isNotEmpty ? (ranking.map((r) => r.score).reduce((a, b) => a + b) / ranking.length).round() : 0;
    final streak = KpiEngine.streakWeeks(selected, allTasks, _goalCompletion);

    return Scaffold(
      appBar: AppBar(
        title: Text(isAdmin ? 'Team Performance (KPI)' : 'My Performance (KPI)'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: () => setState(() {}),
            icon: const Icon(Icons.refresh),
          ),
          if (isAdmin)
            IconButton(
              tooltip: 'Export team KPI CSV',
              icon: const Icon(Icons.file_download_outlined),
              onPressed: () async {
                final rows = <List<dynamic>>[
                  ['Rank', 'User', 'KPI', 'Rating', 'Completed', 'Overdue', 'SLA %', 'Delivery %', 'Reports'],
                  for (int i = 0; i < ranking.length; i++)
                    [
                      i + 1,
                      ranking[i].user.displayName,
                      ranking[i].score,
                      KpiEngine.rating(ranking[i].score),
                      ranking[i].completed.length,
                      ranking[i].overdue.length,
                      ranking[i].slaPct,
                      ranking[i].components['delivery'] ?? 0,
                      ranking[i].reports.length,
                    ],
                ];
                final csv = rows.map((r) => r.map(csvCell).join(',')).join('\n');
                await SharePlus.instance.share(ShareParams(files: [XFile.fromData(Uint8List.fromList(csv.codeUnits), name: 'Team-KPI.csv', mimeType: 'text/csv')]));
                await AuditService.log(action: 'export', resource: 'kpi', targetName: 'Team KPI CSV', description: 'Exported team KPI CSV');
              },
            ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (isAdmin) ...[
            Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('user-${selected.id}'),
                    initialValue: selected.id,
                    decoration: const InputDecoration(labelText: 'Team member'),
                    items: eligible.map((u) => DropdownMenuItem(value: u.id, child: Text('${u.displayName} · ${u.role.code}'))).toList(),
                    onChanged: (v) => setState(() => _selectedUserId = v),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('period-$_period'),
                    initialValue: _period,
                    decoration: const InputDecoration(labelText: 'Period'),
                    items: const [
                      DropdownMenuItem(value: '7', child: Text('Last 7 days')),
                      DropdownMenuItem(value: '30', child: Text('Last 30 days')),
                      DropdownMenuItem(value: '90', child: Text('Last 90 days')),
                      DropdownMenuItem(value: 'all', child: Text('All time')),
                    ],
                    onChanged: (v) => setState(() => _period = v ?? '30'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(selected.displayName, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
                        Text('${selected.role.displayTitle} · Period: ${_period == 'all' ? 'All time' : 'Last $_period days'}'),
                        if (streak > 0) Text('Streak: $streak week(s) at target', style: const TextStyle(color: Colors.green)),
                      ],
                    ),
                  ),
                  Column(
                    children: [
                      Text(result.insufficient ? '—' : '${result.score}', style: TextStyle(fontSize: 34, fontWeight: FontWeight.bold, color: KpiEngine.ratingColor(result.score))),
                      Text(result.insufficient ? 'Insufficient data' : KpiEngine.rating(result.score), style: const TextStyle(fontWeight: FontWeight.bold)),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          if (!result.insufficient && result.capped)
            Card(
              color: Colors.red.shade50,
              child: Padding(
                padding: const EdgeInsets.all(10),
                child: Text('Capped at ${result.score} (raw ${result.rawScore}): ${result.caps.map((c) => '${c.reason} (cap ${c.cap})').join('; ')}', style: const TextStyle(color: Colors.red)),
              ),
            ),
          GridView.count(
            crossAxisCount: 2,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 2.2,
            crossAxisSpacing: 8,
            mainAxisSpacing: 8,
            children: [
              _stat('Weighted delivery', '${result.components['delivery']}%'),
              _stat('SLA compliance', '${result.slaPct}%'),
              _stat('Daily reports', '${result.components['reports']}%'),
              _stat('Team rank', isAdmin && rank > 0 ? '#$rank of ${ranking.length}' : '—'),
            ],
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Score breakdown', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 8),
                  for (final entry in result.components.entries)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Expanded(child: Text('${entry.key} (${result.weights[entry.key]}% weight)')),
                              Text('${entry.value}%'),
                            ],
                          ),
                          const SizedBox(height: 2),
                          LinearProgressIndicator(value: entry.value / 100, color: KpiEngine.ratingColor(entry.value), backgroundColor: Colors.grey.shade200),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Workload', style: TextStyle(fontWeight: FontWeight.bold)),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      Chip(label: Text('Completed ${result.completed.length}')),
                      Chip(label: Text('In progress ${result.inProgress.length}')),
                      Chip(label: Text('Pending ${result.pending.length}')),
                      Chip(label: Text('Blocked ${result.blocked.length}')),
                      Chip(label: Text('Overdue ${result.overdue.length}')),
                      Chip(label: Text('Reports ${result.reports.length}')),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Personal goals', style: TextStyle(fontWeight: FontWeight.bold)),
                  Row(
                    children: [
                      Expanded(child: TextFormField(initialValue: '$_goalScore', decoration: const InputDecoration(labelText: 'Target KPI'), onChanged: (v) => _goalScore = int.tryParse(v) ?? _goalScore)),
                      const SizedBox(width: 8),
                      Expanded(child: TextFormField(initialValue: '$_goalSla', decoration: const InputDecoration(labelText: 'Target SLA %'), onChanged: (v) => _goalSla = int.tryParse(v) ?? _goalSla)),
                      const SizedBox(width: 8),
                      Expanded(child: TextFormField(initialValue: '$_goalCompletion', decoration: const InputDecoration(labelText: 'Target completion %'), onChanged: (v) => _goalCompletion = int.tryParse(v) ?? _goalCompletion)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  FilledButton(onPressed: _saveGoals, child: const Text('Save goals')),
                ],
              ),
            ),
          ),
          if (isAdmin) ...[
            const SizedBox(height: 12),
            const Text('Team ranking', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
            ...ranking.asMap().entries.map((e) => Card(
                  child: ListTile(
                    leading: CircleAvatar(child: Text('${e.key + 1}')),
                    title: Text(e.value.user.displayName),
                    subtitle: Text('Completed ${e.value.completed.length} · Overdue ${e.value.overdue.length}'),
                    trailing: Text('${e.value.score}', style: TextStyle(fontWeight: FontWeight.bold, color: KpiEngine.ratingColor(e.value.score), fontSize: 18)),
                    onTap: () => setState(() => _selectedUserId = e.value.user.id),
                  ),
                )),
            const SizedBox(height: 8),
            Text('Team average: $teamAvg · Super Admin accounts are excluded from KPI ranking and calculation.'),
          ],
        ],
      ),
    );
  }

  Widget _stat(String label, String value) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
            Text(label, style: const TextStyle(fontSize: 11)),
          ],
        ),
      ),
    );
  }
}
