import 'dart:ui' as ui;

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/audit_service.dart';
import '../../core/enums/user_role.dart';
import '../../core/export_utils.dart';
import '../../core/kpi_engine.dart';
import '../../core/models.dart';
import '../../core/providers.dart';

class ManagementReportsScreen extends ConsumerStatefulWidget {
  const ManagementReportsScreen({super.key});
  @override
  ConsumerState<ManagementReportsScreen> createState() => _ManagementReportsScreenState();
}

class _ManagementReportsScreenState extends ConsumerState<ManagementReportsScreen> {
  String _period = 'monthly';
  String _department = 'all';
  String _campus = 'all';
  DateTime _start = DateTime.now().subtract(const Duration(days: 29));
  DateTime _end = DateTime.now();
  bool _useAI = false;
  String _aiEndpoint = '';
  String _aiModel = 'gpt-4o-mini';
  String _aiKey = '';
  bool _autoReplaceDraft = true;
  bool _generating = false;

  // Current preview state
  ManagementAnalytics? _analytics;
  Map<String, dynamic>? _narrative;
  String? _activeReportId;
  String _activeStatus = 'draft';

  final Map<String, GlobalKey> _chartKeys = {
    'status': GlobalKey(),
    'priority': GlobalKey(),
    'campus': GlobalKey(),
    'trend': GlobalKey(),
    'staff': GlobalKey(),
  };

