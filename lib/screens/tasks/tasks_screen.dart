import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/audit_service.dart';
import '../../core/constants/app_colors.dart';
import '../../core/enums/user_role.dart';
import '../../core/models.dart';
import '../../core/providers.dart';
import '../../core/utils/permission_checker.dart';
import '../../features/notifications/notifications_screen.dart';
import '../../features/tasks/task_create_sheet.dart';
import '../../widgets/common/empty_state_widget.dart';
import '../../widgets/common/error_state_widget.dart';
import '../../widgets/common/loading_shimmer.dart';
import '../../widgets/common/sync_status_indicator.dart';

class TasksScreen extends ConsumerStatefulWidget {
  const TasksScreen({super.key});

  @override
  ConsumerState<TasksScreen> createState() => _TasksScreenState();
}

class _TasksScreenState extends ConsumerState<TasksScreen> {
  String _search = '';
  String _filter = 'All';
  bool _showCalendar = false;
  bool _showKanban = false;

  final List<String> _filterChips = const [
    'All',
    'My Tasks',
    'Created by me',
    'Overdue',
    'Blocked',
    'Pending Review',
  ];

  @override
  Widget build(BuildContext context) {
    final userAsync = ref.watch(appUserProvider);
    final tasksAsync = ref.watch(tasksProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('Tasks'),
        actions: [
          const SyncStatusIndicator(),
          IconButton(
            tooltip: 'Notifications',
            icon: const Icon(Icons.notifications_outlined),
            onPressed: () => Navigator.push(
              context,
              MaterialPageRoute<void>(
                builder: (_) => const NotificationsScreen(),
              ),
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(Icons.filter_list_outlined),
            onSelected: (value) {
              if (value == 'calendar') {
                setState(() {
                  _showCalendar = !_showCalendar;
                  _showKanban = false;
                });
              } else if (value == 'kanban') {
                setState(() {
                  _showKanban = !_showKanban;
                  _showCalendar = false;
                });
              } else {
                _openFilterSheet();
              }
            },
            itemBuilder: (context) => [
              const PopupMenuItem(
                value: 'calendar',
                child: Row(
                  children: [
                    Icon(Icons.calendar_today_outlined, size: 18),
                    SizedBox(width: 8),
                    Text('Calendar View'),
                  ],
                ),
              ),
              const PopupMenuItem(
                value: 'kanban',
                child: Row(
                  children: [
                    Icon(Icons.view_kanban_outlined, size: 18),
                    SizedBox(width: 8),
                    Text('Kanban Board'),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(
                value: 'filter',
                child: Row(
                  children: [
                    Icon(Icons.tune_outlined, size: 18),
                    SizedBox(width: 8),
                    Text('Filter...'),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      body: userAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (error, _) => ErrorStateWidget(
          message: error.toString(),
          onRetry: () => ref.invalidate(appUserProvider),
        ),
        data: (user) {
          if (user == null) {
            return const Center(child: Text('No user profile found.'));
          }

          return Column(
            children: [
              const OfflineBanner(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: TextField(
                  decoration: InputDecoration(
                    hintText: 'Search tasks, categories, assignees...',
                    prefixIcon: const Icon(Icons.search_outlined),
                    filled: true,
                    fillColor: Colors.white,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 12,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(12),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  onChanged: (value) =>
                      setState(() => _search = value.toLowerCase()),
                ),
              ),
              SizedBox(
                height: 40,
                child: ListView.builder(
                  scrollDirection: Axis.horizontal,
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  itemCount: _filterChips.length,
                  itemBuilder: (context, index) {
                    final chip = _filterChips[index];
                    final isSelected = _filter == chip;
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(
                          chip,
                          style: TextStyle(
                            color: isSelected ? Colors.white : null,
                            fontWeight: isSelected ? FontWeight.w600 : null,
                            fontSize: 13,
                          ),
                        ),
                        selected: isSelected,
                        onSelected: (_) => setState(() => _filter = chip),
                        checkmarkColor: Colors.white,
                        backgroundColor: Colors.white,
                        selectedColor: AppColors.primary,
                      ),
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
              Expanded(
                child: tasksAsync.when(
                  loading: () =>
                      const ShimmerList(count: 5, child: TaskCardShimmer()),
                  error: (error, _) => ErrorStateWidget(
                    message: error.toString(),
                    onRetry: () => ref.invalidate(tasksProvider),
                  ),
                  data: (tasks) {
                    final visible = _filterTasks(tasks, user);
                    if (visible.isEmpty) {
                      return EmptyStateWidget(
                        icon: _showKanban
                            ? Icons.view_kanban_outlined
                            : _showCalendar
                            ? Icons.calendar_today_outlined
                            : Icons.inbox_outlined,
                        title: 'No tasks found',
                        subtitle: 'Try adjusting your filters or search.',
                        action: user.canCreateTasks
                            ? FilledButton.icon(
                                onPressed: () => _openCreateTask(context),
                                icon: const Icon(Icons.add),
                                label: const Text('Create Task'),
                              )
                            : null,
                      );
                    }

                    Widget card(TaskItem task) => _SimpleTaskCard(
                      task: task,
                      currentUserId: user.id,
                      userRole: user.role,
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute<void>(
                          builder: (_) => _TaskDetailScreen(
                            task: task,
                            currentUserId: user.id,
                            userRole: user.role,
                          ),
                        ),
                      ),
                      onEdit: user.canCreateTasks
                          ? () => _openEditTask(context, task)
                          : null,
                      onDelete: user.role.canDeleteAny
                          ? () => _deleteTask(context, task.id)
                          : null,
                      onStatusChanged: (status) =>
                          _updateTaskStatus(context, task, status),
                    );

                    if (_showCalendar || _showKanban) {
                      final groups = <String, List<TaskItem>>{};
                      if (_showKanban) {
                        for (final status in const [
                          'pending',
                          'in_progress',
                          'blocked',
                          'pending_review',
                          'completed',
                          'cancelled',
                        ]) {
                          groups[status] = [];
                        }
                      }
                      for (final task in visible) {
                        final date = task.dueDate;
                        final key = _showKanban
                            ? task.status
                            : DateFormat('yyyy-MM-dd').format(date);
                        (groups[key] ??= []).add(task);
                      }
                      final entries = groups.entries
                          .where((entry) => entry.value.isNotEmpty)
                          .toList();
                      return ListView.builder(
                        padding: const EdgeInsets.only(bottom: 88),
                        itemCount: entries.length,
                        itemBuilder: (context, index) {
                          final entry = entries[index];
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  20,
                                  16,
                                  20,
                                  4,
                                ),
                                child: Text(
                                  _showKanban
                                      ? '${entry.key.replaceAll('_', ' ')} (${entry.value.length})'
                                      : entry.key,
                                  style: Theme.of(context)
                                      .textTheme
                                      .titleMedium,
                                ),
                              ),
                              ...entry.value.map(card),
                            ],
                          );
                        },
                      );
                    }
                    return ListView.builder(
                      padding: const EdgeInsets.only(top: 8, bottom: 88),
                      itemCount: visible.length,
                      itemBuilder: (context, index) => card(visible[index]),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
      floatingActionButton: userAsync.when(
        data: (user) {
          if (user == null) return const SizedBox.shrink();
          return PermissionChecker.canCreateTasks(user.role)
              ? FloatingActionButton.extended(
                  onPressed: () => _openCreateTask(context),
                  icon: const Icon(Icons.add),
                  label: const Text('New task'),
                )
              : const SizedBox.shrink();
        },
        loading: () => const SizedBox.shrink(),
        error: (_, __) => const SizedBox.shrink(),
      ),
    );
  }

  List<TaskItem> _filterTasks(List<TaskItem> tasks, AppUser user) {
    var result = tasks.where((task) {
      if (!user.role.canViewAllTasks && task.assignedTo != user.id) {
        return false;
      }

      if (_search.isNotEmpty) {
        final search = _search;
        if (!task.title.toLowerCase().contains(search) &&
            !(task.assignedToName ?? '').toLowerCase().contains(search) &&
            !task.description.toLowerCase().contains(search) &&
            !task.category.toLowerCase().contains(search)) {
          return false;
        }
      }

      switch (_filter) {
        case 'My Tasks':
          return task.assignedTo == user.id;
        case 'Created by me':
          return task.createdBy == user.id;
        case 'Overdue':
          return task.status != 'completed' &&
              task.dueDate.isBefore(DateTime.now());
        case 'Blocked':
          return task.status == 'blocked';
        case 'Pending Review':
          return task.status == 'pending_review';
        case 'All':
        default:
          return true;
      }
    }).toList();

    result.sort((a, b) => a.dueDate.compareTo(b.dueDate));
    return result;
  }

  void _openFilterSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const ListTile(title: Text('Task filters')),
            for (final filter in _filterChips)
              ListTile(
                title: Text(filter),
                trailing: _filter == filter ? const Icon(Icons.check) : null,
                onTap: () {
                  setState(() => _filter = filter);
                  Navigator.pop(context);
                },
              ),
          ],
        ),
      ),
    );
  }

  void _openCreateTask(BuildContext context) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const _TaskCreateEditScreen()),
    );
  }

  void _openEditTask(BuildContext context, TaskItem task) {
    Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => _TaskCreateEditScreen(task)),
    );
  }

  Future<void> _deleteTask(BuildContext context, String taskId) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete Task'),
        content: const Text('Are you sure you want to delete this task?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed == true && context.mounted) {
      try {
        await FirebaseFirestore.instance
            .collection('tasks')
            .doc(taskId)
            .delete();
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(const SnackBar(content: Text('Task deleted')));
        }
      } catch (e) {
        if (context.mounted) {
          ScaffoldMessenger.of(context)
              .showSnackBar(SnackBar(content: Text('Error deleting task: $e')));
        }
      }
    }
  }

  Future<void> _updateTaskStatus(
    BuildContext context,
    TaskItem task,
    String newStatus,
  ) async {
    final reason = await _requestBlockedReason(context, task, newStatus);
    if (reason == null || !context.mounted) return;
    try {
      await _writeTaskStatus(task, newStatus, reason);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Task status updated to $newStatus')),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Error updating task: $e')));
      }
    }
  }
}

