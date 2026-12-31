part of 'timetable_generator_widget.dart';

extension _GeneratorResults on _TimetableGeneratorWidgetState {
  Widget _buildGeneratedTimetables() {
    // No Expanded here: the caller has one, and a second one asserts.
    return Card(
        margin: const EdgeInsets.all(8),
        child: Column(
          children: [
            // Only these two depend on the compare selection, so only they
            // rebuild.
            ValueListenableBuilder<Set<int>>(
              valueListenable: _compareSelection,
              builder: (context, selection, _) {
                final canCompare = selection.length >= 2;
                return Column(
                  children: [
                    if (selection.isNotEmpty)
                      Padding(
                      padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(canCompare ? 'Ready to compare' : 'Select one more to compare'),
                          ),
                          FilledButton.tonalIcon(
                              onPressed: canCompare ? _showComparison : null,
                              icon: const Icon(Icons.compare_arrows, size: 18),
                              label: Text('Compare (${selection.length})'),
                              style: AppButtonStyles.compact,
                            ),
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
            // The chips show what is in effect, so they watch the constraints
            // too.
            _watch(
              Listenable.merge([_ctrl.constraints, _ctrl.importance]),
              _buildRefineChips,
            ),
            _buildDiagnosis(),
            _buildSharedCons(),
            Expanded(
              child: LayoutBuilder(builder: (context, box) {
                final options = _ctrl.rankedTimetables;
                final notes = describeOptions([
                  for (final r in options) r.timetable,
                ]);
                // Side by side where there is room, so they can be compared.
                final across =
                    (box.maxWidth /
                            (380 * MediaQuery.textScalerOf(context).scale(1)))
                        .floor()
                        .clamp(1, 3);
                Widget card(int index) {
                  final ranked = options[index];
                  return ValueListenableBuilder<Set<int>>(
                    valueListenable: _compareSelection,
                    builder: (context, selection, _) => GeneratedTimetableCard(
                      ranked: ranked,
                      notes: notes[index],
                      title: 'Option ${index + 1}',
                      selectedForCompare: selection.contains(index),
                      onToggleCompare: () => _toggleCompare(index),
                      onSelect: () => widget.onTimetableSelected(ranked.timetable),
                      protectableAxes: _ctrl.protectableStrengths(ranked),
                      onProtectAxis: (axis) => _protectStrength(axis, ranked),
                    ),
                  );
                }

                return ListView.builder(
                  padding: const EdgeInsets.symmetric(horizontal: 6),
                  itemCount: (options.length / across).ceil(),
                  itemBuilder: (context, row) => across == 1
                      ? card(row)
                      : IntrinsicHeight(
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              for (var i = 0; i < across; i++)
                                Expanded(
                                  child: row * across + i < options.length
                                      ? card(row * across + i)
                                      : const SizedBox.shrink(),
                                ),
                            ],
                          ),
                        ),
                );
              }),
            ),
          ],
        ),
    );
  }

  /// Preferences that no clash-free option could fully meet.
  Widget _buildDiagnosis() {
    final notes = _ctrl.rankingResult?.unmetIntents ?? const <String>[];
    if (notes.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Container(
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppDesign.warning(context).withValues(alpha: 0.1),
          borderRadius: AppDesign.cardBorderRadius(context),
          border: Border.all(color: AppDesign.warning(context).withValues(alpha: 0.4)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.info_outline, size: 16, color: AppDesign.warning(context)),
                const SizedBox(width: 6),
                Text("Couldn't fully honour", style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppDesign.warning(context))),
              ],
            ),
            const SizedBox(height: 4),
            ...notes.map((n) => Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text('• $n', style: TextStyle(fontSize: 11, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.85))),
            )),
          ],
        ),
      ),
    );
  }

  /// Said once here, so each card has only what sets it apart.
  Widget _buildSharedCons() {
    final cons = sharedCons([
      for (final r in _ctrl.rankedTimetables) r.timetable,
    ]);
    if (cons.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 6),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          'In every option: ${cons.join('. ')}',
          style: TextStyle(fontSize: 13, color: AppDesign.warning(context)),
        ),
      ),
    );
  }

  Widget _buildRefineChips() {
    if (_ctrl.rankedTimetables.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
      child: Row(
        children: [
          Text(
            'Refine:',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final r in _refinements) _refineChip(r),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// The one-tap nudges under the results. Each restores the previous value
  /// when undone, and `isOn` follows the live setting.
  List<_Refinement> get _refinements => [
        _Refinement<int>(
          label: 'Less packed',
          icon: Icons.compress,
          read: () => _ctrl.maxHoursPerDay,
          write: (v) => _ctrl.maxHoursPerDay = v,
          // A nudge, not a fixed target: each tap trims another hour.
          next: (current) => (current - 1).clamp(4, 12),
        ),
        _Refinement<AxisImportance?>(
          label: 'More free days',
          icon: Icons.weekend_outlined,
          read: () => _ctrl.axisImportance[RankAxis.freeDays],
          write: (v) => _ctrl.setAxisImportance(RankAxis.freeDays, v),
          next: (_) => AxisImportance.high,
        ),
        _Refinement<int?>(
          label: 'Later start',
          icon: Icons.wb_twilight_outlined,
          read: () => _ctrl.earliestStartSlot,
          write: (v) => _ctrl.earliestStartSlot = v,
          next: (_) => 2,
        ),
        _Refinement<bool>(
          label: 'Fewer gaps',
          icon: Icons.unfold_less,
          read: () => _ctrl.minimizeGaps,
          write: (v) => _ctrl.minimizeGaps = v,
          next: (_) => true,
        ),
      ];

  bool _isRefinementOn(_Refinement r) {
    final record = _appliedRefinements[r.label];
    return record != null && r.readDynamic() == record.applied;
  }

  Widget _refineChip(_Refinement r) {
    final on = _isRefinementOn(r);
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(right: 6),
      child: FilterChip(
        visualDensity: VisualDensity.compact,
        selected: on,
        showCheckmark: false,
        avatar: Icon(on ? Icons.check : r.icon,
            size: 15, color: on ? scheme.onPrimary : null),
        label: Text(on ? '${r.label}, on' : r.label,
            style: const TextStyle(fontSize: 12)),
        onSelected:
            _ctrl.isGenerating ? null : (_) => _toggleRefinement(r, on),
      ),
    );
  }

  /// No toast: the chip itself now carries the state persistently, so a
  /// transient "Refined: X" only repeated what the label already says.
  Future<void> _toggleRefinement(_Refinement r, bool isOn) async {
    if (isOn) {
      // Put back exactly what was there before this chip touched it.
      r.writeDynamic(_appliedRefinements.remove(r.label)!.before);
    } else {
      final before = r.readDynamic();
      final applied = r.nextDynamic(before);
      r.writeDynamic(applied);
      _appliedRefinements[r.label] = (before: before, applied: applied);
    }
    await _generateTimetables();
  }

  void _toggleCompare(int index) {
    final next = {..._compareSelection.value};
    if (!next.remove(index)) {
      if (next.length >= 3) {
        ToastService.showInfo('Compare up to 3 at a time');
        return;
      }
      next.add(index);
    }
    _compareSelection.value = next;
  }

  void _showComparison() {
    // Reuse the app's full comparison page by turning the picked generated
    // options into ephemeral timetables it can render.
    final selected = (_compareSelection.value.toList()..sort())
        .map((i) => _ctrl.rankedTimetables[i])
        .toList();
    final timetables = [
      for (var i = 0; i < selected.length; i++) _generatedToTimetable(selected[i].timetable, i),
    ];
    Navigator.push(
      context,
      FadeSlidePageRoute(page: TimetableComparisonScreen(presetTimetables: timetables)),
    );
  }

  tt_model.Timetable _generatedToTimetable(GeneratedTimetable g, int index) {
    final now = DateTime.now();
    return tt_model.Timetable(
      id: 'generated_$index',
      name: g.id,
      createdAt: now,
      updatedAt: now,
      campus: CampusService.currentCampus,
      availableCourses: widget.availableCourses,
      selectedSections: [
        for (final s in g.sections)
          tt_model.SelectedSection(courseCode: s.courseCode, sectionId: s.sectionId, section: s.section),
      ],
      clashWarnings: const [],
      creditBasis: g.creditBasis,
    );
  }

  void _showNoTimetablesDialog([(String, String)? blocking]) {
    AppDialog.adaptive(
      context: context,
      title: 'No timetable fits',
      subtitle: 'Every combination has a clash or breaks one of your rules',
      icon: Icons.event_busy_outlined,
      iconColor: AppDesign.warning(context),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Two courses at the same hours: loosening preferences can't fix
          // that.
          if (blocking != null)
            Text(
              '${blocking.$1} and ${blocking.$2} clash in every combination of '
              'their sections, so no timetable can hold both.',
              style: Theme.of(context).textTheme.titleSmall?.copyWith(
                color: Theme.of(context).colorScheme.error,
              ),
            )
          else ...[
            const Text('You could:'),
            const SizedBox(height: 8),
            for (final tip in const [
              'Free up some of the times you asked to avoid',
              'Pick fewer courses',
              'Swap in a course with more sections',
            ])
              Text('•  $tip'),
          ],
        ],
      ),
      actions: [
        AppButton(
          label: 'OK',
          onTap: () => Navigator.pop(context),
        ),
      ],
    );
  }
}

/// One reversible nudge over a single controller field. The `*Dynamic`
/// accessors allow a mixed list.
class _Refinement<T> {
  const _Refinement({
    required this.label,
    required this.icon,
    required this.read,
    required this.write,
    required this.next,
  });

  final String label;
  final IconData icon;
  final T Function() read;
  final void Function(T) write;

  /// The value to move to, given what is there now.
  final T Function(T current) next;

  Object? readDynamic() => read();
  void writeDynamic(Object? value) => write(value as T);
  Object? nextDynamic(Object? current) => next(current as T);
}
