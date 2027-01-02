import '../widgets/common/sideways_row.dart';
import '../widgets/common/app_button_styles.dart';
import '../widgets/common/app_notice.dart';
import 'package:flutter/services.dart';
import '../utils/page_info_helper.dart';
import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart'
    show defaultTargetPlatform, kIsWeb, listEquals;
import '../utils/datetime_utils.dart';
import '../services/data/course_data_service.dart';
import '../services/data/data_freshness_service.dart';
import '../services/data/student_plan_sync.dart';
import '../services/data/user_settings_service.dart';
import '../services/ui/registration_window.dart'
    if (dart.library.js_interop) '../services/ui/registration_window_web.dart'
    as companion;
import '../widgets/plan_sync_status.dart';
import '../widgets/timetable/course_palette.dart';
import '../utils/design_constants.dart';
import 'package:flutter/material.dart';
import '../models/course.dart';
import '../models/timetable.dart';
import '../services/core/registration.dart';
import '../services/data/section_availability.dart';
import '../services/data/registration_access.dart';
import '../services/core/timetable_editor_controller.dart';
import '../services/core/timetable_repair_service.dart';
import '../services/core/clash_detector.dart';
import '../services/ui/toast_service.dart';
import '../widgets/week_print.dart';
import '../widgets/registration_backups.dart';
import '../widgets/registration_practice.dart';
import '../widgets/registration_tools.dart';
import '../widgets/common/app_dialog.dart';

part 'registration_checklist.dart';

class RegistrationScreen extends StatelessWidget {
  const RegistrationScreen({
    super.key,
    required this.editor,
    this.availabilityFactory,
  });
  final SectionAvailability Function(Timetable)? availabilityFactory;
  final TimetableEditorController editor;
  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: RegistrationAccess.instance,
    builder: (context, _) {
      // Replacing the active session disposes its reader, companion window
      // and progress subscriptions without discarding the editor's changes.
      if (RegistrationAccess.instance.showRegistration) {
        return _RegistrationSession(
          editor: editor,
          availabilityFactory: availabilityFactory,
        );
      }
      return Scaffold(
        appBar: AppBar(),
        body: Center(
          child:
              RegistrationAccess.instance.loading
                  ? const CircularProgressIndicator()
                  : const Text('Registration mode is temporarily off.'),
        ),
      );
    },
  );
}

class _RegistrationSession extends StatefulWidget {
  const _RegistrationSession({required this.editor, this.availabilityFactory});
  final SectionAvailability Function(Timetable)? availabilityFactory;
  final TimetableEditorController editor;
  @override
  State<_RegistrationSession> createState() => _RegistrationState();
}

class _RegistrationState extends State<_RegistrationSession> {
  late final session = Registration(widget.editor.currentTimetable!);
  Timetable get tt => session.week;
  final _counts = <String, int>{};
  bool _priority = false;
  StreamSubscription<List<String>>? _setupUpdates;
  Map<String, List<SelectedSection>> get _groups =>
      session.courseGroups(priority: _priority ? _counts : null);
  List<SelectedSection> get _ordered =>
      _groups.values.expand((group) => group).toList();
  final _settings = UserSettingsService();

  /// For each full section, the backups the student ranked for it.
  final _swaps = <String, List<HotSwap>>{};

  bool get _somethingMissing =>
      session.registered.difference(session.active).isNotEmpty;

  void _swap(String id, HotSwap swap) {
    final plan = swap.plan;
    final from =
        tt.selectedSections.where((s) => Registration.id(s) == id).firstOrNull;
    if (plan == null ||
        from == null ||
        _somethingMissing ||
        !identical(widget.editor.currentTimetable, tt) ||
        !session.allowsSwap(plan.newSections)) {
      return;
    }
    if (!widget.editor.sectionShuffle(plan.newSections)) return;
    if (swap.section == null) {
      // The rest still stand in, now for the backup itself.
      final rest = [
        for (final code
            in session.courseBackups[from.courseCode] ?? const <String>[])
          if (code != swap.code) code,
      ];
      if (rest.isNotEmpty) _settings.setElectiveBackups(swap.code, rest);
    }
    _cursor = Registration.id(swap.taken.first);
    ToastService.showSuccess(
      'Swapped to ${swap.code} ${swap.taken.map((s) => s.sectionId).join(', ')}. Now get it on ERP.',
    );
    refresh();
  }

  Future<void> _backups(SelectedSection item) async {
    session.courseBackups = _settings.electiveBackups;
    final order = await editFallbacks(
      context,
      session,
      item,
      availability: _availability,
      shortlist: _settings.electiveShortlist,
    );
    if (!mounted || order == null) return;
    await _saveBackups(item, order);
    if (mounted) refresh();
  }