Future<String?> _requestBlockedReason(
  BuildContext context,
  TaskItem task,
  String status,
) async {
  if (status != 'blocked') return '';
  var reason = task.blockedReason;
  return showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Blocked reason'),
      content: TextFormField(
        initialValue: reason,
        maxLines: 3,
        decoration: const InputDecoration(hintText: 'Explain the blocker'),
        onChanged: (value) => reason = value,
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(ctx),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            if (reason.trim().isNotEmpty) Navigator.pop(ctx, reason.trim());
          },
          child: const Text('Save'),
        ),
      ],
    ),
  );
}

Future<void> _writeTaskStatus(
  TaskItem task,
  String status,
  String reason,
) async {
  final updates = <String, dynamic>{
    'status': status,
    'blockedReason': reason,
    'updatedAt': FieldValue.serverTimestamp(),
  };
  if (status == 'in_progress' && task.startedAt == null) {
    updates['startedAt'] = FieldValue.serverTimestamp();
  }
  if (status == 'completed') {
    updates['completedAt'] = FieldValue.serverTimestamp();
  } else if (task.completedAt != null) {
    updates['completedAt'] = null;
  }
  await FirebaseFirestore.instance
      .collection('tasks')
      .doc(task.id)
      .update(updates);
  await AuditService.log(
    action: 'update',
    resource: 'tasks',
    resourceId: task.id,
    targetName: task.title,
    description: 'Changed status to $status',
  );
}