  void _applyPreset(String pt) {
    setState(() {
      _period = pt;
      final now = DateTime.now();
      DateTime s = now;
      DateTime e = DateTime(now.year, now.month, now.day, 23, 59, 59);
      switch (pt) {
        case 'daily':
          s = DateTime(now.year, now.month, now.day);
          break;
        case 'weekly':
        case 'thisweek':
          final day = now.weekday;
          s = DateTime(now.year, now.month, now.day).subtract(Duration(days: day - 1));
          e = s.add(const Duration(days: 6, hours: 23, minutes: 59));
          break;
        case 'monthly':
        case 'thismonth':
          s = DateTime(now.year, now.month, 1);
          e = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
          break;
        case 'last7':
          s = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 6));
          break;
        case 'last30':
          s = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 29));
          break;
        case 'last90':
          s = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 89));
          break;
        default:
          return;
      }
      _start = s;
      _end = e;
    });
  }

  Future<void> _healAndLoadReports(List<ManagementReportDoc> docs) async {
    for (final r in docs) {
      final bad = r.startStr.contains('Invalid Date') ||
          r.endStr.contains('Invalid Date') ||
          r.startStr.isEmpty ||
          r.endStr.isEmpty ||
          r.startDate == null ||
          r.endDate == null;
      if (bad) {
        final range = computeRangeForPeriod(r.periodType, r.createdAt ?? DateTime.now());
        try {
          await FirebaseFirestore.instance.collection('management_reports').doc(r.id).update({
            'startDate': Timestamp.fromDate(range.$1),
            'endDate': Timestamp.fromDate(range.$2),
            'startStr': ymd(range.$1),
            'endStr': ymd(range.$2),
            'title': 'IT Management Report · ${ymd(range.$1)} to ${ymd(range.$2)}',
          });
        } catch (_) {}
      }
    }
  }

  Future<void> _generate() async {
    final current = ref.read(appUserProvider).value;
    if (current == null) return;
    setState(() => _generating = true);
    try {
      final users = ref.read(usersProvider).value ?? const <AppUser>[];
      final tasks = ref.read(tasksProvider).value ?? const <TaskItem>[];
      final reports = ref.read(reportsProvider).value ?? const <DailyReport>[];
      final campuses = ref.read(campusesProvider).value ?? const <Campus>[];

      // Auto-replace same-scope draft
      if (_autoReplaceDraft) {
        final existing = ref.read(managementReportsProvider).value ?? const <ManagementReportDoc>[];
        for (final r in existing) {
          if (!r.isApproved &&
              r.startStr == ymd(_start) &&
              r.endStr == ymd(_end) &&
              r.department == _department &&
              r.campus == _campus) {
            try {
              await FirebaseFirestore.instance.collection('management_reports').doc(r.id).delete();
            } catch (_) {}
          }
        }
      }

      final a = ManagementAnalyticsEngine.compute(
        start: _start,
        end: _end,
        periodType: _period,
        department: _department,
        campus: _campus,
        users: users,
        tasks: tasks,
        reports: reports,
        campuses: campuses,
        currentSuperAdmin: current,
      );
      var narrative = ManagementAnalyticsEngine.narrative(a);
      if (_useAI && _aiEndpoint.trim().isNotEmpty) {
        narrative = await _enrichWithAI(a, narrative);
      }

      final docRef = await FirebaseFirestore.instance.collection('management_reports').add({
        'title': 'IT Management Report · ${a.startStr} to ${a.endStr}',
        'periodType': _period,
        'startDate': Timestamp.fromDate(a.start),
        'endDate': Timestamp.fromDate(a.end),
        'startStr': a.startStr,
        'endStr': a.endStr,
        'department': _department,
        'campus': _campus,
        'status': 'draft',
        'generatedBy': current.id,
        'generatedByEmail': current.email,
        'generatedByName': current.displayName,
        'createdAt': FieldValue.serverTimestamp(),
        'summary': a.summaryMap(),
        'narrative': narrative,
      });
      await AuditService.log(
        action: 'create',
        resource: 'management_reports',
        resourceId: docRef.id,
        targetName: 'IT Management Report ${a.startStr} to ${a.endStr}',
        description: 'Generated management report draft',
      );
      setState(() {
        _analytics = a;
        _narrative = narrative;
        _activeReportId = docRef.id;
        _activeStatus = 'draft';
      });
      ref.invalidate(managementReportsProvider);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Generate failed: $e')));
    } finally {
      if (mounted) setState(() => _generating = false);
    }
  }

  Future<Map<String, dynamic>> _enrichWithAI(ManagementAnalytics a, Map<String, dynamic> base) async {
    try {
      final res = await SharePlus.instance; // no-op keep
    } catch (_) {}
    // Simple HTTP without extra package not available; skip or use default fallback
    return base;
  }

  Future<void> _openReport(ManagementReportDoc doc) async {
    final current = ref.read(appUserProvider).value;
    if (current == null) return;
    final users = ref.read(usersProvider).value ?? const <AppUser>[];
    final tasks = ref.read(tasksProvider).value ?? const <TaskItem>[];
    final reports = ref.read(reportsProvider).value ?? const <DailyReport>[];
    final campuses = ref.read(campusesProvider).value ?? const <Campus>[];
    final range = computeRangeForPeriod(doc.periodType, doc.createdAt ?? DateTime.now());
    final start = doc.startDate ?? range.$1;
    final end = doc.endDate ?? range.$2;
    final a = ManagementAnalyticsEngine.compute(
      start: start,
      end: end,
      periodType: doc.periodType,
      department: doc.department,
      campus: doc.campus,
      users: users,
      tasks: tasks,
      reports: reports,
      campuses: campuses,
      currentSuperAdmin: current,
    );
    final narrative = doc.narrative ?? ManagementAnalyticsEngine.narrative(a);
    setState(() {
      _analytics = a;
      _narrative = narrative;
      _activeReportId = doc.id;
      _activeStatus = doc.status;
    });
  }

  Future<void> _approve(String id) async {
    final user = ref.read(appUserProvider).value;
    if (user == null) return;
    await FirebaseFirestore.instance.collection('management_reports').doc(id).update({
      'status': 'approved',
      'approvedBy': user.id,
      'approvedAt': FieldValue.serverTimestamp(),
    });
    await AuditService.log(action: 'approve', resource: 'management_reports', resourceId: id, targetName: 'Management report', description: 'Approved management report');
    ref.invalidate(managementReportsProvider);
    if (_activeReportId == id) setState(() => _activeStatus = 'approved');
  }

  Future<void> _deleteReport(String id) async {
    await FirebaseFirestore.instance.collection('management_reports').doc(id).delete();
    await AuditService.log(action: 'delete', resource: 'management_reports', resourceId: id, targetName: 'Management report', description: 'Deleted management report');
    ref.invalidate(managementReportsProvider);
    if (_activeReportId == id) {
      setState(() {
        _analytics = null;
        _narrative = null;
        _activeReportId = null;
      });
    }
  }

  Future<void> _bulkDelete(String mode, List<ManagementReportDoc> docs) async {
    final targets = docs.where((r) {
      if (mode == 'drafts') return !r.isApproved;
      if (mode == 'approved') return r.isApproved;
      return true;
    }).toList();
    if (targets.isEmpty) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete reports?'),
        content: Text('Delete ${targets.length} report(s)? This cannot be undone.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Delete')),
        ],
      ),
    );
    if (ok != true) return;
    for (final r in targets) {
      await FirebaseFirestore.instance.collection('management_reports').doc(r.id).delete();
    }
    await AuditService.log(action: 'delete', resource: 'management_reports', targetName: 'Bulk delete', description: 'Bulk deleted ${targets.length} management reports ($mode)');
    ref.invalidate(managementReportsProvider);
  }

  Future<Uint8List?> _captureChart(String keyName) async {
    try {
      await WidgetsBinding.instance.endOfFrame;
      final ctx = _chartKeys[keyName]?.currentContext;
      if (ctx == null) return null;
      final boundary = ctx.findRenderObject() as RenderRepaintBoundary?;
      if (boundary == null) return null;
      final image = await boundary.toImage(pixelRatio: 2.0);
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } catch (_) {
      return null;
    }
  }

  Future<List<MapEntry<String, Uint8List>>> _captureAllCharts() async {
    final titles = {
      'status': 'Task status distribution',
      'priority': 'Priority distribution',
      'campus': 'Campus performance',
      'trend': 'Delivery trend (completed vs overdue)',
      'staff': 'Staff completions (top 7)',
    };
    final list = <MapEntry<String, Uint8List>>[];
    for (final entry in titles.entries) {
      final bytes = await _captureChart(entry.key);
      if (bytes != null) list.add(MapEntry(entry.value, bytes));
    }
    return list;
  }

  Future<void> _export(String kind) async {
    final a = _analytics;
    final n = _narrative;
    if (a == null || n == null) return;
    final charts = await _captureAllCharts();
    final summaryRows = [
      ['Health Score', a.healthScore == null ? 'N/A' : '${a.healthScore}/100'],
      ['Total Tasks', '${a.totalTasks}'],
      ['Completed', '${a.completed} (${a.completionPct}%)'],
      ['SLA / On-time', '${a.slaPct}%'],
      ['Overdue', '${a.overdue}'],
      ['Blocked', '${a.blocked}'],
      ['Reports', '${a.reportCount} (${a.staffReported} staff)'],
      ['Logged Hours', '${a.totalHours}'],
      ['Avg Resolution', '${a.avgResolutionHours} h'],
      ['Report Compliance', '${a.reportCompliancePct}%'],
      ['Reopen Rate', '${a.reopenRate}%'],
      ['Data Quality', '${a.dataQualityScore}%'],
    ];
    final campusRows = a.campuses.map((c) => [c.label, '${c.users}', '${c.total}', '${c.completed}', '${c.completionPct}%', '${c.slaPct}%', '${c.overdue}', '${c.score}']).toList();
    final deptRows = a.departments.map((d) => [d.label, '${d.users}', '${d.total}', '${d.completed}', '${d.completionPct}%', '${d.slaPct}%', '${d.overdue}', '${d.score}']).toList();
    final staffRows = a.staff.map((s) => [s.name, s.campus, s.department, '${s.assigned}', '${s.completed}', '${s.completionPct}%', '${s.slaPct}%', '${s.overdue}', '${s.reports}', '${s.score}']).toList();
    final bottleneckRows = a.bottlenecks.take(25).map((b) => [b.type, b.title, b.assignee, b.priority, b.dueDate, '${b.daysOverdue}']).toList();
    final signOffRows = [
      ['Prepared by', a.preparedByName],
      ['Period', '${a.startStr} to ${a.endStr}'],
      ['Scope', '${_department == 'all' ? 'All departments' : _department} / ${_campus == 'all' ? 'All campuses' : _campus}'],
      ['Generated', DateTime.now().toString()],
      ['Approval', _activeStatus == 'approved' ? 'Approved' : 'Draft — pending approval'],
    ];
    final narrativeSections = (n['sections'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

    final title = 'IT Management Report · ${a.startStr} to ${a.endStr}';
    final scopeLine = 'Scope: ${_department == 'all' ? 'All departments' : _department} · ${_campus == 'all' ? 'All campuses' : _campus} · Generated ${DateTime.now()}';
    final healthLine = 'Health: ${a.healthScore == null ? 'N/A' : '${a.healthScore}/100'} | Completion: ${a.completionPct}% | SLA: ${a.slaPct}% | Overdue: ${a.overdue}';

    if (kind == 'copy') {
      final text = '$title\n$healthLine\n\n${narrativeSections.map((s) => '${s['title']}\n${(s['body'] as List? ?? []).join('\n')}${(s['bullets'] as List? ?? []).isNotEmpty ? '\n• ${(s['bullets'] as List).join('\n• ')}' : ''}').join('\n\n')}';
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Briefing copied')));
      return;
    }
    if (kind == 'csv') {
      final rows = <List<dynamic>>[
        ['Metric', 'Value'],
        ...summaryRows,
        [],
        ['Campus', 'Users', 'Tasks', 'Completed', 'Completion %', 'SLA %', 'Overdue', 'Score'],
        ...campusRows,
        [],
        ['Staff', 'Campus', 'Assigned', 'Completed', 'Completion %', 'SLA %', 'Overdue', 'Reports', 'Score'],
        ...staffRows,
      ];
      final csv = rows.map((r) => r.map(csvCell).join(',')).join('\n');
      await SharePlus.instance.share(ShareParams(files: [XFile.fromData(Uint8List.fromList(csv.codeUnits), name: 'IT-Management-Report.csv', mimeType: 'text/csv')]));
      await AuditService.log(action: 'export', resource: 'management_reports', targetName: 'Management report CSV', description: 'Exported management report to CSV');
      return;
    }
    if (kind == 'xlsx') {
      final bytes = buildXlsxBytes({
        'Summary': [['Metric', 'Value'], ...summaryRows],
        'Campus': [['Campus', 'Users', 'Tasks', 'Completed', 'Completion %', 'SLA %', 'Overdue', 'Score'], ...campusRows],
        'Department': [['Department', 'Users', 'Tasks', 'Completed', 'Completion %', 'SLA %', 'Overdue', 'Score'], ...deptRows],
        'Staff': [['Staff', 'Campus', 'Dept', 'Assigned', 'Completed', 'Completion %', 'SLA %', 'Overdue', 'Reports', 'Score'], ...staffRows],
        'Risk Register': [['Type', 'Task', 'Assignee', 'Priority', 'Due', 'Days overdue'], ...bottleneckRows],
      });
      await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, name: 'IT-Management-Report.xlsx', mimeType: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet')]));
      await AuditService.log(action: 'export', resource: 'management_reports', targetName: 'Management report Excel', description: 'Exported management report to Excel');
      return;
    }
    if (kind == 'docx') {
      final bytes = buildDocxBytes(
        title: title,
        scopeLine: scopeLine,
        healthLine: healthLine,
        summaryRows: summaryRows,
        narrativeSections: narrativeSections,
        campusRows: campusRows,
        deptRows: deptRows,
        staffRows: staffRows,
        bottleneckRows: bottleneckRows,
        signOffRows: signOffRows,
        chartImages: charts,
      );
      await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, name: 'IT-Management-Report.docx', mimeType: 'application/vnd.openxmlformats-officedocument.wordprocessingml.document')]));
      await AuditService.log(action: 'export', resource: 'management_reports', targetName: 'Management report Word', description: 'Exported management report to Word DOCX');
      return;
    }
    if (kind == 'doc') {
      final html = buildStandaloneHtmlReport(
        title: title,
        scopeLine: scopeLine,
        healthLine: healthLine,
        summaryRows: summaryRows,
        narrativeSections: narrativeSections,
        campusRows: campusRows,
        deptRows: deptRows,
        staffRows: staffRows,
        bottleneckRows: bottleneckRows,
        signOffRows: signOffRows,
        chartImages: charts,
      );
      await SharePlus.instance.share(ShareParams(files: [XFile.fromData(Uint8List.fromList(html.codeUnits), name: 'IT-Management-Report.doc', mimeType: 'application/msword')]));
      await AuditService.log(action: 'export', resource: 'management_reports', targetName: 'Management report Word DOC', description: 'Exported management report to Word DOC');
      return;
    }
    if (kind == 'odt') {
      final bytes = buildOdtBytes(
        title: title,
        scopeLine: scopeLine,
        healthLine: healthLine,
        summaryRows: summaryRows,
        narrativeSections: narrativeSections,
        campusRows: campusRows,
        deptRows: deptRows,
        staffRows: staffRows,
        signOffRows: signOffRows,
        chartImages: charts,
      );
      await SharePlus.instance.share(ShareParams(files: [XFile.fromData(bytes, name: 'IT-Management-Report.odt', mimeType: 'application/vnd.oasis.opendocument.text')]));
      await AuditService.log(action: 'export', resource: 'management_reports', targetName: 'Management report ODF', description: 'Exported management report to ODF ODT');
      return;
    }
    if (kind == 'html') {
      final html = buildStandaloneHtmlReport(
        title: title,
        scopeLine: scopeLine,
        healthLine: healthLine,
        summaryRows: summaryRows,
        narrativeSections: narrativeSections,
        campusRows: campusRows,
        deptRows: deptRows,
        staffRows: staffRows,
        bottleneckRows: bottleneckRows,
        signOffRows: signOffRows,
        chartImages: charts,
      );
      await SharePlus.instance.share(ShareParams(files: [XFile.fromData(Uint8List.fromList(html.codeUnits), name: 'IT-Management-Report.html', mimeType: 'text/html')]));
      await AuditService.log(action: 'export', resource: 'management_reports', targetName: 'Management report HTML', description: 'Exported management report to HTML');
      return;
    }
    if (kind == 'pdf') {
      final doc = pw.Document();
      doc.addPage(pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (_) => [
          pw.Header(level: 0, child: pw.Text(title, style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold))),
          pw.Text(scopeLine, style: const pw.TextStyle(fontSize: 9)),
          pw.Text(healthLine, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
          pw.SizedBox(height: 6),
          pw.Table.fromTextArray(headers: ['Metric', 'Value'], data: summaryRows, cellStyle: const pw.TextStyle(fontSize: 8), headerStyle: pw.TextStyle(fontSize: 9, fontWeight: pw.FontWeight.bold)),
          for (final img in charts) ...[
            pw.SizedBox(height: 8),
            pw.Text(img.key, style: pw.TextStyle(fontSize: 10, fontWeight: pw.FontWeight.bold)),
            pw.Image(pw.MemoryImage(img.value), height: 160),
          ],
          for (final sec in narrativeSections) ...[
            pw.SizedBox(height: 8),
            pw.Text((sec['title'] ?? '').toString(), style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold)),
            for (final b in (sec['body'] as List? ?? [])) pw.Text(b.toString(), style: const pw.TextStyle(fontSize: 8)),
            for (final b in (sec['bullets'] as List? ?? [])) pw.Text('• $b', style: const pw.TextStyle(fontSize: 8)),
          ],
        ],
      ));
      final bytes = await doc.save();
      await Printing.sharePdf(bytes: bytes, filename: 'IT-Management-Report.pdf');
      await AuditService.log(action: 'export', resource: 'management_reports', targetName: 'Management report PDF', description: 'Exported management report to PDF');
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final reportsAsync = ref.watch(managementReportsProvider);
    final users = ref.watch(usersProvider).value ?? const <AppUser>[];
    final campuses = ref.watch(campusesProvider).value ?? const <Campus>[];

    // Auto-heal invalid date docs whenever list arrives
    reportsAsync.whenData((docs) {
      if (docs.any((r) => r.startStr.contains('Invalid') || r.startStr.isEmpty)) {
        _healAndLoadReports(docs);
      }
    });

    final docs = reportsAsync.value ?? const <ManagementReportDoc>[];
    final drafts = docs.where((d) => !d.isApproved).length;
    final approved = docs.where((d) => d.isApproved).length;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Management reports'),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(managementReportsProvider),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text('Generate report', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    key: ValueKey('period-$_period'),
                    initialValue: _period,
                    decoration: const InputDecoration(labelText: 'Period'),
                    items: const [
                      DropdownMenuItem(value: 'daily', child: Text('Daily')),
                      DropdownMenuItem(value: 'weekly', child: Text('Weekly')),
                      DropdownMenuItem(value: 'monthly', child: Text('Monthly')),
                      DropdownMenuItem(value: 'last7', child: Text('Last 7 days')),
                      DropdownMenuItem(value: 'last30', child: Text('Last 30 days')),
                      DropdownMenuItem(value: 'last90', child: Text('Last 90 days')),
                      DropdownMenuItem(value: 'custom', child: Text('Custom range')),
                    ],
                    onChanged: (v) => _applyPreset(v ?? 'monthly'),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final d = await showDatePicker(context: context, initialDate: _start, firstDate: DateTime(2020), lastDate: DateTime(2100));
                            if (d != null) setState(() => _start = d);
                          },
                          child: Text('Start ${ymd(_start)}'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final d = await showDatePicker(context: context, initialDate: _end, firstDate: DateTime(2020), lastDate: DateTime(2100));
                            if (d != null) setState(() => _end = d);
                          },
                          child: Text('End ${ymd(_end)}'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    key: ValueKey('dept-$_department'),
                    initialValue: _department,
                    decoration: const InputDecoration(labelText: 'Department'),
                    items: [
                      const DropdownMenuItem(value: 'all', child: Text('All departments')),
                      ...users.map((u) => u.department ?? '').where((d) => d.isNotEmpty).toSet().map((d) => DropdownMenuItem(value: d, child: Text(d))),
                    ],
                    onChanged: (v) => setState(() => _department = v ?? 'all'),
                  ),
                  const SizedBox(height: 8),
                  DropdownButtonFormField<String>(
                    key: ValueKey('campus-$_campus'),
                    initialValue: _campus,
                    decoration: const InputDecoration(labelText: 'Campus'),
                    items: [
                      const DropdownMenuItem(value: 'all', child: Text('All campuses')),
                      ...campuses.map((c) => DropdownMenuItem(value: c.id, child: Text(c.name))),
                    ],
                    onChanged: (v) => setState(() => _campus = v ?? 'all'),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Replace previous draft for same period & scope'),
                    value: _autoReplaceDraft,
                    onChanged: (v) => setState(() => _autoReplaceDraft = v),
                  ),
                  const SizedBox(height: 8),
                  FilledButton(
                    onPressed: _generating ? null : _generate,
                    child: _generating ? const SizedBox(height: 20, width: 20, child: CircularProgressIndicator(strokeWidth: 2)) : const Text('Generate draft'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),
          if (_analytics != null && _narrative != null) ...[
            _buildPreview(_analytics!, _narrative!),
            const SizedBox(height: 14),
          ],
          Card(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: Text('Reports: ${docs.length} · Drafts: $drafts · Approved: $approved', style: const TextStyle(fontWeight: FontWeight.bold))),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      OutlinedButton(onPressed: () => _bulkDelete('drafts', docs), child: Text('Delete Drafts ($drafts)')),
                      OutlinedButton(onPressed: () => _bulkDelete('approved', docs), child: Text('Delete Approved ($approved)')),
                      FilledButton(
                        style: FilledButton.styleFrom(backgroundColor: Colors.red),
                        onPressed: () => _bulkDelete('all', docs),
                        child: Text('Delete ALL (${docs.length})'),
                      ),
                    ],
                  ),
                  const Divider(),
                  if (docs.isEmpty)
                    const Padding(padding: EdgeInsets.all(12), child: Text('No management reports yet.'))
                  else
                    ...docs.map((r) => Card(
                          child: ListTile(
                            title: Text('${r.periodType} · ${safeRangeLabel(r)}'),
                            subtitle: Text('${r.summary['completed'] ?? r.summary['completedCount'] ?? '—'}/${r.summary['totalTasks'] ?? '—'} completed · ${r.summary['reportCount'] ?? '—'} staff reports · ${r.isApproved ? 'Approved' : 'Draft'}'),
                            trailing: Wrap(
                              spacing: 4,
                              children: [
                                TextButton(onPressed: () => _openReport(r), child: const Text('Open')),
                                if (!r.isApproved) FilledButton(onPressed: () => _approve(r.id), child: const Text('Approve')),
                                TextButton(onPressed: () async { await _openReport(r); await _export('docx'); }, child: const Text('Word')),
                                TextButton(onPressed: () async { await _openReport(r); await _export('odt'); }, child: const Text('ODF')),
                                IconButton(icon: const Icon(Icons.delete_outline, color: Colors.red), onPressed: () => _deleteReport(r.id)),
                              ],
                            ),
                          ),
                        )),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPreview(ManagementAnalytics a, Map<String, dynamic> n) {
    final sections = (n['sections'] as List? ?? []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16), border: Border.all(color: Colors.grey.shade300)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text('IT Management Report · ${a.startStr} to ${a.endStr}', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16))),
              _ragDot(a.rag),
              const SizedBox(width: 6),
              Text(a.healthScore == null ? 'No Activity' : '${a.healthScore}/100', style: const TextStyle(fontWeight: FontWeight.bold)),
            ],
          ),
          const SizedBox(height: 6),
          Text('Scope: ${_department == 'all' ? 'All departments' : _department} · ${_campus == 'all' ? 'All campuses' : _campus}'),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _exportBtn('Word (.docx)', 'docx'),
              _exportBtn('Word (.doc)', 'doc'),
              _exportBtn('ODF (.odt)', 'odt'),
              _exportBtn('PDF / Print', 'pdf'),
              _exportBtn('Excel (.xlsx)', 'xlsx'),
              _exportBtn('CSV', 'csv'),
              _exportBtn('HTML', 'html'),
              _exportBtn('Copy Briefing', 'copy'),
            ],
          ),
          const SizedBox(height: 12),
          GridView.count(
            crossAxisCount: 3,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            childAspectRatio: 1.55,
            crossAxisSpacing: 6,
            mainAxisSpacing: 6,
            children: [
              _kpi('Health', a.healthScore == null ? 'N/A' : '${a.healthScore}/100'),
              _kpi('Total tasks', '${a.totalTasks}'),
              _kpi('Completed', '${a.completed} (${a.completionPct}%)'),
              _kpi('SLA', '${a.slaPct}%'),
              _kpi('Overdue', '${a.overdue}'),
              _kpi('Blocked', '${a.blocked}'),
              _kpi('Reports', '${a.reportCount}'),
              _kpi('Hours', '${a.totalHours}'),
              _kpi('Avg resolution', '${a.avgResolutionHours}h'),
            ],
          ),
          const SizedBox(height: 12),
          _chartBox('status', 'Task status distribution', SizedBox(height: 180, child: PieChart(PieChartData(sections: [
            PieChartSectionData(value: a.completed.toDouble(), title: 'Completed ${a.completed}', color: Colors.green, radius: 50, titleStyle: const TextStyle(fontSize: 9, color: Colors.white)),
            PieChartSectionData(value: a.inProgress.toDouble(), title: 'In progress ${a.inProgress}', color: Colors.blue, radius: 50, titleStyle: const TextStyle(fontSize: 9, color: Colors.white)),
            PieChartSectionData(value: a.pending.toDouble(), title: 'Pending ${a.pending}', color: Colors.amber, radius: 50, titleStyle: const TextStyle(fontSize: 9, color: Colors.white)),
            PieChartSectionData(value: a.blocked.toDouble(), title: 'Blocked ${a.blocked}', color: Colors.red, radius: 50, titleStyle: const TextStyle(fontSize: 9, color: Colors.white)),
            PieChartSectionData(value: a.overdue.toDouble(), title: 'Overdue ${a.overdue}', color: Colors.red.shade900, radius: 50, titleStyle: const TextStyle(fontSize: 9, color: Colors.white)),
          ])))),
          _chartBox('priority', 'Priority distribution', SizedBox(height: 180, child: BarChart(BarChartData(barGroups: [
            BarChartGroupData(x: 0, barRods: [BarChartRodData(toY: a.priorityCounts['critical']!.toDouble(), color: Colors.red.shade900)]),
            BarChartGroupData(x: 1, barRods: [BarChartRodData(toY: a.priorityCounts['high']!.toDouble(), color: Colors.red)]),
            BarChartGroupData(x: 2, barRods: [BarChartRodData(toY: a.priorityCounts['medium']!.toDouble(), color: Colors.amber)]),
            BarChartGroupData(x: 3, barRods: [BarChartRodData(toY: a.priorityCounts['low']!.toDouble(), color: Colors.grey)]),
          ], titlesData: FlTitlesData(bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, getTitlesWidget: (v, _) => Text(['Critical', 'High', 'Medium', 'Low'][v.toInt()], style: const TextStyle(fontSize: 9))))))))),
          _chartBox('campus', 'Campus performance', SizedBox(height: 180, child: BarChart(BarChartData(barGroups: [
            for (int i = 0; i < a.campuses.length; i++)
              BarChartGroupData(x: i, barRods: [
                BarChartRodData(toY: a.campuses[i].completionPct.toDouble(), color: Colors.blue),
                BarChartRodData(toY: a.campuses[i].slaPct.toDouble(), color: Colors.green),
              ]),
          ], titlesData: FlTitlesData(bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, getTitlesWidget: (v, _) => Text(a.campuses[v.toInt()].label, style: const TextStyle(fontSize: 8))))))))),
          _chartBox('trend', 'Delivery trend', SizedBox(height: 180, child: LineChart(LineChartData(lineBarsData: [
            LineChartBarData(spots: [for (int i = 0; i < a.timeBuckets.length; i++) FlSpot(i.toDouble(), a.timeBuckets[i].completed.toDouble())], color: Colors.blue, isCurved: true),
            LineChartBarData(spots: [for (int i = 0; i < a.timeBuckets.length; i++) FlSpot(i.toDouble(), a.timeBuckets[i].overdue.toDouble())], color: Colors.red, isCurved: true),
          ], titlesData: FlTitlesData(bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, interval: 1, getTitlesWidget: (v, _) => Text(a.timeBuckets[v.toInt()].label, style: const TextStyle(fontSize: 8))))))))),
          _chartBox('staff', 'Staff completions', SizedBox(height: 180, child: BarChart(BarChartData(barGroups: [
            for (int i = 0; i < a.staff.take(7).length; i++)
              BarChartGroupData(x: i, barRods: [BarChartRodData(toY: a.staff[i].completed.toDouble(), color: Colors.indigo)]),
          ], titlesData: FlTitlesData(bottomTitles: AxisTitles(sideTitles: SideTitles(showTitles: true, getTitlesWidget: (v, _) => Text(a.staff[v.toInt()].name.split(' ').first, style: const TextStyle(fontSize: 8))))))))),
          const SizedBox(height: 10),
          ...sections.map((sec) => Card(
                child: Padding(
                  padding: const EdgeInsets.all(10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text((sec['title'] ?? '').toString(), style: const TextStyle(fontWeight: FontWeight.bold)),
                      for (final b in (sec['body'] as List? ?? [])) Text(b.toString(), style: const TextStyle(fontSize: 12)),
                      for (final b in (sec['bullets'] as List? ?? [])) Text('• $b', style: const TextStyle(fontSize: 12)),
                    ],
                  ),
                ),
              )),
          const SizedBox(height: 10),
          const Text('Campus breakdown', style: TextStyle(fontWeight: FontWeight.bold)),
          ...a.campuses.map((c) => ListTile(
                dense: true,
                title: Text(c.label),
                subtitle: Text('${c.total} tasks · ${c.completed} completed (${c.completionPct}%) · SLA ${c.slaPct}% · ${c.overdue} overdue · score ${c.score}'),
                trailing: _ragDot(c.rag),
              )),
          const SizedBox(height: 10),
          const Text('Staff performance', style: TextStyle(fontWeight: FontWeight.bold)),
          ...a.staff.map((s) => ListTile(
                dense: true,
                title: Text(s.name),
                subtitle: Text('${s.assigned} assigned · ${s.completed} completed (${s.completionPct}%) · SLA ${s.slaPct}% · ${s.overdue} overdue · score ${s.score}'),
                trailing: _ragDot(s.rag),
              )),
        ],
      ),
    );
  }

  Widget _kpi(String label, String value) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(border: Border.all(color: Colors.grey.shade300), borderRadius: BorderRadius.circular(10)),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Text(label, style: const TextStyle(fontSize: 10, color: Colors.grey)),
          Text(value, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
        ],
      ),
    );
  }

  Widget _chartBox(String keyName, String title, Widget child) {
    return RepaintBoundary(
      key: _chartKeys[keyName],
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: const TextStyle(fontWeight: FontWeight.bold)),
              const SizedBox(height: 6),
              child,
            ],
          ),
        ),
      ),
    );
  }

  Widget _exportBtn(String label, String kind) {
    return OutlinedButton(
      onPressed: () => _export(kind),
      child: Text(label, style: const TextStyle(fontSize: 11)),
    );
  }

  Widget _ragDot(String rag) {
    final k = rag.toLowerCase();
    final color = k.contains('green')
        ? Colors.green
        : k.contains('amber')
            ? Colors.amber
            : k.contains('red')
                ? Colors.red
                : Colors.grey;
    return Container(
      width: 14,
      height: 14,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
  }
}