  Future<void> _planBackups() async {
    session.courseBackups = _settings.electiveBackups;
    await chooseBackups(
      context,
      session,
      items: _ordered,
      shortlist: _settings.electiveShortlist,
      save: _saveBackups,
    );
    if (mounted) refresh();
  }

  Future<bool> _saveBackups(SelectedSection item, Backups order) async {
    if (!listEquals(
      order.courses,
      session.courseBackups[item.courseCode] ?? const [],
    )) {
      await _settings.setElectiveBackups(item.courseCode, order.courses);
      session.courseBackups = _settings.electiveBackups;
    }
    final ok = await session.saveChain(item, order.sections);
    if (!ok) ToastService.showError('Could not save backup order.');
    return ok;
  }

  Map<String, String> get _recovery {
    if (working || session.simulate.isNotEmpty || plans.isEmpty) return {};
    final best = plans.first;
    if (!session.allows(best.newSections)) return {};
    return {
      for (final c in best.changes)
        if (c.requested)
          '${c.courseCode} ${c.fromSectionId}':
              'Try ${c.toSectionId}${best.isDirect ? "" : " · +${best.collateralChanges.length} moves"}',
    };
  }

  final flexibility = <String, String>{};
  bool ready = false, limited = false, working = false;
  int generation = 0;
  List<TimetableRepairPlan> plans = [];
  StreamSubscription<List<String>>? _updates;

  late final _marks = session.store.synced(session.key);
  late final _catalogue = DataFreshnessService.timetable(tt.campus.code);
  bool _showing = false, _popup = false, _writing = false, _failed = false;
  String? _hint;
  final _history = <({String id, String before, String after, int edits})>[];

  /// Steps the editor could take back when this page opened. Those are its own.
  late final int _editsBefore;
  final _rows = <String, GlobalKey>{};
  String? _cursor;
  late final _availability =
      widget.availabilityFactory?.call(tt) ??
      SectionAvailability(campus: tt.campus.code, term: tt.term, plan: tt.id);
  Map<String, String> _labels = const {};
  void _availabilityChanged() {
    if (!mounted) return;
    setState(() => _labels = _availability.labels);
    _publish();
  }

  String? get _undoId {
    if (_history.isEmpty) return null;
    final last = _history.last;
    return session.status(last.id) == last.after ? last.id : null;
  }

  /// A swap made after the last mark, so it is what Undo takes back first.
  bool get _editIsLast =>
      widget.editor.undoRedo.undoDepth >
      (_undoId == null ? _editsBefore : _history.last.edits);

  VoidCallback? get _undo =>
      _writing || _saving
          ? null
          : _editIsLast
          ? _undoEdit
          : _undoId == null
          ? null
          : _undoMark;

  void _undoEdit() {
    final before = {for (final s in tt.selectedSections) Registration.id(s)};
    widget.editor.undo();
    refresh();
    final back = [
      for (final s in tt.selectedSections)
        if (!before.contains(Registration.id(s))) Registration.id(s),
    ];
    ToastService.showInfo(
      back.isEmpty ? 'Last change undone' : '${back.join(', ')} ${back.length == 1 ? 'is' : 'are'} back in your week',
    );
  }

  void _undoMark() {
    if (_writing || _undoId == null) return;
    final last = _history.removeLast();
    update(last.id, last.before, record: false);
    ToastService.showInfo('Mark undone for ${last.id}');
  }

  void _move(List<SelectedSection> items, int delta) {
    if (items.isEmpty) return;
    final index = items.indexWhere((s) => Registration.id(s) == _cursor);
    final next =
        index < 0
            ? (delta > 0 ? 0 : items.length - 1)
            : (index + delta) % items.length;
    final id = Registration.id(items[next]);
    setState(() => _cursor = id);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_list.hasClients) return;
      // The section column may be outside the list's build range.
      if (_rows[id]?.currentContext == null) {
        _list.jumpTo(_list.position.maxScrollExtent);
      }
      void reveal() {
        final row = _rows[id]?.currentContext;
        if (mounted && row != null) {
          Scrollable.ensureVisible(row, alignment: .45);
        }
      }

