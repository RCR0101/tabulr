import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';

import '../../constants/app_constants.dart';
import '../../models/admin_todo.dart';
import '../../models/cdc_slot.dart';
import '../../models/course.dart';
import '../../models/data_freshness.dart';
import '../../services/data/acad_drives_service.dart';
import '../../services/data/admin_data_service.dart';
import '../../services/data/branch_structure_service.dart';
import '../../services/data/bug_report_service.dart';
import '../../services/data/campus_service.dart';
import '../../services/data/config_service.dart';
import '../../services/ui/secure_logger.dart';
import '../../utils/design_constants.dart';
import '../common/app_tappable.dart';
import 'admin_workspace.dart';

/// Everything waiting on an admin, first on the dashboard.
class AdminTodoPanel extends StatefulWidget {
  const AdminTodoPanel({super.key, required this.freshness, required this.onOpen, this.itemsForTest});

  final Future<List<FreshnessRow>> freshness;
  final void Function(AdminTodo todo) onOpen;
  final List<AdminTodo>? itemsForTest;

  @override
  State<AdminTodoPanel> createState() => _AdminTodoPanelState();
}

class _AdminTodoPanelState extends State<AdminTodoPanel> {
  final _subs = <StreamSubscription<int>>[];
  int _bugs = 0, _drives = 0, _files = 0, _chambers = 0;
  String? _chamberCampus; // the page opens on a campus that has one
  List<FreshnessRow>? _rows;
  List<AdminTodo> _checks = const [];
  bool _checking = true;

  @override
  void initState() {
    super.initState();
    if (widget.itemsForTest != null) return;
    _count(BugReportService().attentionCount(), (n) => _bugs = n);
    _count(AcadDrivesService().pendingSubmissions().map((d) => d.length), (n) => _drives = n);
    _count(AcadDrivesService().openReports().map((d) => d.length), (n) => _files = n);
    _count(AdminDataService().pendingChamberSuggestions().map((docs) {
      _chamberCampus = docs.firstOrNull?.data()['campus'] as String?;
      return docs.length;
    }), (n) => _chambers = n);
    widget.freshness.then((rows) {
      if (mounted) setState(() => _rows = rows);
    });
    _check();
  }

  void _count(Stream<int> stream, void Function(int) set) => _subs.add(stream.listen(
        (n) => setState(() => set(n)),
        onError: (Object e) => SecureLogger.warning('ADMIN', 'To-do count failed', {'error': '$e'}),
      ));

  @override
  void dispose() {
    for (final s in _subs) {
      s.cancel();
    }
    super.dispose();
  }