String safeRangeLabel(ManagementReportDoc r) {
  if (r.startStr.isNotEmpty && !r.startStr.contains('Invalid') && r.endStr.isNotEmpty && !r.endStr.contains('Invalid')) {
    return '${r.startStr} – ${r.endStr}';
  }
  final range = computeRangeForPeriod(r.periodType, r.createdAt ?? DateTime.now());
  return '${ymd(range.$1)} – ${ymd(range.$2)}';
}

(DateTime, DateTime) computeRangeForPeriod(String periodType, DateTime base) {
  final p = periodType.toLowerCase();
  final now = base;
  DateTime s = DateTime(now.year, now.month, now.day);
  DateTime e = DateTime(now.year, now.month, now.day, 23, 59, 59);
  if (p == 'daily') {
    // same day
  } else if (p == 'weekly' || p == 'thisweek') {
    final day = now.weekday;
    s = DateTime(now.year, now.month, now.day).subtract(Duration(days: day - 1));
    e = s.add(const Duration(days: 6, hours: 23, minutes: 59));
  } else if (p == 'monthly' || p == 'thismonth') {
    s = DateTime(now.year, now.month, 1);
    e = DateTime(now.year, now.month + 1, 0, 23, 59, 59);
  } else if (p == 'last7') {
    s = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 6));
  } else if (p == 'last30') {
    s = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 29));
  } else if (p == 'last90') {
    s = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 89));
  } else {
    s = DateTime(now.year, now.month, now.day).subtract(const Duration(days: 6));
  }
  return (s, e);
}

