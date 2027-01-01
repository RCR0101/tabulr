import '../widgets/common/app_button_styles.dart';
import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import '../models/timetable.dart';
import '../services/core/plan_journal.dart';
import '../services/core/timetable_editor_controller.dart';
import '../services/core/timetable_service.dart';
import '../services/core/clash_detector.dart';
import '../services/data/student_plan_sync.dart';
import '../services/ui/toast_service.dart';
import '../utils/datetime_utils.dart';
import '../utils/design_constants.dart';
import '../utils/page_info_helper.dart';
import '../widgets/plan_sync_status.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/app_button.dart';
import '../widgets/common/app_menu_choice.dart';
import '../widgets/timetable_widget.dart';
import '../widgets/week_print.dart';

class PlanHistoryScreen extends StatefulWidget {
  const PlanHistoryScreen({super.key, this.editor, this.repair});
  final TimetableEditorController? editor;
  final void Function(({String code,String id}))? repair;
  @override
  State<PlanHistoryScreen> createState() => _History();
}

class _History extends State<PlanHistoryScreen> {
  late final journal = widget.editor?.journal ?? PlanJournal(StudentStore.current(),'');
  List<PlanVersion>? versions;
  List<List> changes = [];
  bool _tells = true;
  bool busy = false;
  Timetable? get week => widget.editor?.currentTimetable;

  final _updates = <StreamSubscription<List<String>>>[];

  @override
  void dispose() {
    for (final sub in _updates) {
      sub.cancel();
    }
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    if (week != null) {
      for (final item in [journal.syncedDraft, journal.store.synced('checkpoints.${journal.id}')]) {
        if (item != null) {
          _updates.add(item.watch((_) {
            if (mounted) load();
          }));
        }
      }
    }
    load();
  }

  int _load = 0;
  List<PlanVersion> _drafts = [], _named = [], _automatic = [];
  Future<void> load() async {
    final turn = ++_load;
    final [drafts, named] = await Future.wait([
      if (week != null) journal.entries('draft') else Future.value(<PlanVersion>[]),
      if (week != null && journal.store.sync != null) journal.entries('checkpoints')
          else Future.value(<PlanVersion>[]),
    ]);
    final history = week == null ? <PlanVersion>[] : await journal.entries('history');
    final rows = week == null ? await journal.entries('trash') : [...drafts, ...named, ...history];
    bool automatic(PlanVersion v) => journal.store.sync != null ||
        v.name == 'Before save' || v.name == 'Conflicting edits';
    final updates = await journal.store.list('changes.${journal.id}');
    final tells = await journal.tellsOfDrafts();
    if (mounted && turn == _load) { setState(() {
      _drafts = drafts;
      _named = [...named, ...history.where((v) => !automatic(v))];
      _automatic = history.where(automatic).toList();
      versions = rows;
      _tells = tells;
      changes = updates.map((s)=>jsonDecode(s) as List).toList();
    }); }
  }

