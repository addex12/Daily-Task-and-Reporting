import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audit_service.dart';
import '../../core/models.dart';
import '../../core/providers.dart';

/// Mobile-friendly management screen for recurring task templates
/// (`task_templates` collection, matching the web app).
class RecurringTasksScreen extends ConsumerStatefulWidget {
  const RecurringTasksScreen({super.key});

  @override
  ConsumerState<RecurringTasksScreen> createState() =>
      _RecurringTasksScreenState();
}

class _RecurringTasksScreenState extends ConsumerState<RecurringTasksScreen> {
  String _search = '';

  Future<void> _generateTaskNow(TaskTemplate tpl) async {
    try {
      final currentUser = ref.read(appUserProvider).value;
      final users = ref.read(usersProvider).value ?? const <AppUser>[];
      final campuses = ref.read(campusesProvider).value ?? const <Campus>[];
      final assignee = users.where((u) => u.id == tpl.assignedTo).firstOrNull;
      final campus = campuses.where((c) => c.id == tpl.campusId).firstOrNull;
      final due = DateTime.now().add(Duration(hours: tpl.slaHours));
      final uid = FirebaseAuth.instance.currentUser?.uid ?? '';

      final doc = await FirebaseFirestore.instance.collection('tasks').add({
        'title': tpl.title,
        'description': tpl.description,
        'campusId': tpl.campusId,
        'campusName': campus?.displayName ?? '',
        'assignedTo': tpl.assignedTo.isNotEmpty ? tpl.assignedTo : uid,
        'assignedToName': assignee?.displayName ?? currentUser?.displayName ?? '',
        'createdBy': uid,
        'createdByName': currentUser?.displayName ?? '',
        'assignedBy': uid,
        'assignedByName': currentUser?.displayName ?? '',
        'priority': normalizePriority(tpl.priority),
        'category': tpl.category,
        'status': 'pending',
        'dueDate': Timestamp.fromDate(due),
        'slaDeadline': Timestamp.fromDate(due),
        'slaHours': tpl.slaHours,
        'blockedReason': '',
        'templateId': tpl.id,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      await FirebaseFirestore.instance
          .collection('task_templates')
          .doc(tpl.id)
          .update({'lastGeneratedAt': FieldValue.serverTimestamp()});

      await AuditService.log(
        action: 'create',
        resource: 'tasks',
        resourceId: doc.id,
        targetName: tpl.title,
        description: 'Generated task from recurring template "${tpl.title}"',
      );

      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Task generated: ${tpl.title}')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not generate task: $e')),
        );
      }
    }
  }

  Future<void> _deleteTemplate(TaskTemplate tpl) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete recurring template?'),
        content: Text('Delete "${tpl.title}"? Existing tasks are kept.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (ok != true) return;
    await FirebaseFirestore.instance
        .collection('task_templates')
        .doc(tpl.id)
        .delete();
    await AuditService.log(
      action: 'delete',
      resource: 'task_templates',
      resourceId: tpl.id,
      targetName: tpl.title,
      description: 'Deleted recurring task template "${tpl.title}"',
    );
  }

  @override
  Widget build(BuildContext context) {
    final templatesAsync = ref.watch(taskTemplatesProvider);
    final user = ref.watch(appUserProvider).value;
    final isAdmin = user?.role.isAdmin ?? false;
    final campuses = ref.watch(campusesProvider).value ?? const <Campus>[];
    final users = ref.watch(usersProvider).value ?? const <AppUser>[];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Recurring Tasks'),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(taskTemplatesProvider),
          ),
        ],
      ),
      floatingActionButton: isAdmin
          ? FloatingActionButton.extended(
              onPressed: () => showModalBottomSheet<void>(
                context: context,
                isScrollControlled: true,
                builder: (_) => const _TemplateFormSheet(),
              ),
              icon: const Icon(Icons.repeat),
              label: const Text('New template'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search recurring templates...',
              ),
              onChanged: (v) => setState(() => _search = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: templatesAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
              data: (templates) {
                final visible = templates.where((t) {
                  if (_search.isEmpty) return true;
                  return t.title.toLowerCase().contains(_search) ||
                      t.description.toLowerCase().contains(_search) ||
                      t.category.toLowerCase().contains(_search) ||
                      t.frequency.toLowerCase().contains(_search);
                }).toList();

                if (visible.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.repeat_outlined, size: 56),
                        SizedBox(height: 12),
                        Text('No recurring task templates yet'),
                      ],
                    ),
                  );
                }

                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                  itemCount: visible.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final tpl = visible[index];
                    final campusName = campuses
                            .where((c) => c.id == tpl.campusId)
                            .firstOrNull
                            ?.displayName ??
                        tpl.campusId;
                    final assigneeName = users
                            .where((u) => u.id == tpl.assignedTo)
                            .firstOrNull
                            ?.displayName ??
                        'Unassigned';
                    final lastGen = tpl.lastGeneratedAt != null
                        ? DateFormat('yyyy-MM-dd').format(tpl.lastGeneratedAt!)
                        : 'Never';

                    return Card(
                      child: Padding(
                        padding: const EdgeInsets.all(12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Icon(
                                  tpl.active
                                      ? Icons.repeat
                                      : Icons.pause_circle_outline,
                                  color: tpl.active
                                      ? Theme.of(context).colorScheme.primary
                                      : Colors.grey,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    tpl.title,
                                    style:
                                        Theme.of(context).textTheme.titleMedium,
                                  ),
                                ),
                                if (isAdmin)
                                  PopupMenuButton<String>(
                                    onSelected: (action) async {
                                      if (action == 'edit') {
                                        await showModalBottomSheet<void>(
                                          context: context,
                                          isScrollControlled: true,
                                          builder: (_) =>
                                              _TemplateFormSheet(existing: tpl),
                                        );
                                      } else if (action == 'toggle') {
                                        await FirebaseFirestore.instance
                                            .collection('task_templates')
                                            .doc(tpl.id)
                                            .update({'active': !tpl.active});
                                      } else if (action == 'delete') {
                                        await _deleteTemplate(tpl);
                                      }
                                    },
                                    itemBuilder: (_) => [
                                      const PopupMenuItem(
                                        value: 'edit',
                                        child: Text('Edit'),
                                      ),
                                      PopupMenuItem(
                                        value: 'toggle',
                                        child: Text(
                                          tpl.active ? 'Pause' : 'Activate',
                                        ),
                                      ),
                                      const PopupMenuItem(
                                        value: 'delete',
                                        child: Text('Delete'),
                                      ),
                                    ],
                                  ),
                              ],
                            ),
                            if (tpl.description.isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(tpl.description),
                            ],
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                Chip(
                                  label: Text(
                                    'Every ${tpl.interval} ${tpl.frequency}',
                                  ),
                                  visualDensity: VisualDensity.compact,
                                ),
                                Chip(
                                  label: Text(tpl.priority.toUpperCase()),
                                  visualDensity: VisualDensity.compact,
                                ),
                                Chip(
                                  label: Text(tpl.category),
                                  visualDensity: VisualDensity.compact,
                                ),
                                Chip(
                                  label: Text('SLA ${tpl.slaHours}h'),
                                  visualDensity: VisualDensity.compact,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              '$campusName • $assigneeName • Last generated: $lastGen',
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                            if (isAdmin && tpl.active) ...[
                              const SizedBox(height: 6),
                              Align(
                                alignment: Alignment.centerRight,
                                child: FilledButton.tonalIcon(
                                  onPressed: () => _generateTaskNow(tpl),
                                  icon: const Icon(Icons.play_arrow, size: 18),
                                  label: const Text('Generate task now'),
                                ),
                              ),
                            ],
                          ],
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
    );
  }
}