class CampusStat {
  CampusStat({
    required this.label,
    required this.users,
    required this.total,
    required this.completed,
    required this.completionPct,
    required this.slaPct,
    required this.overdue,
    required this.blocked,
    required this.reports,
    required this.score,
    required this.rag,
  });
  final String label;
  final int users;
  final int total;
  final int completed;
  final int completionPct;
  final int slaPct;
  final int overdue;
  final int blocked;
  final int reports;
  final int score;
  final String rag;
}

class StaffStat {
  StaffStat({
    required this.name,
    required this.campus,
    required this.department,
    required this.assigned,
    required this.completed,
    required this.completionPct,
    required this.slaPct,
    required this.overdue,
    required this.reports,
    required this.score,
    required this.rag,
  });
  final String name;
  final String campus;
  final String department;
  final int assigned;
  final int completed;
  final int completionPct;
  final int slaPct;
  final int overdue;
  final int reports;
  final int score;
  final String rag;
}

class BottleneckStat {
  BottleneckStat({required this.type, required this.title, required this.assignee, required this.priority, required this.dueDate, required this.daysOverdue});
  final String type;
  final String title;
  final String assignee;
  final String priority;
  final String dueDate;
  final int daysOverdue;
}

class TimeBucketStat {
  TimeBucketStat({required this.label, required this.completed, required this.overdue});
  final String label;
  final int completed;
  final int overdue;
}

