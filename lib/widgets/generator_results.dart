part of 'timetable_generator_widget.dart';

extension _GeneratorResults on _TimetableGeneratorWidgetState {
  List<GeneratedTimetable> get _options => [
    for (final r in _ctrl.rankedTimetables) r.timetable,
  ];

  /// "Option 3", and "Option 3B" for one with the same hours as it.
  static Map<int, String> _titles(List<List<int>> weeks) => {
    for (final (week, options) in weeks.indexed)
      for (final (copy, option) in options.indexed)
        option:
            'Option ${week + 1}${copy == 0 ? '' : String.fromCharCode(65 + copy)}',
  };

  // No Expanded round this: the caller has one, and a second one asserts.
  Widget _buildGeneratedTimetables() {
    final weeks = sameWeeks(_options);
    final titles = _titles(weeks);
    return Column(
      children: [
        // The chips show what is in effect, so they watch the constraints
        // too.
        _watch(
          Listenable.merge([_ctrl.constraints, _ctrl.importance]),
          _buildRefineChips,
        ),
        _buildDiagnosis(),
        _buildSharedCons(),
        Expanded(child: _optionList(weeks, titles)),
        // At the foot, so the list doesn't move when it appears.
        ValueListenableBuilder<Set<int>>(
          valueListenable: _compareSelection,
          builder: (context, selection, _) => _compareBar(selection, titles),
        ),
      ],
    );
  }

  Widget _optionList(List<List<int>> weeks, Map<int, String> titles) =>
      LayoutBuilder(
        builder: (context, box) {
          final ranked = _ctrl.rankedTimetables;
          final options = _options;
          final notes = describeOptions([for (final w in weeks) options[w.first]]);
          // Side by side where there is room, so they can be compared.
          final across =
              (box.maxWidth /
                      (360 * MediaQuery.textScalerOf(context).scale(1)))
                  .floor()
                  .clamp(1, 3);

          Widget card(int week) {
            final index = weeks[week].first;
            final shown = ranked[index];
            final copies = [
              for (final i in weeks[week].skip(1))
                (i, describeOptions([options[index], options[i]]).last),
            ];
            return ValueListenableBuilder<Set<int>>(
              valueListenable: _compareSelection,
              builder:
                  (context, selection, _) => GeneratedTimetableCard(
                    ranked: shown,
                    notes: notes[week],
                    title: titles[index],
                    fill: across > 1,
                    narrow: box.maxWidth < 400,
                    copies: [
                      for (final (i, changes) in copies)
                        OptionCopy(
                          title: titles[i]!,
                          notes: changes,
                          isCompared: () => _compareSelection.value.contains(i),
                          onToggleCompare: () => _toggleCompare(i),
                          onSelect: () => widget.onTimetableSelected(options[i]),
                        ),
                    ],
                    selectedForCompare: selection.contains(index),
                    onToggleCompare: () => _toggleCompare(index),
                    onSelect: () => widget.onTimetableSelected(shown.timetable),
                    protectableAxes: _ctrl.protectableStrengths(shown),
                    onProtectAxis: (axis) => _protectStrength(axis, shown),
                  ),
            );
          }

          final all = [for (var week = 0; week < weeks.length; week++) week];
          bool isBest(int week) => ranked[weeks[week].first].tier == 1;
          final best = all.where(isBest).toList();
          final rest = all.where((week) => !isBest(week)).toList();
          final rows = <Widget Function()>[
            for (final (title, why, group) in [
              (
                'Best matches',
                'No other option beats these on everything you asked for.',
                best,
              ),
              (
                'Also worth a look',
                'A best match does better, but one of these may suit you.',
                rest,
              ),
            ])
              if (group.isNotEmpty) ...[
                // One heading would only say that everything is the same.
                if (best.isNotEmpty && rest.isNotEmpty)
                  () => _groupHeading('$title (${group.length})', why),
                for (var i = 0; i < group.length; i += across)
                  () =>
                      across == 1
                          ? card(group[i])
                          : IntrinsicHeight(
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                for (var j = i; j < i + across; j++)
                                  Expanded(
                                    child:
                                        j < group.length
                                            ? card(group[j])
                                            : const SizedBox.shrink(),
                                  ),
                              ],
                            ),
                          ),
              ],
          ];
          final inset = box.maxWidth < 400 ? 2.0 : 10.0;
          return ListView.builder(
            padding: EdgeInsets.fromLTRB(inset, 0, inset, 10),
            itemCount: rows.length,
            itemBuilder: (context, i) => rows[i](),
          );
        },
      );

  Widget _groupHeading(String title, String why) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(6, 14, 6, 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(title, style: theme.textTheme.titleMedium),
            Text(
              why,
              style: TextStyle(
                fontSize: 13,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _compareBar(Set<int> selection, Map<int, String> titles) {
    if (selection.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        // The words go above the buttons where they don't fit beside them.
        child: SizedBox(
          width: double.infinity,
          child: OverflowBar(
            alignment: MainAxisAlignment.spaceBetween,
            overflowAlignment: OverflowBarAlignment.start,
            children: [
              Text(
                selection.length == 1
                    ? '${titles[selection.single]} picked. Add up to '
                        '${TimetableComparisonScreen.most - 1} more.'
                    // "Options 1, 3, 5B"
                    : 'Options ${[for (final i in selection.toList()..sort()) titles[i]!.split(' ').last].join(', ')}',
                style: const TextStyle(fontSize: 13),
              ),
              Wrap(
                spacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  FilledButton.icon(
                    onPressed: selection.length < 2 ? null : _showComparison,
                    icon: const Icon(Icons.compare_arrows, size: 18),
                    label: Text('Compare ${selection.length}'),
                  ),
                  TextButton(
                    onPressed: () => _compareSelection.value = const {},
                    child: const Text('Clear'),
                  ),
                ],
              ),
            ],
          ),
        ),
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
    final cons = sharedCons(_options);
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
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
      child: Row(
        children: [
          Text(
            'Refine:',
            style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: SidewaysRow.of(spacing: 0, [
              for (final r in _refinements) _refineChip(r),
            ]),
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
      const most = TimetableComparisonScreen.most;
      if (next.length >= most) {
        ToastService.showInfo('Compare up to $most at a time');
        return;
      }
      next.add(index);
    }
    _compareSelection.value = next;
  }

  void _showComparison() {
    // Reuse the app's full comparison page by turning the picked generated
    // options into ephemeral timetables it can render.
    final options = _options;
    final titles = _titles(sameWeeks(options));
    final picked = _compareSelection.value.toList()..sort();
    Navigator.push(
      context,
      FadeSlidePageRoute(
        page: TimetableComparisonScreen(
          presetTimetables: [
            for (final i in picked) _generatedToTimetable(options[i], titles[i]!),
          ],
          onSelect: (i) {
            Navigator.pop(context);
            widget.onTimetableSelected(options[picked[i]]);
          },
        ),
      ),
    );
  }

  tt_model.Timetable _generatedToTimetable(GeneratedTimetable g, String title) {
    final now = DateTime.now();
    return tt_model.Timetable(
      id: 'generated $title',
      name: title,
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