  Future<void> checkpoint() async {
    final name = await AppDialog.input(context:context,title:'Save checkpoint',hint:'Name',initialValue:'Before registration',confirmLabel:'Keep');
    if (!mounted || name == null || name.trim().isEmpty) return;
    setState(() => busy = true);
    try {
      if (!await journal.checkpoint(week!, name.trim())) {
        ToastService.showError('No room for this checkpoint');
      }
      if (mounted) await load();
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<void> copy(PlanVersion row) async {
    final source = row.week;
    if (busy) return;
    setState(()=>busy=true);
    try {
      await TimetableService().duplicateTimetable(source,'${source.name} (${row.name})');
      ToastService.showSuccess('Saved as “${source.name} (${row.name})”');
      if(mounted) Navigator.pop(context);
    } catch(e) {
      ToastService.showError('Could not recover a copy. Try again.');
    } finally {
      if(mounted) setState(()=>busy=false);
    }
  }

  Future<void> restore(PlanVersion row) async {
    final saved = row.week;
    final editor = widget.editor!;
    final tt = week!;
    if (tt.id != saved.id || tt.campus != saved.campus || tt.term != saved.term ||
        tt.projectCount != saved.projectCount) {
      ToastService.showInfo('This version is from another term or has other projects, so it can’t replace this week.',
          actionLabel: 'Save as new', onAction: () => copy(row));
      return;
    }
    final selected = <SelectedSection>[];
    for (final item in saved.selectedSections) {
      final c = tt.availableCourses.where((c)=>c.courseCode==item.courseCode).firstOrNull;
      final s = c?.sections.where((s)=>s.sectionId==item.sectionId).firstOrNull;
      if(s==null) {
        ToastService.showInfo('${item.courseCode} ${item.sectionId} is no longer offered, so this version can’t be restored.',
            actionLabel: 'Save as new', onAction: () => copy(row));
        return;
      }
      selected.add(SelectedSection(courseCode:item.courseCode, sectionId:item.sectionId, section:s, comCode:item.comCode));
    }
    final draft = _drafts.contains(row);
    if (draft) journal.resumeDraft(row);
    editor.edit('Restore version',(t) {
      t.creditBasis=saved.creditBasis;
      t.selectedSections..clear()..addAll(selected);
      t.clashWarnings..clear()..addAll(ClashDetector.detectClashes(selected,t.availableCourses));
    });
    Navigator.pop(context);
    ToastService.showSuccess('Restored with today’s class times. Save to keep it.',
        actionLabel: 'Undo', onAction: editor.undoFrom(editor.selectionRevision.value));
  }

  Future<void> _remove(PlanVersion row) async {
    if (!await journal.removeDraft(row)) {
      ToastService.showError('Couldn’t remove the draft from this device.');
    } else {
      ToastService.showInfo('Draft removed', actionLabel: 'Undo', onAction: () async {
        await journal.keepDraft(row);
        if (mounted) await load();
      });
    }
    if (mounted) await load();
  }

  /// [row]'s whole week, what it changes outlined. Closes with what to do.
  Future<void> _view(PlanVersion row, String name) async {
    final now = week;
    final service = TimetableService();
    List<TimetableSlot> slots(Timetable tt) =>
        service.generateTimetableSlots(tt.selectedSections, tt.availableCourses);
    Set<String> keys(Timetable tt) => {
      for (final s in tt.selectedSections) '${s.courseCode}-${s.sectionId}',
    };
    final there = keys(row.week);
    final here = now == null ? there : keys(now);
    final take = await AppDialog.sheet<bool>(
      context: context,
      constraints: const BoxConstraints(maxWidth: 860),
      builder: (sheet) => FractionallySizedBox(
        heightFactor: .88,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(name, style: Theme.of(sheet).textTheme.titleMedium),
                  if (now != null) _differences(row),
                ],
              ),
            ),
            Expanded(
              child: TimetableWidget(
                timetableSlots: slots(row.week),
                selectedSections: row.week.selectedSections,
                availableCourses: row.week.availableCourses,
                campusCode: row.week.campus.code,
                size: TimetableSize.fit,
                readOnly: true,
                changed: there.difference(here),
                formerly: now == null ? null : ('the open week', [
                  for (final s in slots(now))
                    if (!there.contains('${s.courseCode}-${s.sectionId}')) s,
                ]),
              ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: AppButton(
                  label: now == null ? 'Recover' : 'Restore',
                  expand: true,
                  onTap: () => Navigator.pop(sheet, true),
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (take != true || !mounted) return;
    now == null ? await copy(row) : await restore(row);
  }

  @override
  Widget build(BuildContext context) {
    final recovery = week == null;
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final rows = versions;
    return Scaffold(
      appBar: AppBar(
        title: Text(recovery ? 'Recovery' : 'Versions & changes'),
        actions: [
          PageInfoHelper.infoButton(context,
              recovery ? PageInfoHelper.recovery : PageInfoHelper.versions),
          const SizedBox(width: 6),
        ],
      ),
      body: rows == null ? const Center(child: CircularProgressIndicator()) :
          SafeArea(child: Align(alignment: Alignment.topCenter, child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(18, 18, 18, 40),
              children: [
                if (recovery)
                  Text('The last 10 deleted or conflicting copies on this device. '
                      'Recovering a copy creates a separate timetable.',
                      style: theme.textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant))
                else
                  _currentPlan(week!),
                if (changes.isNotEmpty && !recovery) ...[
                  _heading('Schedule changes', changes.length),
                  _panel([
                    for (final change in changes) ListTile(
                      leading: Icon(Icons.update, color: scheme.primary),
                      title: Text('${change[0]} ${change[1]}'),
                      subtitle: Text('${change[2]}\n→ ${change[3]}'),
                      trailing: widget.repair != null && week!.selectedSections.any(
                          (s) => s.courseCode == change[0] && s.sectionId == change[1])
                          ? TextButton(onPressed: () {
                              Navigator.pop(context);
                              widget.repair!((code: change[0] as String, id: change[1] as String));
                            }, child: const Text('Replace'))
                          : null,
                    ),
                  ]),
                ],
                if (rows.isEmpty) _empty(recovery),
                if (recovery && rows.isNotEmpty)
                  ..._group('Recent copies', rows),
                if (!recovery) ...[
                  ..._group('Not saved', _drafts, draft: true),
                  ..._group('Checkpoints', _named),
                  ..._group('Automatic backups', _automatic),
                  const SizedBox(height: 22),
                  SwitchListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 4),
                    title: const Text('Tell me about changes I didn’t save'),
                    value: _tells,
                    onChanged: (on) async {
                      setState(() => _tells = on);
                      await journal.tellOfDrafts(on);
                    },
                  ),
                ],
              ],
            ),
          ))),
    );
  }

  Widget _currentPlan(Timetable tt) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final action = FilledButton.icon(
      style: AppButtonStyles.prominent,
      onPressed: busy ? null : checkpoint,
      icon: const Icon(Icons.bookmark_add_outlined, size: 19),
      label: const Text('Save checkpoint'),
    );
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: AppDesign.cardDecoration(context),
      child: LayoutBuilder(builder: (_, box) {
        final inline = box.maxWidth >= 540 * MediaQuery.textScalerOf(context).scale(1);
        final identity = Row(children: [
          if (box.maxWidth >= 280) ...[
            WeekPrint(sections: tt.selectedSections, tile: const Size(10, 6)),
            const SizedBox(width: 16),
          ],
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(tt.name, style: theme.textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                maxLines: 2, overflow: TextOverflow.ellipsis),
            const SizedBox(height: 5),
            DefaultTextStyle(
              style: theme.textTheme.bodySmall!.copyWith(color: scheme.onSurfaceVariant),
              child: Wrap(spacing: 12, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center,
                children: [Text(widget.editor!.saveStatus), _syncStatus()]),
            ),
          ])),
        ]);
        if (inline) {
          return Row(children: [
            Expanded(child: identity), const SizedBox(width: 16), action,
          ]);
        }
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [identity, const SizedBox(height: 16), action]);
      }),
    );
  }

  Widget _syncStatus() {
    final drafts = journal.syncedDraft;
    final checkpoints = journal.store.synced('checkpoints.${journal.id}');
    if (drafts == null || checkpoints == null) return const Text('On this device');
    return ListenableBuilder(
      listenable: Listenable.merge([drafts.state, checkpoints.state]),
      builder: (context, _) {
        final states = {drafts.state.value, checkpoints.state.value};
        if (states.contains(PlanSyncState.failed) || states.contains(PlanSyncState.offline)) {
          return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            PlanSyncStatus(drafts, label: 'Drafts'),
            PlanSyncStatus(checkpoints, label: 'Checkpoints'),
          ]);
        }
        final synced = states.length == 1 && states.first == PlanSyncState.synced;
        return Tooltip(
          message: 'Drafts and named checkpoints',
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(synced ? Icons.cloud_done_outlined : Icons.cloud_sync_outlined,
                color: Theme.of(context).colorScheme.primary, size: 16),
            const SizedBox(width: 5),
            Flexible(child: Text(synced ? 'Synced' : 'Syncing…')),
          ]),
        );
      },
    );
  }

  Widget _empty(bool recovery) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 12),
      child: Column(children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(shape: BoxShape.circle,
              color: theme.colorScheme.primary.withAlpha(24)),
          child: Icon(recovery ? Icons.restore_from_trash_outlined : Icons.history_rounded,
              size: 30, color: theme.colorScheme.primary),
        ),
        const SizedBox(height: 16),
        Text(recovery ? 'Nothing to recover' : 'No versions yet',
            textAlign: TextAlign.center, style: theme.textTheme.titleMedium),
        const SizedBox(height: 6),
        ConstrainedBox(constraints: const BoxConstraints(maxWidth: 330), child: Text(
          recovery ? 'Deleted plans and offline conflicts will appear here.'
              : 'Save a checkpoint before trying new sections so you can come back to this week.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(height: 1.45,
              color: theme.colorScheme.onSurfaceVariant),
        )),
      ]),
    );
  }

  Widget _heading(String label, int count) => Padding(
    padding: const EdgeInsets.fromLTRB(2, 26, 0, 10),
    child: Text('$label ($count)', style: Theme.of(context).textTheme.titleMedium),
  );

  Widget _panel(List<Widget> children) => Material(
    color: AppDesign.cardColor(context),
    borderRadius: AppDesign.cardBorderRadius(context),
    clipBehavior: Clip.antiAlias,
    child: Column(children: [
      for (final (i, child) in children.indexed) ...[
        if (i != 0) Divider(height: 1, color: Theme.of(context).colorScheme.outline.withAlpha(44)),
        child,
      ],
    ]),
  );

  Iterable<Widget> _group(String title, List<PlanVersion> items, {bool draft = false}) sync* {
    if (items.isEmpty) return;
    yield _heading(title, items.length);
    yield _panel([for (final row in items) _version(row, draft)]);
  }

  /// What [row] would change in the open week, a line each.
  Widget _differences(PlanVersion row) {
    final scheme = Theme.of(context).colorScheme;
    final lines = [
      for (final change in row.changesFrom(week!))
        (
          change.before == null ? Icons.add_rounded
              : change.after == null ? Icons.remove_rounded : Icons.swap_horiz_rounded,
          change.before == null ? 'Adds ${change.code} ${change.after}'
              : change.after == null ? 'Removes ${change.code} ${change.before}'
              : '${change.code}: ${change.before} to ${change.after}',
        ),
      for (final setting in row.settingsChangesFrom(week!)) (Icons.tune_rounded, setting),
    ];
    if (lines.isEmpty) {
      return Text('Same as the open week', style: Theme.of(context).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant));
    }
    return Wrap(spacing: 14, runSpacing: 3, children: [
      for (final (icon, line) in lines)
        Row(mainAxisSize: MainAxisSize.min, spacing: 4, children: [
          Icon(icon, size: 15, color: scheme.primary),
          Flexible(child: Text(line, style: Theme.of(context).textTheme.bodyMedium)),
        ]),
    ]);
  }

  /// One version: its week, when it is from and what it changes.
  Widget _version(PlanVersion row, bool draft) {
    final theme = Theme.of(context);
    final quiet = Theme.of(context).textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    final picks = row.week.selectedSections;
    final when = formatWhen(row.at);
    final stamp = when[0].toUpperCase() + when.substring(1);
    final name = week == null ? row.week.name : draft ? stamp : row.name;
    final record = draft ? journal.syncedDraft : _named.contains(row)
        ? journal.store.synced('checkpoints.${journal.id}') : null;
    final sections = '${picks.length} ${picks.length == 1 ? "section" : "sections"}';
    Widget facts(String? kept) => Text(
      [if (week == null) row.name, if (!draft || week == null) stamp, sections, if (kept != null) kept].join(' · '),
      style: quiet,
    );
    final current = {for (final s in week?.selectedSections ?? picks) '${s.courseCode} ${s.sectionId}'};
    return Padding(
      key: ValueKey(row.source),
      padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
      child: LayoutBuilder(builder: (_, box) {
        final wide = box.maxWidth >= 560 * MediaQuery.textScalerOf(context).scale(1);
        final actions = Row(mainAxisSize: MainAxisSize.min, children: [
          TextButton(
            onPressed: busy ? null : () => _view(row, name),
            child: const Text('View'),
          ),
          FilledButton.tonal(
            onPressed: busy ? null : () => week == null ? copy(row) : restore(row),
            child: Text(week == null ? 'Recover' : 'Restore'),
          ),
          if (week != null) PopupMenuButton<VoidCallback>(
            clipBehavior: Clip.antiAlias,
            enabled: !busy,
            tooltip: 'More for this version',
            onSelected: (act) => act(),
            itemBuilder: (_) => [
              AppMenuChoice(
                value: () => copy(row),
                label: 'Save as a new timetable',
                icon: Icons.copy_rounded,
                selected: false,
              ),
              if (draft) AppMenuChoice(
                value: () => _remove(row),
                label: 'Remove draft',
                icon: Icons.delete_outline_rounded,
                selected: false,
              ),
            ],
          ),
        ]);
        return Row(crossAxisAlignment: CrossAxisAlignment.start, spacing: 14, children: [
          WeekPrint(
            sections: picks,
            tile: const Size(10, 6),
            outlined: [
              for (final s in picks)
                if (!current.contains('${s.courseCode} ${s.sectionId}')) s.section,
            ],
          ),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, spacing: 3, children: [
            Text(name, style: theme.textTheme.titleSmall),
            if (record == null) facts('this device only')
            else ValueListenableBuilder(valueListenable: record.state, builder: (_, state, _) => facts(
              record.isPendingRow(row.source) ? 'not synced yet'
                  : state == PlanSyncState.synced ? null : 'last copy from your account')),
            if (week != null) _differences(row),
            if (!wide) Align(alignment: Alignment.centerRight, child: actions),
          ])),
          if (wide) actions,
        ]);
      }),
    );
  }
}