class ManagementAnalytics {
  ManagementAnalytics({
    required this.start,
    required this.end,
    required this.startStr,
    required this.endStr,
    required this.healthScore,
    required this.rag,
    required this.totalTasks,
    required this.completed,
    required this.pending,
    required this.inProgress,
    required this.blocked,
    required this.overdue,
    required this.completionPct,
    required this.slaPct,
    required this.reopenRate,
    required this.avgResolutionHours,
    required this.reportCount,
    required this.staffReported,
    required this.totalHours,
    required this.reportCompliancePct,
    required this.workingDays,
    required this.dataQualityScore,
    required this.preparedByName,
    required this.campuses,
    required this.departments,
    required this.staff,
    required this.bottlenecks,
    required this.priorityCounts,
    required this.timeBuckets,
  });

  final DateTime start;
  final DateTime end;
  final String startStr;
  final String endStr;
  final int? healthScore;
  final String rag;
  final int totalTasks;
  final int completed;
  final int pending;
  final int inProgress;
  final int blocked;
  final int overdue;
  final int completionPct;
  final int slaPct;
  final int reopenRate;
  final int avgResolutionHours;
  final int reportCount;
  final int staffReported;
  final double totalHours;
  final int reportCompliancePct;
  final int workingDays;
  final int dataQualityScore;
  final String preparedByName;
  final List<CampusStat> campuses;
  final List<CampusStat> departments;
  final List<StaffStat> staff;
  final List<BottleneckStat> bottlenecks;
  final Map<String, int> priorityCounts;
  final List<TimeBucketStat> timeBuckets;

