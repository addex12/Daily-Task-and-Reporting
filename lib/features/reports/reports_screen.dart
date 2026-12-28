import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:csv/csv.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/models.dart';
import '../../core/providers.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});
  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  DateTime _filterDate = DateTime.now();
  bool _allDates = true;
  String _search = '';

  Future<void> _exportCsv(List<DailyReport> reports) async {
    final users = ref.read(usersProvider).value ?? const <AppUser>[];
    final campuses = ref.read(campusesProvider).value ?? const <Campus>[];
    final rows = <List<dynamic>>[
      [
        'Date',
        'Technician',
        'Campus',
        'Hours',
        'Extra work',
        'Issues',
        'Parts used',
        'Notes',
      ],
      for (final report in reports)
        [
          DateFormat('yyyy-MM-dd').format(report.date),
          users.where((u) => u.id == report.userId).firstOrNull?.name ??
              report.userId,
          campuses.where((c) => c.id == report.campusId).firstOrNull?.name ??
              report.campusId,
          report.hoursWorked,
          report.workDone,
          report.issues,
          report.partsUsed,
          report.notes,
        ],
    ];
    final csv = Csv().encode(rows);
    await SharePlus.instance.share(
      ShareParams(
        text: csv,
        subject: 'IT Daily Tasks report',
        title: 'Share CSV',
      ),
    );
  }

  Future<void> _exportPdf(List<DailyReport> reports) async {
    final users = ref.read(usersProvider).value ?? const <AppUser>[];
    final campuses = ref.read(campusesProvider).value ?? const <Campus>[];
    final document = pw.Document();
    document.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (context) => [
          pw.Header(
            level: 0,
            child: pw.Text(
              'IT Daily Reports',
              style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
            ),
          ),
          for (final report in reports)
            pw.Container(
              margin: const pw.EdgeInsets.only(bottom: 12),
              child: pw.Column(
                crossAxisAlignment: pw.CrossAxisAlignment.start,
                children: [
                  pw.Text(
                    '${DateFormat('yyyy-MM-dd').format(report.date)} - '
                    '${users.where((u) => u.id == report.userId).firstOrNull?.name ?? report.userId}',
                    style: pw.TextStyle(fontWeight: pw.FontWeight.bold),
                  ),
                  pw.Text(
                    'Campus: ${campuses.where((c) => c.id == report.campusId).firstOrNull?.name ?? report.campusId}',
                  ),
                  pw.Text('Hours: ${report.hoursWorked}'),
                  pw.Text('Extra work: ${report.workDone}'),
                  pw.Text('Issues: ${report.issues}'),
                  pw.Text('Parts used: ${report.partsUsed}'),
                  pw.Text('Notes: ${report.notes}'),
                ],
              ),
            ),
        ],
      ),
    );
    final bytes = await document.save();
    await Printing.sharePdf(bytes: bytes, filename: 'it-daily-reports.pdf');
  }

  @override
  Widget build(BuildContext context) {
    final reportsAsync = ref.watch(reportsProvider);
    final userAsync = ref.watch(appUserProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reports'),
        actions: [
          IconButton(
            tooltip: 'Refresh reports',
            onPressed: () {
              ref.invalidate(reportsProvider);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Reports refreshed')),
              );
            },
            icon: const Icon(Icons.refresh),
          ),
          IconButton(
            tooltip: 'Filter date',
            onPressed: () async {
              final date = await showDatePicker(
                context: context,
                initialDate: _filterDate,
                firstDate: DateTime(2020),
                lastDate: DateTime.now().add(const Duration(days: 365)),
              );
              if (date != null) {
                setState(() {
                  _filterDate = date;
                  _allDates = false;
                });
              }
            },
            icon: const Icon(Icons.calendar_month),
          ),
          reportsAsync.maybeWhen(
            data: (reports) => IconButton(
              tooltip: 'Export CSV',
              onPressed: reports.isEmpty ? null : () => _exportCsv(reports),
              icon: const Icon(Icons.table_view_outlined),
            ),
            orElse: () => const SizedBox.shrink(),
          ),
          reportsAsync.maybeWhen(
            data: (reports) => IconButton(
              tooltip: 'Export PDF',
              onPressed: reports.isEmpty ? null : () => _exportPdf(reports),
              icon: const Icon(Icons.picture_as_pdf_outlined),
            ),
            orElse: () => const SizedBox.shrink(),
          ),
        ],
      ),
      floatingActionButton: userAsync.when(
        data: (user) => user != null && user.active
            ? FloatingActionButton.extended(
                onPressed: () => showModalBottomSheet(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => const ReportSubmitSheet(),
                ),
                icon: const Icon(Icons.add),
                label: const Text('Submit report'),
              )
            : null,
        loading: () => null,
        error: (error, stackTrace) => null,
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            child: TextField(
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.search),
                hintText: 'Search issues or notes',
              ),
              onChanged: (value) =>
                  setState(() => _search = value.toLowerCase()),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('All dates'),
                  selected: _allDates,
                  onSelected: (_) => setState(() => _allDates = true),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text(DateFormat('yyyy-MM-dd').format(_filterDate)),
                  selected: !_allDates,
                  onSelected: (_) => setState(() => _allDates = false),
                ),
              ],
            ),
          ),
          Expanded(
            child: reportsAsync.when(
              loading: () => const Center(child: CircularProgressIndicator()),
              error: (error, _) => Center(child: Text('Error: $error')),
              data: (reports) {
                final visible = reports.where((report) {
                  final dateMatch = _allDates ||
                      (report.date.year == _filterDate.year &&
                          report.date.month == _filterDate.month &&
                          report.date.day == _filterDate.day);
                  final searchMatch =
                      _search.isEmpty ||
                      report.workDone.toLowerCase().contains(_search) ||
                      report.issues.toLowerCase().contains(_search) ||
                      report.notes.toLowerCase().contains(_search);
                  return dateMatch && searchMatch;
                }).toList();
                if (visible.isEmpty) {
                  return const Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.description_outlined, size: 56),
                        SizedBox(height: 12),
                        Text('No reports for this date'),
                      ],
                    ),
                  );
                }
                return ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                  itemCount: visible.length,
                  separatorBuilder: (context, index) =>
                      const SizedBox(height: 8),
                  itemBuilder: (context, index) =>
                      _ReportCard(report: visible[index]),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _ReportCard extends ConsumerWidget {
  const _ReportCard({required this.report});
  final DailyReport report;

  Future<void> _deleteReport(BuildContext context) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete report?'),
        content: Text(
          'Delete report for ${DateFormat('yyyy-MM-dd').format(report.date)}?',
        ),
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
        .collection('reports')
        .doc(report.id)
        .delete();
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final currentUser = ref.watch(appUserProvider).value;
    final users = ref.watch(usersProvider).value ?? const <AppUser>[];
    final campuses = ref.watch(campusesProvider).value ?? const <Campus>[];
    final name =
        users.where((u) => u.id == report.userId).firstOrNull?.displayName ??
        report.userId;
    final campus =
        campuses.where((c) => c.id == report.campusId).firstOrNull?.displayName ??
        report.campusId;
    final canModify = currentUser != null &&
        (currentUser.role.isAdmin || currentUser.id == report.userId);

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: Theme.of(context).textTheme.titleMedium),
                      Text(
                        '${DateFormat('yyyy-MM-dd').format(report.date)} • '
                        '$campus • ${report.hoursWorked} hours',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                if (canModify) ...[
                  IconButton(
                    tooltip: 'Edit report',
                    icon: const Icon(Icons.edit_outlined),
                    onPressed: () => showModalBottomSheet<void>(
                      context: context,
                      isScrollControlled: true,
                      builder: (_) => ReportSubmitSheet(existing: report),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Delete report',
                    icon: const Icon(Icons.delete_outline),
                    onPressed: () => _deleteReport(context),
                  ),
                ],
              ],
            ),
            const Divider(),
            if (report.workDone.isNotEmpty)
              Text('Work done: ${report.workDone}'),
            if (report.issues.isNotEmpty) Text('Issues: ${report.issues}'),
            if (report.partsUsed.isNotEmpty) Text('Parts: ${report.partsUsed}'),
            if (report.notes.isNotEmpty) Text('Notes: ${report.notes}'),
            const SizedBox(height: 4),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton.icon(
                onPressed: () => showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => ReportMessagesSheet(report: report),
                ),
                icon: const Icon(Icons.forum_outlined, size: 18),
                label: const Text('Messages'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class ReportMessagesSheet extends ConsumerStatefulWidget {
  const ReportMessagesSheet({super.key, required this.report});
  final DailyReport report;

  @override
  ConsumerState<ReportMessagesSheet> createState() =>
      _ReportMessagesSheetState();
}

class _ReportMessagesSheetState extends ConsumerState<ReportMessagesSheet> {
  final _ctrl = TextEditingController();
  bool _sending = false;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _ctrl.text.trim();
    final user = ref.read(appUserProvider).value;
    if (text.isEmpty || user == null) return;
    setState(() => _sending = true);
    try {
      await FirebaseFirestore.instance
          .collection('reports')
          .doc(widget.report.id)
          .collection('messages')
          .add({
        'authorId': user.id,
        'authorName': user.displayName,
        'authorRole': user.role.code,
        'type': 'comment',
        'text': text,
        'createdAt': FieldValue.serverTimestamp(),
      });
      _ctrl.clear();
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final currentUser = ref.watch(appUserProvider).value;
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.65,
      maxChildSize: 0.9,
      minChildSize: 0.4,
      builder: (context, scrollCtrl) => Padding(
        padding: EdgeInsets.only(
          left: 16,
          right: 16,
          top: 16,
          bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Report Messages',
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 8),
            Expanded(
              child: StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
                stream: FirebaseFirestore.instance
                    .collection('reports')
                    .doc(widget.report.id)
                    .collection('messages')
                    .orderBy('createdAt', descending: false)
                    .snapshots(),
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return const Center(child: CircularProgressIndicator());
                  }
                  final docs = snap.data?.docs ?? const [];
                  if (docs.isEmpty) {
                    return const Center(child: Text('No messages yet.'));
                  }
                  return ListView.builder(
                    controller: scrollCtrl,
                    itemCount: docs.length,
                    itemBuilder: (context, i) {
                      final msg = ReportMessage.fromSnapshot(docs[i]);
                      final canDel = currentUser != null &&
                          (currentUser.role.isAdmin ||
                              currentUser.id == msg.authorId);
                      return Card(
                        child: ListTile(
                          title: Text(msg.authorName),
                          subtitle: Text(
                            '${msg.text}\n${DateFormat('yyyy-MM-dd HH:mm').format(msg.createdAt)}',
                          ),
                          isThreeLine: true,
                          trailing: canDel
                              ? IconButton(
                                  icon: const Icon(Icons.delete_outline),
                                  onPressed: () => docs[i].reference.delete(),
                                )
                              : null,
                        ),
                      );
                    },
                  );
                },
              ),
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _ctrl,
                    decoration: const InputDecoration(
                      hintText: 'Write a message...',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filled(
                  onPressed: _sending ? null : _send,
                  icon: const Icon(Icons.send),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class ReportSubmitSheet extends ConsumerStatefulWidget {
  const ReportSubmitSheet({super.key, this.existing});
  final DailyReport? existing;

  @override
  ConsumerState<ReportSubmitSheet> createState() => _ReportSubmitSheetState();
}

class _ReportSubmitSheetState extends ConsumerState<ReportSubmitSheet> {
  late final TextEditingController _extra;
  late final TextEditingController _issues;
  late final TextEditingController _parts;
  late final TextEditingController _hours;
  late final TextEditingController _notes;
  late final Set<String> _selectedTasks;
  late DateTime _date;
  bool _saving = false;

  bool get _isEditing => widget.existing != null;

  @override
  void initState() {
    super.initState();
    final r = widget.existing;
    _extra = TextEditingController(text: r?.workDone ?? '');
    _issues = TextEditingController(text: r?.issues ?? '');
    _parts = TextEditingController(text: r?.partsUsed ?? '');
    _hours = TextEditingController(text: r != null ? '${r.hoursWorked}' : '');
    _notes = TextEditingController(text: r?.notes ?? '');
    _selectedTasks = <String>{...?r?.completedTaskIds};
    _date = r?.date ?? DateTime.now();
  }

  @override
  void dispose() {
    _extra.dispose();
    _issues.dispose();
    _parts.dispose();
    _hours.dispose();
    _notes.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final user = ref.read(appUserProvider).value;
    if (user == null) return;
    final hours = double.tryParse(_hours.text.trim()) ?? -1;
    if (hours < 0 || hours > 24) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Hours worked must be between 0 and 24')),
      );
      return;
    }
    final dateKey = DateFormat('yyyy-MM-dd').format(_date);
    final reportId = _isEditing ? widget.existing!.id : '${user.id}_$dateKey';
    setState(() => _saving = true);
    try {
      final data = <String, dynamic>{
        'userId': _isEditing ? widget.existing!.userId : user.id,
        'campusId': _isEditing ? widget.existing!.campusId : user.campusId,
        'date': Timestamp.fromDate(
          DateTime(_date.year, _date.month, _date.day),
        ),
        'completedTaskIds': _selectedTasks.toList(),
        'workDone': _extra.text.trim(),
        'issues': _issues.text.trim(),
        'partsUsed': _parts.text.trim(),
        'hoursWorked': hours,
        'notes': _notes.text.trim(),
        'updatedAt': FieldValue.serverTimestamp(),
      };
      if (!_isEditing) {
        data['createdAt'] = FieldValue.serverTimestamp();
      }
      await FirebaseFirestore.instance
          .collection('reports')
          .doc(reportId)
          .set(data, SetOptions(merge: true));
      if (mounted) Navigator.pop(context);
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not submit report: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final user = ref.watch(appUserProvider).value;
    final tasks = ref.watch(tasksProvider).value ?? const <TaskItem>[];
    final ownTasks = tasks
        .where((task) => task.assignedTo == user?.id)
        .toList();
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
            Text('Daily report', style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 12),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.calendar_today),
              title: const Text('Date'),
              subtitle: Text(DateFormat('yyyy-MM-dd').format(_date)),
              onTap: () async {
                final date = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(2020),
                  lastDate: DateTime.now(),
                );
                if (date != null) setState(() => _date = date);
              },
            ),
            if (ownTasks.isNotEmpty) ...[
              const Text('Completed tasks'),
              ...ownTasks.map(
                (task) => CheckboxListTile(
                  value: _selectedTasks.contains(task.id),
                  title: Text(task.title),
                  onChanged: (selected) => setState(() {
                    if (selected == true) {
                      _selectedTasks.add(task.id);
                    } else {
                      _selectedTasks.remove(task.id);
                    }
                  }),
                ),
              ),
            ],
            TextField(
              controller: _extra,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Additional work done',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _issues,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Problems/issues'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _parts,
              decoration: const InputDecoration(
                labelText: 'Materials/spare parts',
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _hours,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Hours worked'),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _notes,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(labelText: 'Notes'),
            ),
            const SizedBox(height: 16),
            FilledButton(
              onPressed: _saving ? null : _submit,
              child: _saving
                  ? const SizedBox(
                      height: 20,
                      width: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Submit report'),
            ),
          ],
        ),
      ),
    );
  }
}
