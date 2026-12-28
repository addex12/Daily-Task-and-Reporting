import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audit_service.dart';
import '../../core/models.dart';
import '../../core/providers.dart';

/// Bottom sheet for creating a new task or editing an existing [TaskItem].
class TaskCreateSheet extends ConsumerStatefulWidget {
  const TaskCreateSheet({super.key, this.task});

  final TaskItem? task;

  @override
  ConsumerState<TaskCreateSheet> createState() => _TaskCreateSheetState();
}

class _TaskCreateSheetState extends ConsumerState<TaskCreateSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _title;
  late final TextEditingController _description;
  late final TextEditingController _blockedReason;
  late String _campusId;
  late String _assignedTo;
  late String _priority;
  late String _category;
  late String _status;
  late DateTime _dueDate;
  late String _projectId;
  late int _slaHours;
  bool _saving = false;

  bool get _isEditing => widget.task != null;

  @override
  void initState() {
    super.initState();
    final t = widget.task;
    _title = TextEditingController(text: t?.title ?? '');
    _description = TextEditingController(text: t?.description ?? '');
    _blockedReason = TextEditingController(text: t?.blockedReason ?? '');
    _campusId = t?.campusId ?? '';
    _assignedTo = t?.assignedTo ?? '';
    _priority = t != null ? normalizePriority(t.priority) : 'medium';
    _category = t?.category ?? 'Other';
    _status = t != null ? normalizeStatus(t.status) : 'pending';
    _dueDate = t?.dueDate ?? DateTime.now().add(const Duration(days: 1));
    _projectId = t?.projectId ?? '';
    _slaHours = t?.slaHours ?? 24;
  }

  @override
  void dispose() {
    _title.dispose();
    _description.dispose();
    _blockedReason.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!_formKey.currentState!.validate()) return;
    if (_campusId.isEmpty || _assignedTo.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select campus and assignee')),
      );
      return;
    }
    if (_status == 'blocked' && _blockedReason.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please provide a blocked reason')),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final currentUser = ref.read(appUserProvider).value;
      final users = ref.read(usersProvider).value ?? const <AppUser>[];
      final campuses = ref.read(campusesProvider).value ?? const <Campus>[];
      final assignee = users.where((u) => u.id == _assignedTo).firstOrNull;
      final campus = campuses.where((c) => c.id == _campusId).firstOrNull;
      final slaDeadline = _dueDate.add(Duration(hours: _slaHours));
      final tasksRef = FirebaseFirestore.instance.collection('tasks');

      final payload = <String, dynamic>{
        'title': _title.text.trim(),
        'description': _description.text.trim(),
        'campusId': _campusId,
        'campusName': campus?.displayName ?? '',
        'assignedTo': _assignedTo,
        'assignedToName': assignee?.displayName ?? '',
        'priority': _priority,
        'category': _category,
        'status': _status,
        'dueDate': Timestamp.fromDate(_dueDate),
        'slaDeadline': Timestamp.fromDate(slaDeadline),
        'slaHours': _slaHours,
        'updatedAt': FieldValue.serverTimestamp(),
        'blockedReason': _status == 'blocked' ? _blockedReason.text.trim() : '',
        'projectId': _projectId,
      };

      if (_isEditing) {
        final existing = widget.task!;
        if (_status == 'in_progress' && existing.startedAt == null) {
          payload['startedAt'] = FieldValue.serverTimestamp();
        }
        if (_status == 'completed' && existing.completedAt == null) {
          payload['completedAt'] = FieldValue.serverTimestamp();
        }
        await tasksRef.doc(existing.id).update(payload);
        await AuditService.log(
          action: 'update',
          resource: 'tasks',
          resourceId: existing.id,
          targetName: _title.text.trim(),
          description: 'Updated task "${_title.text.trim()}"',
        );
      } else {
        final uid = FirebaseAuth.instance.currentUser?.uid ?? '';
        payload['createdBy'] = uid;
        payload['createdByName'] = currentUser?.displayName ?? '';
        payload['assignedBy'] = uid;
        payload['assignedByName'] = currentUser?.displayName ?? '';
        payload['createdAt'] = FieldValue.serverTimestamp();
        payload['startedAt'] =
            _status == 'in_progress' ? FieldValue.serverTimestamp() : null;
        payload['completedAt'] =
            _status == 'completed' ? FieldValue.serverTimestamp() : null;
        final doc = await tasksRef.add(payload);
        await AuditService.log(
          action: 'create',
          resource: 'tasks',
          resourceId: doc.id,
          targetName: _title.text.trim(),
          description: 'Created task "${_title.text.trim()}"',
        );
      }

      if (mounted) {
        Navigator.pop(context);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(_isEditing ? 'Task updated' : 'Task created'),
          ),
        );
      }
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not save task: $error')));
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final campuses = ref.watch(campusesProvider).value ?? const <Campus>[];
    final users = ref.watch(usersProvider).value ?? const <AppUser>[];
    final currentUser = ref.watch(appUserProvider).value;
    final assignees = users.where((user) => user.active).toList();
    final projects = ref.watch(projectsProvider).value ?? const <ProjectItem>[];

    if (_campusId.isEmpty && campuses.isNotEmpty) {
      final preferred = currentUser?.campusId ?? '';
      _campusId = campuses.any((c) => c.id == preferred)
          ? preferred
          : campuses.first.id;
    }
    if (_assignedTo.isEmpty && assignees.isNotEmpty) {
      final uid = currentUser?.id ?? '';
      _assignedTo =
          assignees.any((u) => u.id == uid) ? uid : assignees.first.id;
    }

    final validCampus = campuses.any((c) => c.id == _campusId);
    final validAssignee = assignees.any((u) => u.id == _assignedTo);
    final validProject = projects.any((p) => p.id == _projectId);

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
                _isEditing ? 'Edit Task' : 'Create Task',
                style: Theme.of(context).textTheme.titleLarge,
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _title,
                decoration: const InputDecoration(labelText: 'Title'),
                validator: (value) =>
                    value == null || value.trim().isEmpty ? 'Required' : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _description,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: validCampus ? _campusId : null,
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
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: validAssignee ? _assignedTo : null,
                decoration: const InputDecoration(labelText: 'Assigned to'),
                items: assignees
                    .map(
                      (user) => DropdownMenuItem(
                        value: user.id,
                        child: Text(
                          '${user.displayName} (${user.role.shortTitle})',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setState(() => _assignedTo = value ?? ''),
              ),
              const SizedBox(height: 12),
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
                          child: Text('Critical / Urgent'),
                        ),
                      ],
                      onChanged: (value) =>
                          setState(() => _priority = value ?? 'medium'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: _category,
                      decoration: const InputDecoration(labelText: 'Category'),
                      items: const [
                        'Network',
                        'Hardware',
                        'Software',
                        'CCTV',
                        'Printer',
                        'Server',
                        'Other',
                      ]
                          .map(
                            (value) => DropdownMenuItem(
                              value: value,
                              child: Text(value),
                            ),
                          )
                          .toList(),
                      onChanged: (value) =>
                          setState(() => _category = value ?? 'Other'),
                    ),
                  ),
                ],
              ),
              if (_isEditing) ...[
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _status,
                  decoration: const InputDecoration(labelText: 'Status'),
                  items: const [
                    DropdownMenuItem(value: 'pending', child: Text('Pending')),
                    DropdownMenuItem(
                      value: 'in_progress',
                      child: Text('In Progress'),
                    ),
                    DropdownMenuItem(
                      value: 'completed',
                      child: Text('Completed'),
                    ),
                    DropdownMenuItem(value: 'blocked', child: Text('Blocked')),
                  ],
                  onChanged: (value) =>
                      setState(() => _status = value ?? 'pending'),
                ),
              ],
              if (_status == 'blocked') ...[
                const SizedBox(height: 12),
                TextFormField(
                  controller: _blockedReason,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Blocked reason',
                  ),
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                initialValue: validProject ? _projectId : '',
                decoration: const InputDecoration(
                  labelText: 'Project / maintenance program',
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('None')),
                  ...projects.map(
                    (project) => DropdownMenuItem(
                      value: project.id,
                      child: Text(project.name),
                    ),
                  ),
                ],
                onChanged: (value) => setState(() => _projectId = value ?? ''),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: const [4, 8, 24, 48, 72].contains(_slaHours)
                    ? _slaHours
                    : 24,
                decoration: const InputDecoration(labelText: 'SLA target'),
                items: const [
                  DropdownMenuItem(value: 4, child: Text('4 hours')),
                  DropdownMenuItem(value: 8, child: Text('8 hours')),
                  DropdownMenuItem(value: 24, child: Text('24 hours')),
                  DropdownMenuItem(value: 48, child: Text('48 hours')),
                  DropdownMenuItem(value: 72, child: Text('72 hours')),
                ],
                onChanged: (value) => setState(() => _slaHours = value ?? 24),
              ),
              const SizedBox(height: 12),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calendar_today),
                title: const Text('Due date'),
                subtitle: Text(ymd(_dueDate)),
                onTap: () async {
                  final date = await showDatePicker(
                    context: context,
                    initialDate: _dueDate,
                    firstDate: DateTime.now().subtract(
                      const Duration(days: 365),
                    ),
                    lastDate: DateTime.now().add(const Duration(days: 365)),
                  );
                  if (date != null) setState(() => _dueDate = date);
                },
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
                    : Text(_isEditing ? 'Save changes' : 'Create task'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