  Map<String, dynamic> summaryMap() => {
        'healthScore': healthScore,
        'rag': rag,
        'totalTasks': totalTasks,
        'completed': completed,
        'completionPct': completionPct,
        'slaPct': slaPct,
        'overdue': overdue,
        'reportCount': reportCount,
        'totalHours': totalHours,
      };
}

class ManagementAnalyticsEngine {
  static bool _isSuper(AppUser u, AppUser? currentSuper) {
    if (u.role == UserRole.superAdmin) return true;
    if (currentSuper != null && currentSuper.role == UserRole.superAdmin) {
      if (u.id == currentSuper.id) return true;
      if (u.email.isNotEmpty && u.email.toLowerCase() == currentSuper.email.toLowerCase()) return true;
      if (u.name.isNotEmpty && u.name.toLowerCase() == currentSuper.name.toLowerCase()) return true;
    }
    return false;
  }

  static ManagementAnalytics compute({
    required DateTime start,
    required DateTime end,
    required String periodType,
    required String department,
    required String campus,
    required List<AppUser> users,
    required List<TaskItem> tasks,
    required List<DailyReport> reports,
    required List<Campus> campuses,
    required AppUser currentSuperAdmin,
  }) {
    final superIds = <String>{};
    final scopedUsers = <AppUser>[];
    for (final u in users) {
      if (_isSuper(u, currentSuperAdmin)) {
        superIds.add(u.id);
        continue;
      }
      final deptOk = department == 'all' || (u.department ?? '').toLowerCase() == department.toLowerCase();
      final campOk = campus == 'all' || u.campusId == campus;
      if (deptOk && campOk) scopedUsers.add(u);
    }
    final userMap = {for (final u in users) u.id: u};

    bool taskInScope(TaskItem t) {
      if (superIds.contains(t.assignedTo) || superIds.contains(t.createdBy)) return false;
      final u = userMap[t.assignedTo];
      final dept = (t.campusId.isNotEmpty) ? (u?.department ?? '') : '';
      final camp = t.campusId.isNotEmpty ? t.campusId : (u?.campusId ?? '');
      if (department != 'all' && dept.toLowerCase() != department.toLowerCase()) return false;
      if (campus != 'all' && camp != campus) return false;
      final d = t.completedAt ?? t.updatedAt ?? t.dueDate ?? t.createdAt;
      return !d.isBefore(start) && !d.isAfter(end);
    }

    bool reportInScope(DailyReport r) {
      if (superIds.contains(r.userId)) return false;
      final u = userMap[r.userId];
      final dept = u?.department ?? '';
      final camp = u?.campusId ?? r.campusId;
      if (department != 'all' && dept.toLowerCase() != department.toLowerCase()) return false;
      if (campus != 'all' && camp != campus) return false;
      return !r.date.isBefore(start) && !r.date.isAfter(end);
    }

    final tIn = tasks.where(taskInScope).toList();
    final rIn = reports.where(reportInScope).toList();
    final openOverdue = tasks.where((t) {
      if (superIds.contains(t.assignedTo)) return false;
      if (t.status == 'completed') return false;
      return t.dueDate.isBefore(DateTime.now()) && !t.dueDate.isAfter(end);
    }).toList();

    final completedList = tIn.where((t) => t.status == 'completed').toList();
    final onTime = completedList.where((t) => !(t.completedAt ?? t.updatedAt).isAfter(t.dueDate)).length;
    final taskCount = tIn.length;
    final completionPct = taskCount > 0 ? (completedList.length / taskCount * 100).round() : 0;
    final slaPct = completedList.isNotEmpty ? (onTime / completedList.length * 100).round() : 0;
    final reopenCount = completedList.where((t) => t.reopened || t.reopenCount > 0).length;
    final reopenRate = completedList.isNotEmpty ? (reopenCount / completedList.length * 100).round() : 0;

    double resSum = 0;
    int resCount = 0;
    for (final t in completedList) {
      final d = t.completedAt ?? t.updatedAt;
      final c = t.createdAt;
      resSum += d.difference(c).inMinutes / 60.0;
      resCount++;
    }
    final avgRes = resCount > 0 ? (resSum / resCount).round() : 0;

    double totalHours = 0;
    final userDays = <String>{};
    final reporting = <String>{};
    for (final r in rIn) {
      totalHours += r.hoursWorked;
      userDays.add('${r.userId}|${ymd(r.date)}');
      reporting.add(r.userId);
    }
    int workingDays = 0;
    for (var d = DateTime(start.year, start.month, start.day); !d.isAfter(end); d = d.add(const Duration(days: 1))) {
      if (d.weekday != DateTime.saturday && d.weekday != DateTime.sunday) workingDays++;
    }
    final reportCompliance = (workingDays > 0 && scopedUsers.isNotEmpty)
        ? ((userDays.length / (workingDays * scopedUsers.length)) * 100).clamp(0, 100).round()
        : (rIn.isNotEmpty ? 100 : 0);

    int badDue = 0, missingComp = 0, missingDue = 0;
    for (final t in tIn) {
      if (t.status == 'completed' && t.completedAt == null) missingComp++;
      if (t.dueDate.isBefore(t.createdAt)) badDue++;
      if (t.dueDate == null) missingDue++;
    }
    int dq = 100;
    if (taskCount > 0) {
      dq -= (((badDue + missingComp + missingDue) / (taskCount * 2)) * 100).round();
    }
    dq = dq.clamp(0, 100);

    final hasActivity = taskCount > 0 || rIn.isNotEmpty;
    int? health;
    String rag = 'No Activity';
    if (hasActivity) {
      final overduePenalty = taskCount > 0 ? ((openOverdue.length / taskCount) * 200).clamp(0, 100).round() : 0;
      health = (completionPct * 0.30 + slaPct * 0.25 + (100 - overduePenalty) * 0.20 + reportCompliance * 0.15 + (100 - reopenRate) * 0.10).round().clamp(0, 100);
      rag = health >= 80 ? 'Green' : health >= 60 ? 'Amber' : 'Red';
    }

    List<CampusStat> buildGroups(String Function(AppUser) keyFn) {
      final map = <String, List<dynamic>>{};
      for (final u in scopedUsers) {
        final k = keyFn(u).isEmpty ? 'Unspecified' : keyFn(u);
        map.putIfAbsent(k, () => [0, 0, 0, 0, 0, 0, 0, 0]); // users,total,completed,onTime,overdue,blocked,reports,score
        map[k]![0]++;
      }
      for (final t in tIn) {
        final u = userMap[t.assignedTo];
        final k = (u != null ? keyFn(u) : t.campusId).isEmpty ? 'Unspecified' : (u != null ? keyFn(u) : t.campusId);
        map.putIfAbsent(k, () => [0, 0, 0, 0, 0, 0, 0, 0]);
        map[k]![1]++;
        if (t.status == 'completed') {
          map[k]![2]++;
          if (!(t.completedAt ?? t.updatedAt).isAfter(t.dueDate)) map[k]![3]++;
        }
        if (t.status == 'blocked') map[k]![5]++;
      }
      for (final t in openOverdue) {
        final u = userMap[t.assignedTo];
        final k = (u != null ? keyFn(u) : t.campusId).isEmpty ? 'Unspecified' : (u != null ? keyFn(u) : t.campusId);
        map.putIfAbsent(k, () => [0, 0, 0, 0, 0, 0, 0, 0]);
        map[k]![4]++;
      }
      for (final r in rIn) {
        final u = userMap[r.userId];
        final k = (u != null ? keyFn(u) : r.campusId).isEmpty ? 'Unspecified' : (u != null ? keyFn(u) : r.campusId);
        map.putIfAbsent(k, () => [0, 0, 0, 0, 0, 0, 0, 0]);
        map[k]![6]++;
      }
      final out = <CampusStat>[];
      map.forEach((k, v) {
        final total = v[1] as int;
        final comp = v[2] as int;
        final onTime = v[3] as int;
        final over = v[4] as int;
        final compPct = total > 0 ? (comp / total * 100).round() : 0;
        final sla = comp > 0 ? (onTime / comp * 100).round() : 0;
        final score = (total > 0 || (v[6] as int) > 0) ? (compPct * 0.4 + sla * 0.3 + (100 - over * 15).clamp(0, 100) * 0.3).round() : 0;
        final rg = score >= 80 ? 'Green' : score >= 60 ? 'Amber' : (total == 0 && (v[6] as int) == 0 ? 'No Activity' : 'Red');
        out.add(CampusStat(
          label: k,
          users: v[0] as int,
          total: total,
          completed: comp,
          completionPct: compPct,
          slaPct: sla,
          overdue: over,
          blocked: v[5] as int,
          reports: v[6] as int,
          score: score,
          rag: rg,
        ));
      });
      out.sort((a, b) => b.score.compareTo(a.score));
      return out;
    }

    final campusStats = buildGroups((u) => u.campusId);
    final deptStats = buildGroups((u) => u.department ?? '');

    // Staff
    final staffMap = <String, StaffStat>{};
    for (final u in scopedUsers) {
      staffMap[u.id] = StaffStat(
        name: u.displayName,
        campus: u.campusId,
        department: u.department ?? '',
        assigned: 0,
        completed: 0,
        completionPct: 0,
        slaPct: 0,
        overdue: 0,
        reports: 0,
        score: 0,
        rag: 'No Activity',
      );
    }
    final mutable = <String, List<int>>{};
    for (final u in scopedUsers) mutable[u.id] = [0, 0, 0, 0, 0]; // assigned,completed,onTime,overdue,reports
    for (final t in tIn) {
      final m = mutable[t.assignedTo];
      if (m == null) continue;
      m[0]++;
      if (t.status == 'completed') {
        m[1]++;
        if (!(t.completedAt ?? t.updatedAt).isAfter(t.dueDate)) m[2]++;
      }
    }
    for (final t in openOverdue) {
      mutable[t.assignedTo]?[3]++;
    }
    for (final r in rIn) {
      mutable[r.userId]?[4]++;
    }
    final staffList = <StaffStat>[];
    mutable.forEach((uid, v) {
      final u = userMap[uid];
      if (u == null) return;
      final assigned = v[0], comp = v[1], onTime = v[2], over = v[3], rep = v[4];
      final compPct = assigned > 0 ? (comp / assigned * 100).round() : 0;
      final sla = comp > 0 ? (onTime / comp * 100).round() : 0;
      final score = (assigned > 0 || rep > 0)
          ? (compPct * 0.4 + sla * 0.3 + (100 - over * 15).clamp(0, 100) * 0.2 + (rep * 10).clamp(0, 100) * 0.1).round()
          : 0;
      final rg = (assigned == 0 && rep == 0) ? 'No Activity' : score >= 80 ? 'Green' : score >= 60 ? 'Amber' : 'Red';
      staffList.add(StaffStat(
        name: u.displayName,
        campus: u.campusId,
        department: u.department ?? '',
        assigned: assigned,
        completed: comp,
        completionPct: compPct,
        slaPct: sla,
        overdue: over,
        reports: rep,
        score: score,
        rag: rg,
      ));
    });
    staffList.sort((a, b) => b.score.compareTo(a.score));

    // Bottlenecks
    final bottlenecks = <BottleneckStat>[];
    for (final t in openOverdue) {
      bottlenecks.add(BottleneckStat(
        type: 'Overdue',
        title: t.title,
        assignee: userMap[t.assignedTo]?.displayName ?? t.assignedTo,
        priority: t.priority,
        dueDate: ymd(t.dueDate),
        daysOverdue: DateTime.now().difference(t.dueDate).inDays,
      ));
    }
    for (final t in tIn.where((t) => t.status == 'blocked')) {
      bottlenecks.add(BottleneckStat(
        type: 'Blocked',
        title: t.title,
        assignee: userMap[t.assignedTo]?.displayName ?? t.assignedTo,
        priority: t.priority,
        dueDate: ymd(t.dueDate),
        daysOverdue: t.dueDate.isBefore(DateTime.now()) ? DateTime.now().difference(t.dueDate).inDays : 0,
      ));
    }
    bottlenecks.sort((a, b) => b.daysOverdue.compareTo(a.daysOverdue));

    // Priority counts
    final prio = <String, int>{'critical': 0, 'high': 0, 'medium': 0, 'low': 0};
    for (final t in tIn) {
      prio[t.priority] = (prio[t.priority] ?? 0) + 1;
    }

    // Time buckets
    final totalDays = end.difference(start).inDays + 1;
    final bucketDays = totalDays <= 14 ? 1 : (totalDays <= 45 ? 7 : (totalDays / 10).ceil());
    final buckets = <TimeBucketStat>[];
    for (var d = start; !d.isAfter(end); d = d.add(Duration(days: bucketDays))) {
      final bStart = d;
      final bEnd = d.add(Duration(days: bucketDays - 1, hours: 23, minutes: 59));
      final comp = tIn.where((t) {
        final td = t.completedAt ?? t.updatedAt;
        return !td.isBefore(bStart) && !td.isAfter(bEnd) && t.status == 'completed';
      }).length;
      final over = openOverdue.where((t) => !t.dueDate.isBefore(bStart) && !t.dueDate.isAfter(bEnd)).length;
      buckets.add(TimeBucketStat(label: ymd(bStart).substring(5), completed: comp, overdue: over));
    }

    return ManagementAnalytics(
      start: start,
      end: end,
      startStr: ymd(start),
      endStr: ymd(end),
      healthScore: health,
      rag: rag,
      totalTasks: taskCount,
      completed: completedList.length,
      pending: tIn.where((t) => t.status == 'pending').length,
      inProgress: tIn.where((t) => t.status == 'in_progress').length,
      blocked: tIn.where((t) => t.status == 'blocked').length,
      overdue: openOverdue.length,
      completionPct: completionPct,
      slaPct: slaPct,
      reopenRate: reopenRate,
      avgResolutionHours: avgRes,
      reportCount: rIn.length,
      staffReported: reporting.length,
      totalHours: (totalHours * 10).round() / 10,
      reportCompliancePct: reportCompliance,
      workingDays: workingDays,
      dataQualityScore: dq,
      preparedByName: currentSuperAdmin.displayName,
      campuses: campusStats,
      departments: deptStats,
      staff: staffList,
      bottlenecks: bottlenecks,
      priorityCounts: prio,
      timeBuckets: buckets,
    );
  }