class _SimpleTaskCard extends ConsumerWidget {
  final TaskItem task;
  final String currentUserId;
  final UserRole userRole;
  final VoidCallback? onTap;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final void Function(String)? onStatusChanged;

  const _SimpleTaskCard({
    required this.task,
    required this.currentUserId,
    required this.userRole,
    this.onTap,
    this.onEdit,
    this.onDelete,
    this.onStatusChanged,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Card(
      margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      color: Colors.white,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      task.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (userRole == UserRole.superAdmin ||
                      userRole == UserRole.admin) ...[
                    IconButton(
                      icon: const Icon(Icons.edit_outlined),
                      tooltip: 'Edit',
                      onPressed: onEdit,
                      iconSize: 20,
                    ),
                    IconButton(
                      icon: const Icon(Icons.delete_outlined),
                      tooltip: 'Delete',
                      onPressed: onDelete,
                      iconSize: 20,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 4),
              Text(
                '${task.category} \u2022 ${task.priority} \u2022 ${task.campusName ?? task.campusId}',
                style: const TextStyle(color: Colors.grey, fontSize: 12),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  CircleAvatar(
                    radius: 10,
                    child: Text(
                      (task.assignedToName ?? '').isNotEmpty
                          ? task.assignedToName!.substring(0, 1)
                          : '?',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Assigned to: ${task.assignedToName ?? ''}',
                    style: const TextStyle(color: Colors.grey, fontSize: 12),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                task.description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                children: [
                  _StatusChip(status: task.status),
                  _DueDateChip(dueDate: task.dueDate),
                  _SlaChip(slaDeadline: task.slaDeadline),
                ],
              ),
              if (task.status == 'blocked' &&
                  (task.blockedReason ?? '').isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    'Blocked: ${task.blockedReason}',
                    style: const TextStyle(color: Colors.red, fontSize: 12),
                  ),
                ),
              const SizedBox(height: 10),
              Row(
                children: [
                  TextButton.icon(
                    icon: const Icon(Icons.comment_outlined, size: 16),
                    label: const Text('Comment'),
                    onPressed: onTap,
                  ),
                  const Spacer(),
                  if (userRole.canCreateTasks)
                    DropdownButton<String>(
                      value: task.status,
                      items:
                          [
                                'pending',
                                'in_progress',
                                'blocked',
                                'pending_review',
                                'completed',
                                'cancelled',
                              ]
                              .map(
                                (s) =>
                                    DropdownMenuItem(value: s, child: Text(s)),
                              )
                              .toList(),
                      onChanged: onStatusChanged != null
                          ? (s) => onStatusChanged!(s!)
                          : null,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final String status;
  const _StatusChip({required this.status});
  @override
  Widget build(BuildContext context) {
    final color = switch (status.toLowerCase()) {
      'pending' => Colors.amber,
      'in_progress' => Colors.blue,
      'completed' => Colors.green,
      'blocked' => Colors.red,
      'pending_review' => Colors.purple,
      _ => Colors.grey,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        border: Border.all(color: color.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        status[0].toUpperCase() + status.substring(1),
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _DueDateChip extends StatelessWidget {
  final DateTime dueDate;
  const _DueDateChip({required this.dueDate});
  @override
  Widget build(BuildContext context) {
    final isOverdue = dueDate.isBefore(DateTime.now());
    final color = isOverdue ? Colors.red : Colors.grey;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        border: Border.all(color: color.withValues(alpha: 0.3)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Text(
        '${dueDate.day}/${dueDate.month}',
        style: TextStyle(
          color: color,
          fontSize: 11,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _SlaChip extends StatefulWidget {
  final DateTime slaDeadline;
  const _SlaChip({required this.slaDeadline});
  @override
  State<_SlaChip> createState() => _SlaChipState();
}

class _SlaChipState extends State<_SlaChip> {
  late Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) => setState(() {}));
  }

  @override
  Widget build(BuildContext context) {
    final remaining = widget.slaDeadline.difference(DateTime.now());
    final isBreached = remaining.isNegative;
    final color = isBreached
        ? const Color(0xFFD32F2F)
        : const Color(0xFF1976D2);
    final label = remaining.isNegative
        ? 'BREACHED ${remaining.abs().inHours}h ago'
        : '${remaining.inHours}h ${remaining.inMinutes % 60}m left';

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        border: Border.all(color: color.withValues(alpha: 0.4)),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            isBreached ? Icons.warning : Icons.timer_outlined,
            size: 12,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: TextStyle(
              color: color,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }
}

class _TaskFilterSheet extends ConsumerWidget {
  const _TaskFilterSheet();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Task Filters', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          const Text(
            'Use the filter chips at the top of the Tasks list to filter by All, My Tasks, Created by me, Overdue, Blocked, or Pending Review.',
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _TaskCreateEditScreen extends StatelessWidget {
  final TaskItem? task;
  const _TaskCreateEditScreen([this.task]);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text(task == null ? 'Create Task' : 'Edit Task')),
      body: SingleChildScrollView(child: TaskCreateSheet(task: task)),
    );
  }
}

class _TaskDetailScreen extends ConsumerStatefulWidget {
  final TaskItem task;
  final String currentUserId;
  final UserRole userRole;

  const _TaskDetailScreen({
    required this.task,
    required this.currentUserId,
    required this.userRole,
  });

  @override
  ConsumerState<_TaskDetailScreen> createState() => _TaskDetailScreenState();
}

class _TaskDetailScreenState extends ConsumerState<_TaskDetailScreen> {
  final _commentController = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _updateStatus(TaskItem task, String newStatus) async {
    final reason = await _requestBlockedReason(context, task, newStatus);
    if (reason == null || !mounted) return;
    try {
      await _writeTaskStatus(task, newStatus, reason);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not update task: $e')));
      }
    }
  }

  Future<void> _deleteTask(TaskItem task) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete Task?'),
        content: Text('Are you sure you want to delete "${task.title}"?'),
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
    await FirebaseFirestore.instance.collection('tasks').doc(task.id).delete();
    await AuditService.log(
      action: 'delete',
      resource: 'tasks',
      resourceId: task.id,
      targetName: task.title,
      description: 'Deleted task "${task.title}"',
    );
    if (mounted) Navigator.pop(context);
  }

  Future<void> _sendComment(TaskItem task) async {
    final text = _commentController.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      final user = ref.read(appUserProvider).value;
      await FirebaseFirestore.instance
          .collection('tasks')
          .doc(task.id)
          .collection('comments')
          .add({
            'userId': FirebaseAuth.instance.currentUser?.uid ?? '',
            'userName': user?.displayName ?? 'User',
            'text': text,
            'createdAt': FieldValue.serverTimestamp(),
          });
      if (mounted) _commentController.clear();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not send comment: $e')));
      }
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tasks = ref.watch(tasksProvider).value ?? const <TaskItem>[];
    final task =
        tasks.where((t) => t.id == widget.task.id).firstOrNull ?? widget.task;
    final users = ref.watch(usersProvider).value ?? const <AppUser>[];
    final campuses = ref.watch(campusesProvider).value ?? const <Campus>[];
    final assignee =
        users.where((u) => u.id == task.assignedTo).firstOrNull?.displayName ??
        (task.assignedToName?.isNotEmpty == true
            ? task.assignedToName!
            : 'Unassigned');
    final campus =
        campuses.where((c) => c.id == task.campusId).firstOrNull?.displayName ??
        (task.campusName?.isNotEmpty == true
            ? task.campusName!
            : task.campusId);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Task Details'),
        actions: [
          IconButton(
            tooltip: 'Edit task',
            icon: const Icon(Icons.edit_outlined),
            onPressed: () => showModalBottomSheet<void>(
              context: context,
              isScrollControlled: true,
              builder: (_) => TaskCreateSheet(task: task),
            ),
          ),
          IconButton(
            tooltip: 'Delete task',
            icon: const Icon(Icons.delete_outline),
            onPressed: () => _deleteTask(task),
          ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Text(
                  task.title,
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
                const SizedBox(height: 8),
                if (task.description.isNotEmpty) ...[
                  Text(task.description),
                  const SizedBox(height: 12),
                ],
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Chip(label: Text('Status: ${task.status}')),
                    Chip(label: Text('Priority: ${task.priority}')),
                    Chip(label: Text('Category: ${task.category}')),
                  ],
                ),
                const SizedBox(height: 12),
                Card(
                  child: Column(
                    children: [
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.person_outline),
                        title: const Text('Assigned to'),
                        subtitle: Text(assignee),
                      ),
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.location_on_outlined),
                        title: const Text('Campus'),
                        subtitle: Text(campus),
                      ),
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.calendar_today_outlined),
                        title: const Text('Due date'),
                        subtitle: Text(
                          DateFormat('yyyy-MM-dd').format(task.dueDate),
                        ),
                      ),
                    ],
                  ),
                ),
                if (task.blockedReason.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Card(
                    color: Theme.of(context).colorScheme.errorContainer,
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        'Blocked reason: ${task.blockedReason}',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onErrorContainer,
                        ),
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final s in const [
                      ('pending', 'Pending'),
                      ('in_progress', 'In Progress'),
                      ('completed', 'Completed'),
                      ('pending_review', 'Pending review'),
                      ('blocked', 'Blocked'),
                    ])
                      ChoiceChip(
                        label: Text(s.$2),
                        selected: normalizeStatus(task.status) == s.$1,
                        onSelected: (_) => _updateStatus(task, s.$1),
                      ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Comments',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                  stream: FirebaseFirestore.instance
                      .collection('tasks')
                      .doc(task.id)
                      .collection('comments')
                      .orderBy('createdAt', descending: false)
                      .snapshots(),
                  builder: (context, snapshot) {
                    if (snapshot.hasError) {
                      return Text('Could not load comments: ${snapshot.error}');
                    }
                    if (snapshot.connectionState == ConnectionState.waiting) {
                      return const Center(child: CircularProgressIndicator());
                    }
                    final docs = snapshot.data?.docs ?? const [];
                    if (docs.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: Text('No comments yet.'),
                      );
                    }
                    return Column(
                      children: docs.map((d) {
                        final data = d.data();
                        final author = (data['userName'] ?? 'Team Member')
                            .toString();
                        final text = (data['text'] ?? '').toString();
                        final uid = (data['userId'] ?? '').toString();
                        return Card(
                          child: ListTile(
                            title: Text(author),
                            subtitle: Text(text),
                            trailing:
                                (uid == widget.currentUserId ||
                                    widget.userRole.isAdmin)
                                ? IconButton(
                                    icon: const Icon(Icons.delete_outline),
                                    onPressed: () => d.reference.delete(),
                                  )
                                : null,
                          ),
                        );
                      }).toList(),
                    );
                  },
                ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _commentController,
                      decoration: const InputDecoration(
                        hintText: 'Add a comment...',
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filled(
                    onPressed: _sending ? null : () => _sendComment(task),
                    icon: const Icon(Icons.send),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class OfflineBanner extends ConsumerWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return StreamBuilder<List<ConnectivityResult>>(
      stream: Connectivity().onConnectivityChanged,
      builder: (context, snapshot) {
        final results = snapshot.data ?? <ConnectivityResult>[];
        final isOffline =
            results.isNotEmpty &&
            results.every((r) => r == ConnectivityResult.none);
        return AnimatedContainer(
          duration: const Duration(milliseconds: 300),
          height: isOffline ? 36 : 0,
          color: Colors.orange,
          child: isOffline
              ? const Center(
                  child: Text(
                    '\u26a0 Offline \u2014 Showing cached data',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                )
              : null,
        );
      },
    );
  }
}
