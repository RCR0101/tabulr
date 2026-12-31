import '../widgets/timetable/course_tags.dart';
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
import '../utils/design_constants.dart';
import '../utils/page_info_helper.dart';
import '../widgets/plan_sync_status.dart';
import '../widgets/common/app_dialog.dart';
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
    if (mounted && turn == _load) { setState(() {
      _drafts = drafts;
      _named = [...named, ...history.where((v) => !automatic(v))];
      _automatic = history.where(automatic).toList();
      versions = rows;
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

  Future<void> copy(Timetable source) async {
    if (busy) return;
    setState(()=>busy=true);
    try {
      await TimetableService().duplicateTimetable(source,'${source.name} (Recovered)');
      ToastService.showSuccess('Recovered as a separate timetable');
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
      ToastService.showInfo('Recover as a copy to keep the original term and projects.');
      return;
    }
    final selected = <SelectedSection>[];
    for (final item in saved.selectedSections) {
      final c = tt.availableCourses.where((c)=>c.courseCode==item.courseCode).firstOrNull;
      final s = c?.sections.where((s)=>s.sectionId==item.sectionId).firstOrNull;
      if(s==null) {
        ToastService.showInfo('${item.courseCode} ${item.sectionId} is unavailable. Recover a separate copy.');
        return;
      }
      selected.add(SelectedSection(courseCode:item.courseCode, sectionId:item.sectionId, section:s, comCode:item.comCode));
    }
    final draft = _drafts.contains(row);
    if (editor.hasUnsavedChanges || draft && _drafts.length > 1) {
      final confirmed = await AppDialog.confirm(context: context, title: 'Replace editor contents?',
        message: 'This changes the open week. Recover as copy keeps both versions separate.',
        confirmLabel: 'Restore in editor');
      if (!mounted || !confirmed || !identical(week, tt)) return;
      if (draft && !_drafts.any((v) => v.source == row.source)) {
        ToastService.showInfo('This draft changed. Review the latest version first.');
        return;
      }
    }
    if (draft) journal.resumeDraft(row);
    editor.edit('Restore checkpoint',(t) {
      t.creditBasis=saved.creditBasis;
      t.selectedSections..clear()..addAll(selected);
      t.clashWarnings..clear()..addAll(ClashDetector.detectClashes(selected,t.availableCourses));
    });
    Navigator.pop(context);
  }

  Future<void> _remove(PlanVersion row) async {
    final confirmed = await AppDialog.confirm(
      context: context,
      title: 'Remove draft?',
      message: journal.syncedDraft == null
          ? 'Remove this draft on this device?'
          : 'Remove this draft from your account on all devices? Your saved timetable stays unchanged.',
      confirmLabel: 'Remove',
    );
    if (!mounted || !confirmed) return;
    if (!await journal.removeDraft(row)) {
      ToastService.showError('Couldn’t remove the draft from this device.');
    }
    if (mounted) await load();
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
                  ..._group('Recent copies', rows, Icons.restore_from_trash_outlined),
                if (!recovery) ...[
                  if (_drafts.length > 1) const Padding(
                    padding: EdgeInsets.only(top: 14),
                    child: Text('Several drafts exist. Compare each with the open week or recover a separate copy.')),
                  ..._group('Drafts', _drafts, Icons.edit_note_rounded, draft: true),
                  ..._group('Checkpoints', _named, Icons.bookmark_outline_rounded),
                  ..._group('Automatic backups', _automatic, Icons.history_rounded),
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

  Iterable<Widget> _group(String title, List<PlanVersion> items, IconData icon, {bool draft = false}) sync* {
    if (items.isEmpty) return;
    yield _heading(title, items.length);
    yield _panel([for (final row in items) _version(row, icon, draft)]);
  }

  Widget _version(PlanVersion row, IconData icon, bool draft) {
    final locale = MaterialLocalizations.of(context);
    final at = row.at.toLocal();
    final picks = row.week.selectedSections;
    final stamp = '${locale.formatShortDate(at)} · ${locale.formatTimeOfDay(TimeOfDay.fromDateTime(at))}';
    final record = draft ? journal.syncedDraft : _named.contains(row)
        ? journal.store.synced('checkpoints.${journal.id}') : null;
    final diff = week == null ? null : row.changesFrom(week!);
    final settings = week == null ? const <String>[] : row.settingsChangesFrom(week!);
    return ExpansionTile(
      key: ValueKey(row.source),
      shape: const Border(),
      leading: Icon(icon, color: Theme.of(context).colorScheme.primary),
      title: Text(week == null ? row.week.name : row.name),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('$stamp\n${picks.length} ${picks.length == 1 ? "section" : "sections"}'),
        if (record == null) Text('${week == null ? "${row.name} · " : ""}This device only')
        else ValueListenableBuilder(valueListenable: record.state, builder: (_, state, _) =>
          Text(record.isPendingRow(row.source) ? 'On this device · sync pending' :
              state == PlanSyncState.synced ? 'Synced' : 'Account copy · last known state')),
      ]),
      childrenPadding: const EdgeInsets.fromLTRB(16, 6, 16, 16),
      expandedCrossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (diff != null)
          if (diff.isEmpty && settings.isEmpty)
            const Text('Same sections and credit basis as the open week')
          else ...[
            Text('Compared with the open week', style: Theme.of(context).textTheme.titleSmall),
            for (final change in diff)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  children: [
                    Text(change.code, style: Theme.of(context).textTheme.labelLarge),
                    Text(change.before == null
                        ? 'Add ${change.after}'
                        : change.after == null
                            ? 'Remove ${change.before}'
                            : '${change.before} → ${change.after}'),
                  ],
                ),
              ),
            for (final setting in settings) Text(setting),
          ],
        if (picks.isNotEmpty) ExpansionTile(
          tilePadding: const EdgeInsets.symmetric(horizontal: 10),
          leading: WeekPrint(sections: picks, tile: const Size(9, 5)),
          title: const Text('View sections'),
          expandedCrossAxisAlignment: CrossAxisAlignment.start,
          children: [
            CourseTags([for (final pick in picks) '${pick.courseCode} ${pick.sectionId}']),
            const SizedBox(height: 12),
          ],
        ),
        if (week != null) const Text('Restore uses current class times. Review the week before saving.'),
        const SizedBox(height: 12),
        Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 6, children: [
          if (draft) TextButton(
            onPressed: busy ? null : () => _remove(row),
            style: AppButtonStyles.danger(context),
            child: const Text('Remove draft'),
          ),
          OutlinedButton(onPressed: busy ? null : () => copy(row.week),
              child: const Text('Recover as copy')),
          if (week != null) FilledButton(onPressed: busy ? null : () => restore(row),
              child: const Text('Restore in editor')),
        ]),
      ],
    );
  }
}