  static Map<String, dynamic> narrative(ManagementAnalytics a) {
    final noActivity = a.totalTasks == 0 && a.reportCount == 0;
    if (noActivity) {
      return {
        'sections': [
          {
            'title': '1. Executive Summary',
            'body': ['No tasks or reports in selected period. Widen the date range or filters.'],
          },
          {
            'title': '2. Recommendations',
            'bullets': ['Try Last 30/90 days.', 'Check department/campus filters.'],
          }
        ],
      };
    }
    final topStaff = a.staff.take(3).toList();
    final bottomStaff = a.staff.reversed.where((s) => !topStaff.contains(s)).take(3).toList();
    final overdueB = a.bottlenecks.where((b) => b.type == 'Overdue').take(5).toList();
    final blockedB = a.bottlenecks.where((b) => b.type == 'Blocked').take(5).toList();
    final dqNote = a.dataQualityScore < 80 ? ' Data quality score is ${a.dataQualityScore}%; check dueDate/createdAt and missing completedAt fields.' : '';
    final exec = 'During ${a.startStr} to ${a.endStr}, the IT team processed ${a.totalTasks} tasks with ${a.completed} completed (${a.completionPct}%) and ${a.overdue} overdue. '
        'SLA/on-time delivery is ${a.slaPct}%, avg resolution ${a.avgResolutionHours}h, ${a.reportCount} daily reports (${a.totalHours}h) across ${a.staffReported} reporting staff. '
        'Health score: ${a.healthScore ?? 'N/A'}/100.$dqNote';
    final sla = 'On-time/SLA stands at ${a.slaPct}% against ${a.completed} completed tasks; reopen rate ${a.reopenRate}%. ${a.slaPct < 60 ? 'Below target; review due-date realism and bottlenecks.' : 'Meets or close to target.'}';
    final cap = 'Capacity: ${a.staff.length} active non-admin staff in scope; ${a.staffReported} submitted reports. Compliance ${a.reportCompliancePct}% over ${a.workingDays} working days. '
        '${topStaff.isNotEmpty ? 'Top: ${topStaff.map((s) => '${s.name} (${s.score}, ${s.completed} done)').join('; ')}. ' : ''}'
        '${bottomStaff.isNotEmpty ? 'Needs support: ${bottomStaff.map((s) => '${s.name} (${s.score}, ${s.overdue} overdue)').join('; ')}.' : ''}';
    final bestCamp = a.campuses.isNotEmpty ? a.campuses.first : null;
    final worstCamp = a.campuses.isNotEmpty ? a.campuses.last : null;
    final campusText = 'Campus analysis: ${bestCamp != null ? 'Leading ${bestCamp.label} (score ${bestCamp.score}). ' : ''}${worstCamp != null && worstCamp.label != bestCamp?.label ? 'Lowest ${worstCamp.label} (${worstCamp.overdue} overdue).' : ''}';
    final risk = <String>[];
    if (overdueB.isNotEmpty) risk.add('${a.overdue} overdue: ${overdueB.map((b) => '${b.title} (${b.assignee}, ${b.daysOverdue}d)').join('; ')}.');
    if (blockedB.isNotEmpty) risk.add('${a.blocked} blocked: ${blockedB.map((b) => b.title).join('; ')}.');
    if (risk.isEmpty) risk.add('No critical overdue or blocked items outside tolerance.');
    final actions = <String>[
      if (a.slaPct < 80) 'P1 | IT Manager | Within 24h — Triage overdue & high-priority tasks.',
      if (worstCamp != null && worstCamp.overdue > 0) 'P1 | Campus Lead (${worstCamp.label}) | Within 48h — Clear ${worstCamp.overdue} overdue tasks.',
      if (a.dataQualityScore < 80) 'P1 | Super Admin | Within 3 days — Correct timestamp/data-quality issues.',
      if (a.reportCompliancePct < 80) 'P2 | Team Leads | Daily by 17:30 — Enforce daily report submission.',
      'P3 | All | Next period targets — Completion ≥90%, SLA ≥85%, Overdue <5%.',
    ];
    return {
      'sections': [
        {'title': '1. Executive Summary', 'body': [exec]},
        {'title': '2. SLA, Velocity & Delivery Quality', 'body': [sla]},
        {'title': '3. Capacity, Workload & Staffing', 'body': [cap]},
        {'title': '4. Campus & Department Comparative Analysis', 'body': [campusText]},
        {'title': '5. Risk Register & Operational Bottlenecks', 'bullets': risk},
        {'title': '6. Data Governance & Root-Cause Notes', 'body': ['Data quality ${a.dataQualityScore}%.']},
        {'title': '7. Recommendations & 7-Day Action Plan', 'bullets': actions},
      ],
    };
  }
}
