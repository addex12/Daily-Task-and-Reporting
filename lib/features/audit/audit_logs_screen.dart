import 'dart:typed_data';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/audit_service.dart';
import '../../core/export_utils.dart';
import '../../core/models.dart';
import '../../core/providers.dart';

class AuditLogsScreen extends ConsumerStatefulWidget {
  const AuditLogsScreen({super.key});
  @override
  ConsumerState<AuditLogsScreen> createState() => _AuditLogsScreenState();
}

class _AuditLogsScreenState extends ConsumerState<AuditLogsScreen> {
  String _search = '';
  String _action = 'all';
  String _resource = 'all';

  List<AuditLog> _filter(List<AuditLog> logs) {
    return logs.where((l) {
      if (_action != 'all' && l.action != _action) return false;
      if (_resource != 'all' && l.targetType != _resource) return false;
      if (_search.isNotEmpty) {
        final hay = '${l.actorName} ${l.actorEmail} ${l.action} ${l.targetType} ${l.targetName} ${l.description}'.toLowerCase();
        if (!hay.contains(_search.toLowerCase())) return false;
      }
      return true;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    final logsAsync = ref.watch(auditLogsProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('System audit logs'),
        actions: [
          IconButton(
            tooltip: 'Export CSV',
            icon: const Icon(Icons.file_download_outlined),
            onPressed: () async {
              final filtered = _filter(logsAsync.value ?? const []);
              final rows = <List<dynamic>>[
                ['Timestamp', 'Actor Name', 'Actor Email', 'Actor Role', 'Action', 'Resource', 'Resource ID', 'Target', 'Description', 'Details'],
                for (final l in filtered)
                  [
                    l.timestamp.toIso8601String(),
                    l.actorName,
                    l.actorEmail,
                    l.actorRole,
                    l.action,
                    l.targetType,
                    l.targetId,
                    l.targetName,
                    l.description,
                    l.details.toString(),
                  ],
              ];
              final csv = rows.map((r) => r.map(csvCell).join(',')).join('\n');
              await SharePlus.instance.share(ShareParams(
                files: [XFile.fromData(Uint8List.fromList(csv.codeUnits), name: 'audit-logs.csv', mimeType: 'text/csv')],
                subject: 'Audit logs',
              ));
              await AuditService.log(action: 'export', resource: 'audit', targetName: 'Audit logs CSV', description: 'Exported ${filtered.length} audit logs');
            },
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(10),
            child: TextField(
              decoration: const InputDecoration(prefixIcon: Icon(Icons.search), hintText: 'Actor, action, target...'),
              onChanged: (v) => setState(() => _search = v.trim()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10),
            child: Row(
              children: [
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('action-$_action'),
                    initialValue: _action,
                    decoration: const InputDecoration(labelText: 'Action'),
                    items: const [
                      DropdownMenuItem(value: 'all', child: Text('All actions')),
                      DropdownMenuItem(value: 'login', child: Text('Login')),
                      DropdownMenuItem(value: 'logout', child: Text('Logout')),
                      DropdownMenuItem(value: 'create', child: Text('Create')),
                      DropdownMenuItem(value: 'update', child: Text('Update')),
                      DropdownMenuItem(value: 'delete', child: Text('Delete')),
                      DropdownMenuItem(value: 'export', child: Text('Export')),
                      DropdownMenuItem(value: 'approve', child: Text('Approve')),
                    ],
                    onChanged: (v) => setState(() => _action = v ?? 'all'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: DropdownButtonFormField<String>(
                    key: ValueKey('resource-$_resource'),
                    initialValue: _resource,
                    decoration: const InputDecoration(labelText: 'Resource'),
                    items: const [
                      DropdownMenuItem(value: 'all', child: Text('All resources')),
                      DropdownMenuItem(value: 'authentication', child: Text('Authentication')),
                      DropdownMenuItem(value: 'users', child: Text('Users')),
                      DropdownMenuItem(value: 'tasks', child: Text('Tasks')),
                      DropdownMenuItem(value: 'reports', child: Text('Reports')),
                      DropdownMenuItem(value: 'management_reports', child: Text('Management reports')),
                      DropdownMenuItem(value: 'kpi', child: Text('KPI')),
                      DropdownMenuItem(value: 'system', child: Text('System')),
                    ],
                    onChanged: (v) => setState(() => _resource = v ?? 'all'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Expanded(
            child: logsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (e, _) => Center(child: Text('Error: $e')),
              data: (logs) {
                final filtered = _filter(logs);
                if (filtered.isEmpty) return const Center(child: Text('No audit logs found'));
                final today = DateTime.now();
                final todayCount = logs.where((l) => l.timestamp.year == today.year && l.timestamp.month == today.month && l.timestamp.day == today.day).length;
                final actors = logs.map((l) => l.actorId.isNotEmpty ? l.actorId : l.actorEmail).where((e) => e.isNotEmpty).toSet().length;
                return ListView(
                  padding: const EdgeInsets.all(10),
                  children: [
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Text('Total events: ${logs.length} · Today: $todayCount · Actors: $actors · Showing: ${filtered.length}'),
                      ),
                    ),
                    ...filtered.map((l) {
                      final target = l.targetName.isNotEmpty ? l.targetName : (l.targetId.isNotEmpty ? '${l.targetType} #${l.targetId}' : l.targetType);
                      return Card(
                        child: ListTile(
                          leading: CircleAvatar(child: Icon(_icon(l.action))),
                          title: Text('${l.action.toUpperCase()} • ${l.targetType}'),
                          subtitle: Text('${l.actorName} (${l.actorEmail}) · ${l.actorRole}\nTarget: $target\n${l.description}\n${DateFormat('yyyy-MM-dd HH:mm:ss').format(l.timestamp)}'),
                          isThreeLine: true,
                        ),
                      );
                    }),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  IconData _icon(String action) {
    switch (action) {
      case 'login':
        return Icons.login;
      case 'logout':
        return Icons.logout;
      case 'create':
        return Icons.add_circle_outline;
      case 'update':
        return Icons.edit_outlined;
      case 'delete':
        return Icons.delete_outline;
      case 'export':
        return Icons.file_download_outlined;
      case 'approve':
        return Icons.verified_outlined;
      default:
        return Icons.history;
    }
  }
}