      if (_rows[id]?.currentContext == null) {
        WidgetsBinding.instance.addPostFrameCallback((_) => reveal());
      } else {
        reveal();
      }
    });
  }

  String _windowData() {
    final scheme = Theme.of(context).colorScheme;
    String hex(Color c) =>
        '#${(c.toARGB32() & 0xffffff).toRadixString(16).padLeft(6, "0")}';
    return jsonEncode(
      session.companionData(
        busy: _writing,
        ordered: _ordered,
        availability: _labels,
        recovery: _recovery,
        swaps:
            working || _somethingMissing
                ? const {}
                : {
                  for (final MapEntry(key: id, :value) in _swaps.entries)
                    if (session.closed.contains(id))
                      if (value.where((s) => s.plan != null).firstOrNull
                          case final best?)
                        id: best,
                },
        undo: _undoId,
        sync:
            _failed
                ? 'Save failed'
                : _writing
                ? 'Saving…'
                : switch (_marks?.state.value) {
                  null => 'Local',
                  PlanSyncState.checking => 'Checking…',
                  PlanSyncState.synced => 'Synced',
                  PlanSyncState.pending => 'Syncing…',
                  PlanSyncState.offline => 'Sync pending',
                  PlanSyncState.failed => 'Sync failed',
                },
        theme: {
          'bg': hex(scheme.surface),
          'ink': hex(scheme.onSurface),
          'accent': hex(scheme.primary),
          'on': hex(scheme.onPrimary),
          'danger': hex(scheme.error),
          'success': hex(AppDesign.success(context)),
          'warning': hex(AppDesign.warning(context)),
        },
      ),
    );
  }

  void _publish() {
    if (!_showing || !mounted) return;
    if (session.store.sync?.active == false) {
      companion.closeWindow();
      _showing = false;
      return;
    }
    companion.renderWindow(_windowData());
  }

  final _fits = GlobalKey();

  bool get _onPhone =>
      MediaQuery.sizeOf(context).shortestSide < 600 &&
      const {
        TargetPlatform.android,
        TargetPlatform.iOS,
      }.contains(defaultTargetPlatform);

  Future<void> _openCompanion() async {
    String result;
    try {
      _showing = true;
      result = await companion.openWindow(_windowData(), (id, state) {
        if (!mounted || !_showing) return;
        if (state == 'closed') {
          setState(() {
            _showing = false;
            _hint = null;
          });
        } else if (state == 'undo' &&
            id == _undoId &&
            identical(tt, widget.editor.currentTimetable) &&
            session.store.sync?.active != false) {
          _undoMark();
        } else if (state == 'swap') {
          final best = _swaps[id]?.where((s) => s.plan != null).firstOrNull;
          if (best != null &&
              !_writing &&
              session.store.sync?.active != false) {
            _swap(id, best);
          }
          _publish(); // or its buttons stay off
        } else if (!_writing &&
            session.active.contains(id) &&
            identical(tt, widget.editor.currentTimetable) &&
            session.store.sync?.active != false &&
            (state == 'open' ||
                session.status(id) == 'open' &&
                    (state == 'registered' || state == 'full'))) {
          update(id, state);
        }
      }, _popup);
    } catch (_) {
      result = 'blocked';
    }
    if (!mounted) return;
    setState(() {
      _showing = const ['floating', 'popup', 'active'].contains(result);
      _popup = result == 'retry';
      _hint = switch (result) {
        'floating' =>
          'Drag the window beside ERP. Keep Registration open here.',
        'popup' =>
          'Tile the new window beside ERP. Keep Registration open here.',
        'retry' =>
          'Floating window unavailable. Try a separate window instead.',
        'blocked' => 'Allow pop-ups for Tabulr or tile this page beside ERP.',
        _ => _hint,
      };
    });
  }

  @override
  void dispose() {
    _availability.dispose();
    widget.editor.removeListener(_coursesArrived);
    _marks?.state.removeListener(_publish);
    if (_showing) companion.closeWindow();
    _list.dispose();
    _setupUpdates?.cancel();
    _updates?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    _editsBefore = widget.editor.undoRedo.undoDepth;
    _availability.addListener(_availabilityChanged);
    _noCourses = tt.availableCourses.isEmpty;
    widget.editor.addListener(_coursesArrived);
    _marks?.state.addListener(_publish);
    _setupUpdates = session.store.synced(session.setupKey)?.watch((rows) {
      if (!mounted) return;
      session.applySetup(rows);
      if (ready) refresh();
    });
    _updates = _marks?.watch((rows) {
      if (!mounted) return;
      final previous = {for (final m in _history) m.id: session.status(m.id)};
      session.apply(rows);
      _history.removeWhere((m) => previous[m.id] != session.status(m.id));
      if (ready) refresh();
    });
    _updates?.onDone(() {
      if (mounted && _showing) {
        companion.closeWindow();
        setState(() {
          _showing = false;
          _hint = null;
        });
      }
    });
    session.load().then((_) {
      if (mounted) {
        setState(() => ready = true);
        refresh();
      }
    });
  }

  bool _noCourses = false;
  void _coursesArrived() {
    if (!_noCourses || tt.availableCourses.isEmpty || !mounted) return;
    _noCourses = false;
    if (ready) refresh();
  }

  Future<void> refresh() async {
    final token = ++generation;
    setState(() {
      plans = [];
      limited = false;
      flexibility.clear();
      _swaps.clear();
      session.courseBackups = _settings.electiveBackups;
      working = true;
    });
    _publish();
    _availability.select([
      for (final item in tt.selectedSections) item.courseCode,
      for (final item in tt.selectedSections)
        ...?session.courseBackups[item.courseCode],
    ]);
    // Without the course list, every section would look like it has no backup.
    if (tt.availableCourses.isEmpty) {
      setState(() => _noCourses = true); // _coursesArrived starts it again
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 16));
    if (!mounted || generation != token) return;
    if (session.blocked.isNotEmpty || session.simulate.isNotEmpty) {
      for (final id in {...session.blocked, ...session.simulate}) {
        _swaps[id] = session.hotSwaps(id);
      }
      plans = session.options(limited: () => limited = true);
    } else {
      final counts = <String, int>{};
      for (final item in tt.selectedSections) {
        final id = Registration.id(item);
        if (session.locked.contains(id)) continue;
        await Future<void>.delayed(const Duration(milliseconds: 4));
        if (!mounted || generation != token) return;
        var capped = false;
        // Count direct alternatives independently of the shorter repair list.
        final direct =
            TimetableRepairService.planClosures(
              tt,
              TimetableRepairPreferences(
                registered: session.locked,
                closed: {...session.closed, id},
                maxAdditionalChanges: 0,
              ),
              maxPlans: 200,
              onLimit: () => capped = true,
            ).length;
        if (direct > 0) {
          counts[id] = 2 + direct;
          flexibility[id] =
              '${capped ? "At least " : ""}$direct direct backup${direct == 1 ? "" : "s"} found';
          continue;
        }
        final options = TimetableRepairService.planClosures(
          tt,
          TimetableRepairPreferences(
            registered: session.locked,
            closed: {...session.closed, id},
          ),
          onLimit: () => capped = true,
        );
        counts[id] = options.isEmpty ? (capped ? 1 : 0) : 2;
        final ready =
            options.isNotEmpty
                ? null
                : [
                  for (final code
                      in session.courseBackups[item.courseCode] ??
                          const <String>[])
                    session.courseSwap(item.courseCode, code),
                ].where((s) => s.plan != null).firstOrNull;
        flexibility[id] =
            ready != null
                ? 'No other section fits · ${ready.code} is ready'
                : options.isEmpty
                ? (capped ? 'Search limit reached' : 'No backup found')
                : 'Needs ${options.first.collateralChanges.length} other move${options.first.collateralChanges.length == 1 ? '' : 's'}';
      }
      _counts
        ..clear()
        ..addAll(counts);
    }
    setState(() => working = false);
    _publish();
  }

  Future<void> update(String id, String state, {bool record = true}) async {
    if (state == 'test') {
      if (!session.simulate.remove(id)) {
        if (session.simulate.length >= 2) {
          ToastService.showInfo('Try up to two sections at a time.');
          return;
        }
        session.simulate.add(id);
      }
    } else {
      if (_writing) return;
      final before = session.status(id);
      if (before == state) return;
      if (record) {
        _history.add((id: id, before: before, after: state, edits: widget.editor.undoRedo.undoDepth));
      }
      if (state == 'full') session.simulate.clear();
      session.mark(id, state);
      if (mounted) setState(() {});
      refresh();
      await _persistMarks();
    }
    if (!mounted) return;
    if (state == 'test') {
      refresh();
    } else {
      setState(() {});
      _publish();
    }
    if ((session.simulate.contains(id) || state == 'full') &&
        _list.hasClients) {
      // To the weeks that still fit, past the summary: on a phone their button
      // was two swipes further down. They are only built once the top is.
      final still = MediaQuery.disableAnimationsOf(context);
      _list.jumpTo(0);
      await WidgetsBinding.instance.endOfFrame;
      final fits = _fits.currentContext;
      if (fits == null || !fits.mounted) return;
      await Scrollable.ensureVisible(
        fits,
        duration: still ? Duration.zero : const Duration(milliseconds: 280),
        curve: Curves.easeOutCubic,
      );
    }
  }

  String line(SelectedSection item) {
    final c =
        tt.availableCourses
            .where((c) => c.courseCode == item.courseCode)
            .firstOrNull;
    final code = session.comCode(item, c);
    return [
      Registration.id(item),
      if (code != null && code > 0) 'COM $code',
      TimeSlotInfo.compactSchedule(item.section.schedule),
      item.section.instructor,
    ].where((s) => s.isNotEmpty).join(' · ');
  }

  Future<void> copy(String s) =>
      ToastService.copy(s, 'Copied registration details');

  Future<void> reset() async {
    final confirmed = await AppDialog.confirm(
      context: context,
      title: 'Reset registration?',
      message:
          session.store.sync == null
              ? 'Clear recorded closures and locks for this timetable. The current week becomes your starting plan. Backup preferences stay saved.'
              : 'Clear closures and locks for this timetable on all devices? The current week becomes your starting plan. Backup preferences stay saved.',
      confirmLabel: 'Reset',
    );
    if (!mounted || !confirmed) return;
    if (_writing) return;
    _history.clear();
    session.registered.clear();
    session.closed.clear();
    session.simulate.clear();
    await _persistMarks(resetBaseline: true);
    if (mounted) refresh();
  }

  Future<void> _persistMarks({bool resetBaseline = false}) async {
    _writing = true;
    _failed = false;
    _publish();
    try {
      final results = await Future.wait([
        session.save(),
        session.saveBaseline(reset: resetBaseline),
      ]);
      _failed = results.contains(false);
    } catch (_) {
      _failed = true;
    } finally {
      _writing = false;
    }
    if (_failed && mounted) {
      ToastService.showError('Could not store registration progress.');
    }
  }

  final _list = ScrollController();
  bool _pendingOnly = false;
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final editor = widget.editor;
    final groups = _groups;
    final sections = groups.values.expand((group) => group).toList();
    final scheme = Theme.of(context).colorScheme;
    final missing = editor.service.getIncompleteSelectionWarnings(
      sections,
      tt.availableCourses,
    );
    final conflicts = ClashDetector.detectClashes(
      sections,
      tt.availableCourses,
    );
    final stale = session.registered.difference(session.active);
    final done =
        sections.isNotEmpty &&
        session.locked.length == sections.length &&
        missing.isEmpty &&
        stale.isEmpty &&
        conflicts.isEmpty;
    final wide =
        MediaQuery.sizeOf(context).width >= 980 &&
        MediaQuery.textScalerOf(context).scale(1) <= 1.25;
    final palette = CoursePalette.forSections(context, sections);
    final pending =
        sections
            .where((s) => !session.locked.contains(Registration.id(s)))
            .toList();
    final visible = _pendingOnly ? pending : sections;

    void prioritize(bool value) {
      setState(() => _priority = value);
      _publish();
    }

    Widget actions() => Row(
      children: [
        Expanded(
          child: FilledButton.icon(
            style:
                done || _saving || session.closed.isEmpty
                    ? AppButtonStyles.prominent
                    : AppButtonStyles.prominent.copyWith(
                      backgroundColor: const WidgetStatePropertyAll(
                        Colors.transparent,
                      ),
                      foregroundColor: WidgetStatePropertyAll(
                        Theme.of(context).colorScheme.primary,
                      ),
                      side: WidgetStatePropertyAll(
                        BorderSide(
                          color: Theme.of(context).colorScheme.outline,
                        ),
                      ),
                    ),
            icon: Icon(
              done ? Icons.task_alt_rounded : Icons.save_outlined,
              size: 19,
            ),
            onPressed:
                _saving
                    ? null
                    : () async {
                      setState(() => _saving = true);
                      final saved = await editor.saveTimetable();
                      if (!context.mounted) return;
                      setState(() => _saving = false);
                      // Halfway through, there is more to mark here.
                      if (saved && done) Navigator.pop(context);
                    },
            label: Text(
              _saving
                  ? 'Saving…'
                  : done
                  ? 'Save this timetable'
                  : 'Save current plan',
            ),
          ),
        ),
      ],
    );

    final summary = _summary(context, wide, done);
    final checklist = ListView(
      controller: _list,
      padding: EdgeInsets.fromLTRB(
        wide ? 0 : 16,
        wide ? 0 : 12,
        wide ? 0 : 16,
        28,
      ),
      children: [
        if (!wide) summary,
        for (final warning in missing) _notice(warning),
        if (conflicts.isNotEmpty)
          _notice(
            '${conflicts.length} clash${conflicts.length == 1 ? '' : 'es'} to review in the editor',
          ),
        for (final id in stale)
          ListTile(
            title: Text('You got $id on ERP, but it is missing here'),
            trailing: TextButton(
              onPressed: () => update(id, 'open'),
              child: const Text('Unlock'),
            ),
          ),
        if (session.closed.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final id in session.closed)
                InputChip(
                  label: Text('$id full'),
                  onDeleted: () => update(id, 'open'),
                  deleteButtonTooltipMessage: 'Reopen $id',
                ),
            ],
          ),
          // The alternatives below bring their own space.
          if (session.simulate.isEmpty && session.blocked.isEmpty)
            const SizedBox(height: 16),
        ],
        if (session.simulate.isNotEmpty || session.blocked.isNotEmpty)
          KeyedSubtree(key: _fits, child: _alternatives(stale.isEmpty)),
        if (sections.isEmpty)
          const Padding(
            padding: EdgeInsets.all(24),
            child: Text('Add a course in the editor first.'),
          )
        else ...[
          if (wide)
            SidewaysRow.of([
              if (wide)
                Text('Sections', style: Theme.of(context).textTheme.titleLarge),
              // Always there: appearing after a mark, it pushed the list down.
              TextButton.icon(
                onPressed: _undo,
                icon: const Icon(Icons.undo_rounded, size: 17),
                label: const Text('Undo'),
              ),
              if (MediaQuery.sizeOf(context).width >= 640)
                Tooltip(
                  message:
                      '↑ ↓ Move · S Got it · F Full · R Reopen · Ctrl/⌘ Z Undo',
                  triggerMode: TooltipTriggerMode.tap,
                  child: Icon(
                    Icons.keyboard_outlined,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              FilterChip(
                label: Text('Remaining (${pending.length})'),
                selected: _pendingOnly,
                onSelected: (value) => setState(() => _pendingOnly = value),
              ),
              FilterChip(
                label: const Text('Fewest backups first'),
                selected: _priority,
                onSelected: prioritize,
              ),
            ]),
          SizedBox(height: wide ? 10 : 4),
          if (_priority)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(
                'Courses with the fewest options for a remaining section come first.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          SizedBox(
            height: 2,
            child: working ? const LinearProgressIndicator(minHeight: 2) : null,
          ),
          if (visible.isEmpty)
            const Padding(
              padding: EdgeInsets.all(22),
              child: Text('You have every section on ERP.'),
            ),
          // Build as one column so keyboard navigation can reveal any row.
          Column(
            spacing: 12,
            children: [
              for (final group in groups.values)
                if (!_pendingOnly || group.any(pending.contains))
                  _courseGroup(group, palette.colorFor(group.first.courseCode)),
            ],
          ),
        ],
        if (!wide) ...[const SizedBox(height: 16), _about(context)],
      ],
    );

    void markCurrent(String state) {
      final id = _cursor;
      if (id == null ||
          !visible.any((s) => Registration.id(s) == id) ||
          _writing) {
        return;
      }
      if (state != 'open' && session.status(id) != 'open') return;
      if (_pendingOnly && state == 'registered') _move(visible, 1);
      update(id, state);
    }

    return CallbackShortcuts(
      bindings: {
        if (ready) ...{
          const SingleActivator(LogicalKeyboardKey.arrowDown):
              () => _move(visible, 1),
          const SingleActivator(LogicalKeyboardKey.arrowUp):
              () => _move(visible, -1),
          const SingleActivator(LogicalKeyboardKey.keyS, includeRepeats: false):
              () => markCurrent('registered'),
          const SingleActivator(LogicalKeyboardKey.keyF, includeRepeats: false):
              () => markCurrent('full'),
          const SingleActivator(LogicalKeyboardKey.keyR, includeRepeats: false):
              () => markCurrent('open'),
          const SingleActivator(
                LogicalKeyboardKey.keyZ,
                control: true,
                includeRepeats: false,
              ):
              () => _undo?.call(),
          const SingleActivator(
                LogicalKeyboardKey.keyZ,
                meta: true,
                includeRepeats: false,
              ):
              () => _undo?.call(),
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          appBar: AppBar(
            title: const FittedBox(
              fit: BoxFit.scaleDown,
              child: Text('Registration'),
            ),
            actions: [
              if (!wide) ...[
                IconButton(
                  tooltip: 'Undo',
                  onPressed: _undo,
                  icon: const Icon(Icons.undo_rounded),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Registration options',
                  onSelected: (value) {
                    switch (value) {
                      case 'sort':
                        prioritize(!_priority);
                      case 'copy':
                        copy(sections.map(line).join('\n'));
                      case 'reset':
                        reset();
                    }
                  },
                  itemBuilder:
                      (_) => [
                        CheckedPopupMenuItem(
                          value: 'sort',
                          checked: _priority,
                          child: const Text('Fewest backups first'),
                        ),
                        PopupMenuItem(
                          value: 'copy',
                          enabled: sections.isNotEmpty,
                          child: const Text('Copy registration details'),
                        ),
                        PopupMenuItem(
                          value: 'reset',
                          enabled: ready && !_writing,
                          child: const Text('Reset registration'),
                        ),
                      ],
                ),
              ] else ...[
                IconButton(
                  tooltip: 'Copy registration details',
                  onPressed:
                      sections.isEmpty
                          ? null
                          : () => copy(sections.map(line).join('\n')),
                  icon: const Icon(Icons.copy_all_outlined),
                ),
                IconButton(
                  tooltip: 'Reset registration',
                  onPressed: ready && !_writing ? reset : null,
                  icon: const Icon(Icons.restart_alt),
                ),
              ],
              PageInfoHelper.infoButton(context, PageInfoHelper.registration),
              const SizedBox(width: 6),
            ],
          ),
          bottomNavigationBar:
              wide || !ready || sections.isEmpty
                  ? null
                  : SafeArea(
                    top: false,
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                      child: actions(),
                    ),
                  ),
          body:
              !ready
                  ? const Center(child: CircularProgressIndicator())
                  : SafeArea(
                    child: Center(
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: wide ? 1170 : 740,
                        ),
                        child:
                            wide
                                ? Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    24,
                                    22,
                                    24,
                                    0,
                                  ),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      SizedBox(
                                        width: 322,
                                        child: Column(
                                          children: [
                                            Flexible(
                                              child: SingleChildScrollView(
                                                child: summary,
                                              ),
                                            ),
                                            if (sections.isNotEmpty) ...[
                                              const SizedBox(height: 14),
                                              actions(),
                                              const SizedBox(height: 12),
                                            ],
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 28),
                                      Expanded(child: checklist),
                                    ],
                                  ),
                                )
                                : checklist,
                      ),
                    ),
                  ),
        ),
      ),
    );
  }

  Widget _summary(BuildContext context, bool wide, bool done) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final count = tt.selectedSections.length;
    final marked = session.locked.length;
    final accent = done ? AppDesign.success(context) : scheme.primary;
    final total = widget.editor.currentTotalCredits();
    final credits =
        _noCourses
            ? '—'
            : total == total.round()
            ? total.toStringAsFixed(0)
            : total.toString();
    return Material(
      color: AppDesign.cardColor(context),
      borderRadius: AppDesign.cardBorderRadius(context),
      child: Padding(
        padding:
            wide
                ? const EdgeInsets.all(22)
                : const EdgeInsets.fromLTRB(10, 4, 10, 0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (!wide) ...[
              Row(
                children: [
                  Expanded(
                    child: Tooltip(
                      message: '${tt.name} · $credits ${tt.creditBasis.label}',
                      child: Text(
                        tt.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  if (_availability.enabled)
                    _refreshMenu()
                  else
                    Text(
                      '$credits ${tt.creditBasis.label}',
                      style: theme.textTheme.bodySmall,
                    ),
                ],
              ),
              Wrap(
                spacing: 10,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    '$marked / $count',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const Text('on ERP'),
                  FilterChip(
                    visualDensity: VisualDensity.compact,
                    showCheckmark: false,
                    label: Text('Remaining (${count - marked})'),
                    selected: _pendingOnly,
                    onSelected: (v) => setState(() => _pendingOnly = v),
                  ),
                ],
              ),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      tt.name,
                      style: theme.textTheme.titleLarge,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '$credits ${tt.creditBasis.label}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Center(
                child: WeekPrint(
                  sections: tt.selectedSections,
                  tile: const Size(34, 15),
                  dayLetters: true,
                ),
              ),
              const SizedBox(height: 22),
              Row(
                children: [
                  Text(
                    '$marked / $count',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: accent,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Text('on ERP'),
                  const SizedBox(width: 10),
                  const Spacer(),
                  if (done) Icon(Icons.verified_rounded, color: accent),
                ],
              ),
            ],
            const SizedBox(height: 8),
            LinearProgressIndicator(
              value: count == 0 ? 0 : marked / count,
              minHeight: wide ? 7 : 3,
              borderRadius: AppDesign.pillBorderRadius,
              color: accent,
              backgroundColor: scheme.onSurface.withAlpha(24),
            ),
            if (wide) const SizedBox(height: 14),
            if (!wide) PlanSyncStatus(_marks, label: 'Progress'),
            // A phone has no room for a second window.
            if (kIsWeb && count > 0 && !_onPhone) ...[
              Row(
                children: [
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: _openCompanion,
                      icon: const Icon(
                        Icons.picture_in_picture_alt_rounded,
                        size: 19,
                      ),
                      label: Text(
                        _showing
                            ? 'Show companion'
                            : _popup
                            ? 'Open separate window'
                            : 'Use beside ERP',
                      ),
                    ),
                  ),
                  if (!_showing && !_popup)
                    IconButton(
                      tooltip: 'Open a separate window for split screen',
                      onPressed: () {
                        _popup = true;
                        _openCompanion();
                      },
                      icon: const Icon(Icons.vertical_split_outlined, size: 20),
                    ),
                ],
              ),
              if (_hint != null)
                Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: Text(
                    _hint!,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontSize: 13,
                      height: 1.45,
                      letterSpacing: 0,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              if (wide) const SizedBox(height: 12),
            ],
            if (_availability.enabled && wide) _refreshMenu(),
            if (_availability.enabled && _availability.needsAttention)
              AppNotice.inline(_availability.message, tone: NoticeTone.warning),
            if (count > 0)
              RegistrationPrepare(
                session,
                onBackups: ready && !_noCourses ? _planBackups : null,
              ),
            if (wide) ...[
              Divider(
                height: 24,
                thickness: 1,
                color: AppDesign.dividerColor(context),
              ),
              PlanSyncStatus(_marks, label: 'Progress'),
              const SizedBox(height: 6),
              _about(context),
            ],
          ],
        ),
      ),
    );
  }

  /// How fresh the sections are, and what this page can't do.
  Widget _about(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final caption = theme.textTheme.bodyMedium?.copyWith(
      fontSize: 12.5,
      height: 1.45,
      letterSpacing: 0,
      color: scheme.onSurfaceVariant,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        FutureBuilder<StudentCheck>(
          future: _catalogue,
          builder: (_, snapshot) {
            final check = snapshot.data;
            final date = check?.stamp?.toLocal();
            final status =
                check == null
                    ? 'Checking catalogue…'
                    : !check.reached
                    ? 'Catalogue update unverified'
                    : date == null
                    ? 'Catalogue date unavailable'
                    : 'Latest upload ${formatDayMonthYear(date)} · ${TimeOfDay.fromDateTime(date).format(context)}';
            final file = CourseDataService().sourceFor(tt.campus)?.file;
            return Text(
              [tt.campus.displayName, if (file != null) file, status].join(' · '),
              style: caption,
            );
          },
        ),
        const SizedBox(height: 6),
        Text(
          'Confirm and register on ERP. Your marks track progress separately from shared reports. Save current plan saves your Tabulr edits. Progress syncs separately when signed in.',
          style: caption,
        ),
      ],
    );
  }

  Widget _notice(String message) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: AppNotice.inline(message, tone: NoticeTone.warning),
  );

  Widget _alternatives(bool canApply) {
    final theme = Theme.of(context);
    final practice = session.simulate.isNotEmpty;
    final color =
        practice ? theme.colorScheme.primary : AppDesign.warning(context);
    return Container(
      margin: const EdgeInsets.only(top: 14, bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: color.withAlpha(16),
        border: Border.all(color: color.withAlpha(80)),
        borderRadius: AppDesign.cardBorderRadius(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          OverflowBar(
            alignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    practice ? Icons.science_outlined : Icons.alt_route,
                    color: color,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      practice
                          ? 'Rehearsal'
                          : _swaps.values.any((s) => s.isNotEmpty)
                          ? 'Swap it out'
                          : 'Weeks that still fit',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                ],
              ),
              if (practice)
                TextButton(
                  onPressed: () {
                    session.simulate.clear();
                    refresh();
                  },
                  child: const Text('End rehearsal'),
                ),
            ],
          ),
          if (practice) ...[
            Text('What if ${session.simulate.join(" and ")} filled up?'),
            const SizedBox(height: 4),
            Text(
              'This is only a try-out. Your timetable hasn’t changed.',
              style: theme.textTheme.bodySmall,
            ),
          ],
          if (_swaps.values.any((s) => s.isNotEmpty)) ...[
            HotSwapList(
              _swaps,
              availability: _labels,
              onSwap: practice || !canApply ? null : _swap,
            ),
            const SizedBox(height: 8),
            Text('Other weeks that fit', style: theme.textTheme.titleMedium),
          ],
          if (!working && plans.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                'Recommended · ${plans.first.isDirect ? "Direct swap" : "${plans.first.collateralChanges.length} other move${plans.first.collateralChanges.length == 1 ? '' : 's'}"}'
                '${session.fallbacks.values.any((v) => v.isNotEmpty) ? " · Backup order considered" : ""}',
                style: theme.textTheme.labelLarge?.copyWith(color: color),
              ),
            ),
          if (_noCourses) const Text('Waiting for the course list…'),
          if (!practice && !canApply)
            _notice(
              'Unlock the missing sections above to use one of these weeks.',
            ),
          if (!working && plans.isEmpty)
            _notice(
              session.explainFailure() ??
                  'No other week fits, even after moving two more classes. Undo a mark or swap a course.',
            ),
          if (limited)
            _notice('Search limit reached. More combinations may exist.'),
          for (final (index, plan) in plans.indexed)
            Card(
              child: ExpansionTile(
                key: ValueKey(plan),
                initiallyExpanded: index == 0,
                title: Text(plan.changes.map((c) => c.summary).join('\n')),
                subtitle: Text(
                  '${plan.instructorChangeCount} instructor change${plan.instructorChangeCount == 1 ? '' : 's'} · ${plan.lostFreeDays.length} free day${plan.lostFreeDays.length == 1 ? '' : 's'} lost',
                ),
                children: [
                  if (!practice)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          FilledButton(
                            onPressed:
                                !canApply
                                    ? null
                                    : () {
                                      if (!identical(
                                            widget.editor.currentTimetable,
                                            tt,
                                          ) ||
                                          !session.allows(plan.newSections)) {
                                        return;
                                      }
                                      if (widget.editor.sectionShuffle(
                                        plan.newSections,
                                      )) {
                                        refresh();
                                      }
                                    },
                            child: const Text('Use this week'),
                          ),
                          for (final c in plan.changes)
                            if (c.toSectionId != null)
                              TextButton(
                                onPressed:
                                    () => update(
                                      '${c.courseCode} ${c.toSectionId}',
                                      'full',
                                    ),
                                child: Text(
                                  '${c.courseCode} ${c.toSectionId} full too',
                                ),
                              ),
                        ],
                      ),
                    ),
                  WeekPrint(
                    sections: plan.newSections,
                    compareWith: tt.selectedSections,
                    dayLetters: true,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