class _TemplateFormSheet extends ConsumerStatefulWidget {
  const _TemplateFormSheet({this.existing});
  final TaskTemplate? existing;

  @override
  ConsumerState<_TemplateFormSheet> createState() => _TemplateFormSheetState();
}

class _TemplateFormSheetState extends ConsumerState<_TemplateFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _interval;
  late String _campusId;
  late String _assignedTo;
  late String _priority;
  late String _category;
  late String _frequency;
  late int _slaHours;
  late bool _active;
  bool _saving = false;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final t = widget.existing;
    _title = TextEditingController(text: t?.title ?? '');
    _description = TextEditingController(text: t?.description ?? '');
    _interval = TextEditingController(text: '${t?.interval ?? 1}');
    _campusId = t?.campusId ?? '';
    _assignedTo = t?.assignedTo ?? '';
    _priority = t != null ? normalizePriority(t.priority) : 'medium';
    _category = t?.category ?? 'Maintenance';
    _frequency = t?.frequency ?? 'daily';
    _slaHours = t?.slaHours ?? 24;
    _active = t?.active ?? true;
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _interval.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() => _saving = true);
    try {
      final intervalNum = int.tryParse(_interval.text.trim()) ?? 1;
      final payload = <String, dynamic>{
        'title': _title.text.trim(),
        'description': _description.text.trim(),
        'campusId': _campusId,
        'assignedTo': _assignedTo,
        'priority': _priority,
        'category': _category,
        'frequency': _frequency,
        'interval': intervalNum < 1 ? 1 : intervalNum,
        'slaHours': _slaHours,
        'active': _active,
        'updatedAt': FieldValue.serverTimestamp(),
      };
      final col = FirebaseFirestore.instance.collection('task_templates');
      if (_isEditing) {
        await col.doc(widget.existing!.id).update(payload);
      } else {
        payload['startDate'] = FieldValue.serverTimestamp();
        payload['createdBy'] = FirebaseAuth.instance.currentUser?.uid ?? '';
        payload['createdAt'] = FieldValue.serverTimestamp();
        await col.add(payload);
      }
      if (mounted) Navigator.pop(context);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not save template: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final campuses = ref.watch(campusesProvider).value ?? const <Campus>[];
    final users = ref.watch(usersProvider).value ?? const <AppUser>[];
    final activeUsers = users.where((u) => u.active).toList();

    if (_campusId.isEmpty && campuses.isNotEmpty) {
      _campusId = campuses.first.id;
    }
    if (_assignedTo.isEmpty && activeUsers.isNotEmpty) {
      _assignedTo = activeUsers.first.id;
    }

    return Padding(
      padding: EdgeInsets.only(
        left: 16,
        right: 16,
        top: 16,
        bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
      ),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                _isEditing ? 'Edit Template' : 'New Recurring Template',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Title'),
                validator: (v) =>
                    v == null || v.trim().isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 8),
              TextFormField(
                controller: _description,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: const ['daily', 'weekly', 'monthly']
                              .contains(_frequency)
                          ? _frequency
                          : 'daily',
                      decoration: const InputDecoration(labelText: 'Frequency'),
                      items: const [
                        DropdownMenuItem(value: 'daily', child: Text('Daily')),
                        DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                        DropdownMenuItem(
                          value: 'monthly',
                          child: Text('Monthly'),
                        ),
                      ],
                      onChanged: (v) =>
                          setState(() => _frequency = v ?? 'daily'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: TextFormField(
                      controller: _interval,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(labelText: 'Interval'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue:
                    campuses.any((c) => c.id == _campusId) ? _campusId : null,
                decoration: const InputDecoration(labelText: 'Campus'),
                items: campuses
                    .map(
                      (c) => DropdownMenuItem(
                        value: c.id,
                        child: Text(c.displayName),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _campusId = v ?? ''),
              ),
              const SizedBox(height: 8),
              DropdownButtonFormField<String>(
                initialValue: activeUsers.any((u) => u.id == _assignedTo)
                    ? _assignedTo
                    : null,
                decoration: const InputDecoration(labelText: 'Assignee'),
                items: activeUsers
                    .map(
                      (u) => DropdownMenuItem(
                        value: u.id,
                        child: Text(u.displayName),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => _assignedTo = v ?? ''),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _priority,
                      decoration: const InputDecoration(labelText: 'Priority'),
                      items: const [
                        DropdownMenuItem(value: 'low', child: Text('Low')),
                        DropdownMenuItem(value: 'medium', child: Text('Medium')),
                        DropdownMenuItem(value: 'high', child: Text('High')),
                        DropdownMenuItem(
                          value: 'critical',
                          child: Text('Critical'),
                        ),
                      ],
                      onChanged: (v) =>
                          setState(() => _priority = v ?? 'medium'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _category,
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: const [
                        'Maintenance',
                        'Network',
                        'Hardware',
                        'Software',
                        'CCTV',
                        'Printer',
                        'Server',
                        'Other',
                      ]
                          .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                          .toList(),
                      onChanged: (v) =>
                          setState(() => _category = v ?? 'Maintenance'),
                    ),
                  ),
                ],
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Template active'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
              const SizedBox(height: 8),
              FilledButton(
                onPressed: _saving ? null : _save,
                child: _saving
                    ? const SizedBox(
                        height: 20,
                        width: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(_isEditing ? 'Save Template' : 'Create Template'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
