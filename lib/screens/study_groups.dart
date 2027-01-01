part of 'free_slot_finder_screen.dart';

extension _StudyGroups on _FreeSlotFinderScreenState {
  Future<String?> _ask(String label, {String? help}) {
    var value = '';
    return AppDialog.open<String>(context: context, builder: (ctx) => AppDialogFrame(
      title: label,
      subtitle: help,
      content: TextField(autofocus: true, onChanged: (s) => value = s.trim(),
          onSubmitted: (s) => Navigator.pop(ctx, s.trim()),
          decoration: InputDecoration(labelText: label)),
      actions: [
        TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.pop(ctx, value), child: const Text('Continue')),
      ],
    ));
  }

  Future<void> _pasteAvailability() async {
    final raw = await _ask(
      'Paste availability link',
      help: 'Your friend makes it in Tabulr: open the timetable, Share timetable, then Availability only.',
    );
    if (mounted && raw != null) await _addAvailability(raw);
  }

  Future<void> _addAvailability(String raw) async {
    final code = Availability.parse(raw);
    if (code == null) {
      ToastService.showError('Check the availability link');
      return;
    }
    try {
      final mask = await Availability.read(code);
      if (!mounted) return;
      _appendGroup([_SlotSource(id: code, name: 'Friend · ${code.substring(2,6)}',
        color: Colors.transparent, busySlots: mask, kind: 'availability')]);
      ToastService.showInfo('Hidden days count as busy');
    } catch (_) {
      ToastService.showError('Link unavailable. Check your connection or ask for a fresh link.');
    }
  }

  Future<_SlotSource> _refresh(List ref) async {
    final String kind = ref.first, id = ref.last;
    if (kind == 'availability') {
      return _SlotSource(id: id, name: 'Friend · ${id.substring(2,6)}', kind: kind,
          color: Colors.transparent, busySlots: await Availability.read(id));
    }
    if (kind == 'mine') {
      final tt = _myTimetables.firstWhere((t) => t.id == id);
      return _SlotSource(id: id, name: tt.name, kind: kind,
          color: Colors.transparent, busySlots: _extractBusySlots(tt.selectedSections));
    }
    final tt = await TimetableSharingService().fetchSharedTimetable(id);
    if (tt == null || tt.importProblem(null, ConfigService().currentTerm) != null) {
      throw StateError('Share no longer usable');
    }
    return _SlotSource(id: id, name: '${tt.name} (${tt.ownerName})', kind: kind,
        color: Colors.transparent, busySlots: _extractBusySlots(tt.sections));
  }

  Future<void> _groups() async {
    // Keep references only. Expired shares must never make a group look free.
    final store = StudentStore.current();
    const key = 'studyGroups';
    final record = store.synced(key);
    final rows = ValueNotifier((await store.list(key)).where(isStudyGroup).toList());
    if (!mounted) return;
    final changes = record?.watch((updated) => rows.value = updated.where(isStudyGroup).toList());

    var open = true;
    Future<bool> persist(List<String> next) async {
      final before = rows.value;
      rows.value = next;
      if (await store.patch(key, before, next)) return true;
      if (open && identical(rows.value, next)) rows.value = before;
      ToastService.showError('Couldn’t save groups on this device');
      return false;
    }

    Future<void> forget(String raw) async {
      final next = [...rows.value]..remove(raw);
      if (!await persist(next)) return;
      ToastService.showInfo('Study group removed', actionLabel: 'Undo', onAction: () async {
        if (StudentStore.current().scope != store.scope) return;
        final current = await store.list(key);
        if (current.contains(raw)) return;
        final restored = [raw, ...current];
        if (!await store.patch(key, current, restored)) {
          ToastService.showError('Couldn’t restore this group');
        } else if (open) {
          rows.value = restored.where(isStudyGroup).toList();
        }
      });
    }

    List? selected;
    try {
      selected = await AppDialog.open<List>(context: context, builder: (ctx) => AppDialogFrame(
        title: 'Study groups',
        subtitle: 'Opening a group replaces the selection and checks shared links again.',
        content: ValueListenableBuilder<List<String>>(
          valueListenable: rows,
          builder: (_, saved, _) => Column(children: [
            PlanSyncStatus(record, label: 'Groups'),
            const SizedBox(height: 12),
            if (saved.isEmpty) const Text('Add friends, then save this selection.'),
            for (final raw in saved) Builder(builder: (_) {
              final group = jsonDecode(raw) as List;
              return ListTile(
                title: Text(group.first), subtitle: Text(countOf(group.length - 1, 'schedule')),
                onTap: () => Navigator.pop(ctx, group),
                trailing: IconButton(tooltip: 'Forget group', icon: const Icon(Icons.delete_outline),
                  onPressed: () => forget(raw)),
              );
            }),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
          FilledButton(onPressed: _sources.isEmpty ? null : () => Navigator.pop(ctx, []),
              child: const Text('Save selection')),
        ],
      ));
      if (!mounted || selected == null) return;
      if (selected.isEmpty) {
        final name = await _ask('Group name');
        if (name == null || name.isEmpty || !mounted) return;
        final group = jsonEncode([name, for (final source in _sources) [source.kind,source.id]]);
        await persist({group, ...rows.value}.toList());
        return;
      }
    } finally {
      open = false;
      await changes?.cancel();
      rows.dispose();
    }
    try {
      final refreshed = await Future.wait(selected.skip(1).cast<List>().map(_refresh));
      if (mounted) _appendGroup(refreshed, replace: true);
    } catch (_) {
      ToastService.showWarning('One or more schedules are unavailable. Your selection hasn’t changed.');
    }
  }
}