  Future<void> _check() async {
    try {
      final found = await _checkTimetables(await widget.freshness);
      if (mounted) setState(() => _checks = found);
    } catch (e) {
      SecureLogger.warning('ADMIN', 'Timetable checks failed', {'error': '$e'});
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  /// One read per campus. A campus still on last term's booklet is skipped:
  /// that is its own to-do, and everything else would follow from it.
  static Future<List<AdminTodo>> _checkTimetables(List<FreshnessRow> rows) async {
    final config = ConfigService();
    await config.loadSemesterDates();
    final uploaded = rows.firstWhere((r) => r.page == AdminPage.timetable).stamps;
    final now = DateTime.now();
    final core = await _currentCore(config.currentTerm.isEmpty ? expectedTerm(now) : config.currentTerm);
    final out = <AdminTodo>[];
    for (final campus in CampusConstants.ids) {
      final label = CampusConstants.labels[campus]!;
      final raw = (await CampusService.timetableBundleRef(FirebaseFirestore.instance, campus).get())
          .data()?['coursesJson'] as String?;
      if (raw == null) {
        out.add(AdminTodo(
          title: '$label loads slowly for students',
          detail: 'Switch to $label and open a timetable once. That saves a fast copy for everyone.',
        ));
        continue;
      }
      if (freshnessOf(uploaded[campus], now) != Freshness.current) continue;
      out.addAll(timetableTodos(
        campus: campus,
        campusLabel: label,
        courses: [
          for (final c in jsonDecode(raw) as List)
            Course.fromJson(Map<String, dynamic>.from(c as Map), courseCode: c['__code'] as String?),
        ],
        coreByBranch: core,
        semesterStart: config.semesterStart,
        semesterEnd: config.semesterEnd,
      ));
    }
    return out;
  }

  /// What each branch's present students take this term. Years 1 to 4 joined in
  /// different years, so each reads its own curriculum.
  static Future<Map<String, List<CdcSlot>>> _currentCore(String term) async {
    final startYear = int.parse(term.split('-').first);
    final service = BranchStructureService();
    return {
      for (final branch in await service.getAvailableBranches())
        branch: [
          for (var year = 1; year <= 4; year++)
            ...CdcSlot.parseAll(
              (await service.getBranchData(branch, batch: startYear - year + 1))
                      .cdcs['$year-${term.endsWith('2') ? 2 : 1}'] ??
                  const [],
            ),
        ],
    };
  }

  List<AdminTodo> get _items {
    final config = ConfigService();
    final items = [
      if (_rows case final rows?)
        ...datasetTodos(
          rows,
          DateTime.now(),
          campusLabels: CampusConstants.labels,
          currentTerm: config.currentTerm,
          semesterEnd: config.semesterEnd,
          endsemStart: config.endsemStart,
        ),
      if (_bugs > 0)
        AdminTodo(
          title: '${countOf(_bugs, 'bug report')} to answer',
          detail: 'New, or the student wrote back.',
          page: AdminPage.bugs,
        ),
      if (_drives > 0)
        AdminTodo(
          title: '${countOf(_drives, 'drive link')} to review',
          detail: 'Students want these added to Acad Drives.',
          page: AdminPage.drives,
        ),
      if (_files > 0)
        AdminTodo(
          title: '${countOf(_files, 'file report')} to check',
          detail: 'Broken or misfiled files in Acad Drives.',
          page: AdminPage.drives,
        ),
      if (_chambers > 0)
        AdminTodo(
          title: '${countOf(_chambers, 'chamber correction')} from students',
          detail: 'Accept or reject them in Professor Chambers.',
          page: AdminPage.chambers,
          campus: _chamberCampus,
        ),
      ..._checks,
    ];
    return [...items.where((t) => t.urgent), ...items.where((t) => !t.urgent)];
  }

  @override
  Widget build(BuildContext context) {
    final items = widget.itemsForTest ?? _items;
    final busy = widget.itemsForTest == null && (_checking || _rows == null);
    return AdminSection(
      title: 'To do',
      subtitle: items.isEmpty
          ? (busy ? 'Checking…' : 'Nothing waiting on you')
          : countOf(items.length, 'thing needs a look', 'things need a look'),
      trailing: busy
          ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
          : Icon(
              items.isEmpty ? Icons.check_circle_outline_rounded : Icons.checklist_rounded,
              size: 20,
              color: Theme.of(context).colorScheme.primary,
            ),
      padding: EdgeInsets.zero,
      child: Column(
        children: [
          if (items.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AppDesign.spacingMd),
              child: Text(
                busy ? 'Looking at each campus.' : 'Every dataset is up to date and every queue is empty.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: AppDesign.muted(context)),
              ),
            ),
          for (final (i, t) in items.indexed) ...[
            if (i > 0) Divider(height: 1, color: AppDesign.dividerColor(context)),
            _TodoRow(todo: t, onTap: t.page == null ? null : () => widget.onOpen(t)),
          ],
        ],
      ),
    );
  }
}

class _TodoRow extends StatelessWidget {
  const _TodoRow({required this.todo, this.onTap});

  final AdminTodo todo;
  final VoidCallback? onTap;

  static IconData _icon(AdminPage? page) => switch (page) {
        AdminPage.timetable => Icons.schedule_rounded,
        AdminPage.calendar || AdminPage.semesterDates => Icons.event_note_rounded,
        AdminPage.seating => Icons.event_seat_rounded,
        AdminPage.professors || AdminPage.chambers => Icons.person_rounded,
        AdminPage.archive => Icons.archive_rounded,
        AdminPage.bugs => Icons.bug_report_rounded,
        AdminPage.drives => Icons.add_link_rounded,
        AdminPage.curriculum => Icons.auto_stories_rounded,
        null => Icons.speed_rounded,
        _ => Icons.menu_book_rounded,
      };

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final color = todo.urgent ? AppDesign.warning(context) : Theme.of(context).colorScheme.primary;
    final row = Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppDesign.spacingMd, vertical: AppDesign.spacingSm + 4),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: AppDesign.innerBorderRadius(context),
            ),
            child: Icon(_icon(todo.page), size: 18, color: color),
          ),
          const SizedBox(width: AppDesign.spacingSm + 4),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(todo.title, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
                const SizedBox(height: AppDesign.spacingXxs),
                Text(todo.detail, style: text.bodySmall?.copyWith(color: AppDesign.muted(context))),
              ],
            ),
          ),
          if (onTap != null) Icon(Icons.chevron_right_rounded, color: AppDesign.muted(context)),
        ],
      ),
    );
    if (onTap == null) return row;
    return AppTappable(borderRadius: BorderRadius.zero, onTap: onTap, child: row);
  }
}
