import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/models.dart';
import '../../core/providers.dart';

/// Notifications center synced with Firestore `notifications` collection
/// (supports both web `read` and mobile `isRead` flags).
class NotificationsScreen extends ConsumerWidget {
  const NotificationsScreen({super.key});

  Future<void> _markAllRead(List<NotificationItem> items) async {
    final batch = FirebaseFirestore.instance.batch();
    for (final item in items.where((n) => !n.isRead)) {
      final ref = FirebaseFirestore.instance
          .collection('notifications')
          .doc(item.id);
      batch.update(ref, {'isRead': true, 'read': true});
    }
    await batch.commit();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifsAsync = ref.watch(notificationsProvider);
    final items = notifsAsync.value ?? const <NotificationItem>[];
    final unread = items.where((n) => !n.isRead).length;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          unread > 0 ? 'Notifications ($unread)' : 'Notifications',
        ),
        actions: [
          if (unread > 0)
            TextButton(
              onPressed: () => _markAllRead(items),
              child: const Text('Mark all read'),
            ),
        ],
      ),
      body: notifsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('Error: $e')),
        data: (list) {
          if (list.isEmpty) {
            return const Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(Icons.notifications_none, size: 56),
                  SizedBox(height: 12),
                  Text('You are all caught up!'),
                ],
              ),
            );
          }
          return ListView.separated(
            padding: const EdgeInsets.all(12),
            itemCount: list.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, i) {
              final n = list[i];
              return Card(
                color: n.isRead
                    ? null
                    : Theme.of(context)
                        .colorScheme
                        .primaryContainer
                        .withValues(alpha: 0.35),
                child: ListTile(
                  leading: Icon(
                    n.isRead
                        ? Icons.notifications_outlined
                        : Icons.notifications_active,
                    color: n.isRead
                        ? null
                        : Theme.of(context).colorScheme.primary,
                  ),
                  title: Text(
                    n.title.isNotEmpty ? n.title : 'Notification',
                    style: TextStyle(
                      fontWeight:
                          n.isRead ? FontWeight.normal : FontWeight.bold,
                    ),
                  ),
                  subtitle: Text(
                    '${n.body}\n${DateFormat('yyyy-MM-dd HH:mm').format(n.createdAt)}',
                  ),
                  isThreeLine: true,
                  onTap: () {
                    if (!n.isRead) {
                      FirebaseFirestore.instance
                          .collection('notifications')
                          .doc(n.id)
                          .update({'isRead': true, 'read': true});
                    }
                  },
                ),
              );
            },
          );
        },
      ),
    );
  }
}
