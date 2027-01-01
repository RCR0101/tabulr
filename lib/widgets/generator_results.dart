part of 'timetable_generator_widget.dart';

extension _GeneratorResults on _TimetableGeneratorWidgetState {
  List<GeneratedTimetable> get _options => [
    for (final r in _ctrl.rankedTimetables) r.timetable,
  ];

  /// "Option 3", or "Option 3A" and "Option 3B" when two have the same hours.
  static Map<int, String> _titles(List<List<int>> weeks) => {
    for (final (week, options) in weeks.indexed)
      for (final (copy, option) in options.indexed)
        option:
            'Option ${week + 1}${options.length == 1 ? '' : String.fromCharCode(65 + copy)}',
  };

  /// Every option as a small tile, and one of them in full. Worked out once per
  /// run; flipping only changes what is drawn in full.
  Widget _buildGeneratedTimetables() {
    final options = _options;
    final weeks = sameWeeks(options);
    final titles = _titles(weeks);
    final notes = describeOptions([for (final w in weeks) options[w.first]]);
    final colours = {
      for (final s in CoursePalette.coloured(context, {
        for (final o in options)
          for (final s in o.sections)
            s.courseCode: SelectedSection(
              courseCode: s.courseCode,
              sectionId: s.sectionId,
              section: s.section,
            ),
      }.values))
        s.courseCode: s,
    };
    final picked = [
      for (final o in options)
        [
          for (final s in o.sections)
            SelectedSection(
              courseCode: s.courseCode,
              sectionId: s.sectionId,
              section: s.section,
              swatch: colours[s.courseCode]?.swatch,
            ),
        ],
    ];
    final slots = [
      for (final sections in picked)
        TimetableService().generateTimetableSlots(
          sections,
          widget.availableCourses,
        ),
    ];
    final order = [for (final w in weeks) w.first];

    /// What [shown] is compared with: another with the same hours, or the first.
    int? against(int shown) {
      final week = weeks.firstWhere((w) => w.contains(shown));
      final other = _against.value ?? (shown == week.first ? 0 : week.first);
      return other == shown ? null : other;
    }

    void show(int option) {
      _shown.value = option;
      final tile = weeks.firstWhere((w) => w.contains(option)).first;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final at = _tileKeys[tile]?.currentContext;
        if (at == null || !at.mounted) return;
        // Not Scrollable.ensureVisible: it scrolls the tabs around the list too.
        Scrollable.of(at).position.ensureVisible(
          at.findRenderObject()!,
          alignment: .5,
          duration:
              MediaQuery.disableAnimationsOf(at)
                  ? Duration.zero
                  : AppDesign.motionFast,
        );
      });
    }

    void flip(int step) {
      final at = weeks.indexWhere((w) => w.contains(_shown.value));
      final next = at + step;
      if (next >= 0 && next < order.length) show(order[next]);
    }

    Widget flipper(int step) => ValueListenableBuilder<int>(
      valueListenable: _shown,
      builder: (context, shown, _) {
        final next = weeks.indexWhere((w) => w.contains(shown)) + step;
        return IconButton(
          tooltip: step < 0 ? 'Previous option' : 'Next option',
          onPressed:
              next < 0 || next >= order.length ? null : () => flip(step),
          icon: Icon(
            step < 0 ? Icons.chevron_left_rounded : Icons.chevron_right_rounded,
          ),
        );
      },
    );

    Widget tile(int week, {required bool across}) {
      final option = order[week];
      return ListenableBuilder(
        key: _tileKeys[option] ??= GlobalKey(),
        listenable: Listenable.merge([_shown, _against, _compareSelection]),
        builder: (context, _) {
          final base = _against.value ?? 0;
          return _OptionTile(
            title: 'Option ${week + 1}',
            sections: picked[option],
            notes: notes[week],
            gaps: switch (weekOf(options[option])) {
              final shape? => GeneratedTimetableCard.gapsIn(shape),
              null => null,
            },
            changes:
                weeks[week].contains(base)
                    ? null
                    : describeOptions([options[base], options[option]]).last,
            copies: weeks[week].length - 1,
            isShown: weeks[week].contains(_shown.value),
            isPinned: weeks[week].contains(base),
            isPicked: weeks[week].any(_compareSelection.value.contains),
            across: across,
            onTap: () => show(option),
          );
        },
      );
    }

    bool isBest(int week) => _ctrl.rankedTimetables[order[week]].tier == 1;
    final all = [for (var week = 0; week < weeks.length; week++) week];
    final groups = [
      for (final (title, group) in [
        ('Best matches', all.where(isBest).toList()),
        ('Also worth a look', all.where((w) => !isBest(w)).toList()),
      ])
        if (group.isNotEmpty) ('$title (${group.length})', group),
    ];

    Widget heading({required bool narrow}) => ListenableBuilder(
      listenable: Listenable.merge([_shown, _against, _compareSelection]),
      builder: (context, _) {
        final shown = _shown.value;
        final week = weeks.indexWhere((w) => w.contains(shown));
        final other = against(shown);
        final ranked = _ctrl.rankedTimetables[shown];
        return GeneratedTimetableCard(
          ranked: ranked,
          notes: notes[week],
          title: titles[shown],
          narrow: narrow,
          leading: [
            if (!narrow) ...[flipper(-1), flipper(1)],
            _pin(shown, narrow: narrow),
          ],
          changes:
              other == null
                  ? null
                  : describeOptions([options[other], options[shown]]).last,
          against: other == null ? '' : titles[other]!,
          onAgainst: other == null ? null : () => show(other),
          copies: [
            if (weeks[week].length > 1)
              for (final copy in weeks[week])
                ChoiceChip(
                  label: Text(titles[copy]!),
                  selected: copy == shown,
                  visualDensity: VisualDensity.compact,
                  onSelected: (_) => show(copy),
                ),
          ],
          selectedForCompare: _compareSelection.value.contains(shown),
          onToggleCompare: () => _toggleCompare(shown),
          onSelect: () => widget.onTimetableSelected(ranked.timetable),
          protectableAxes: _ctrl.protectableStrengths(ranked),
          onProtectAxis: (axis) => _protectStrength(axis, ranked),
        );
      },
    );

    final room = slots.expand((s) => s).toList();
    Widget week() => ListenableBuilder(
      listenable: Listenable.merge([_shown, _against]),
      builder: (context, _) {
        final shown = _shown.value, other = against(shown);
        Set<String> keys(List<SelectedSection> of) => {
          for (final s in of) '${s.courseCode}-${s.sectionId}',
        };
        final here = keys(picked[shown]);
        final there = other == null ? here : keys(picked[other]);
        return TimetableWidget(
          timetableSlots: slots[shown],
          selectedSections: picked[shown],
          availableCourses: widget.availableCourses,
          campusCode: CampusService.campusId,
          size: TimetableSize.fit,
          readOnly: true,
          roomFor: room,
          changed: here.difference(there),
          formerly:
              other == null
                  ? null
                  : (
                    titles[other]!,
                    [
                      for (final s in slots[other])
                        if (!here.contains('${s.courseCode}-${s.sectionId}')) s,
                    ],
                  ),
        );
      },
    );

    // The chips show what is in effect, so they watch the constraints too.
    Widget refine({required bool across}) => _watch(
      Listenable.merge([_ctrl.constraints, _ctrl.importance]),
      () => _buildRefineChips(across: across),
    );

    return CallbackShortcuts(
      bindings: {
        for (final key in [LogicalKeyboardKey.arrowLeft, LogicalKeyboardKey.arrowUp])
          SingleActivator(key): () => flip(-1),
        for (final key in [LogicalKeyboardKey.arrowRight, LogicalKeyboardKey.arrowDown])
          SingleActivator(key): () => flip(1),
      },
      child: Focus(
        autofocus: true,
        child: LayoutBuilder(
          builder: (context, box) {
            final scale = MediaQuery.textScalerOf(context).scale(1);
            final wide = box.maxWidth >= 900 * scale && box.maxHeight >= 440;
            // At the foot, so nothing moves when it appears.
            final bar = ValueListenableBuilder<Set<int>>(
              valueListenable: _compareSelection,
              builder: (context, selection, _) => _compareBar(selection, titles),
            );
            if (wide) {
              // A laptop has width to spare and no height: the tiles go beside
              // the week.
              return Column(
                children: [
                  Expanded(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: 236 * scale,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.only(right: 12, bottom: 12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                refine(across: false),
                                _buildDiagnosis(),
                                _buildSharedCons(),
                                for (final (title, group) in groups) ...[
                                  _groupHeading(title),
                                  for (final w in group) tile(w, across: false),
                                ],
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(10, 2, 8, 2),
                                child: heading(narrow: false),
                              ),
                              Expanded(child: week()),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  bar,
                ],
              );
            }
            return Column(
              children: [
                Expanded(
                  child: SingleChildScrollView(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildDiagnosis(),
                        _buildSharedCons(),
                        SidewaysRow.of(spacing: 14, [
                          for (final (title, group) in groups)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _groupHeading(title),
                                // As tall as each other, whatever is on them.
                                IntrinsicHeight(
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.stretch,
                                    spacing: 6,
                                    children: [
                                      for (final w in group) tile(w, across: true),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                        ]),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 14, 8, 4),
                          child: heading(narrow: true),
                        ),
                        // All of it without a scroll of its own, which would
                        // catch the finger scrolling the page.
                        GestureDetector(
                          onHorizontalDragEnd: (end) {
                            final speed = end.primaryVelocity ?? 0;
                            if (speed.abs() > 200) flip(speed > 0 ? -1 : 1);
                          },
                          child: SizedBox(height: 620 * scale, child: week()),
                        ),
                        refine(across: true),
                      ],
                    ),
                  ),
                ),
                bar,
                Row(
                  children: [
                    flipper(-1),
                    Expanded(
                      child: ValueListenableBuilder<int>(
                        valueListenable: _shown,
                        builder: (context, shown, _) => Text(
                          '${weeks.indexWhere((w) => w.contains(shown)) + 1} of ${weeks.length}',
                          textAlign: TextAlign.center,
                        ),
                      ),
                    ),
                    flipper(1),
                    const SizedBox(width: 8),
                    ValueListenableBuilder<int>(
                      valueListenable: _shown,
                      builder: (context, shown, _) => FilledButton(
                        onPressed: () => widget.onTimetableSelected(options[shown]),
                        child: Text(box.maxWidth < 330 * scale ? 'Use this' : 'Use ${titles[shown]}'),
                      ),
                    ),
                  ],
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  /// The week the others' changes are marked against.
  Widget _pin(int shown, {required bool narrow}) {
    final pinned = (_against.value ?? 0) == shown;
    final icon = Icon(
      pinned ? Icons.push_pin_rounded : Icons.push_pin_outlined,
      size: 18,
    );
    const why = 'Mark what changes from this option';
    void toggle() => _against.value = pinned ? null : shown;
    return Semantics(
      checked: pinned,
      child:
          narrow
              ? IconButton(
                tooltip: why,
                visualDensity: VisualDensity.compact,
                color: Theme.of(context).colorScheme.primary,
                onPressed: toggle,
                icon: icon,
              )
              : Tooltip(
                message: why,
                child: TextButton.icon(
                  onPressed: toggle,
                  icon: icon,
                  label: Text(pinned ? 'Pinned' : 'Pin'),
                ),
              ),
    );
  }

  Widget _groupHeading(String title) => Semantics(
    header: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(2, 10, 2, 6),
      child: Text(title, style: Theme.of(context).textTheme.titleSmall),
    ),
  );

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
      padding: const EdgeInsets.only(top: 8),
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
                Text("What wasn’t possible", style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppDesign.warning(context))),
              ],
            ),
            const SizedBox(height: 4),
            ...notes.map((n) => Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(n, style: TextStyle(fontSize: 13, color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.85))),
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
      padding: const EdgeInsets.only(top: 8),
      child: Align(
        alignment: Alignment.centerLeft,
        child: Text(
          'In every option: ${cons.join('. ')}',
          style: TextStyle(fontSize: 13, color: AppDesign.warning(context)),
        ),
      ),
    );
  }

  Widget _buildRefineChips({required bool across}) {
    final chips = [for (final r in _refinements) _refineChip(r, icon: across)];
    final label = Text(
      'Refine',
      style: Theme.of(context).textTheme.titleSmall,
    );
    return across
        ? Row(
          spacing: 10,
          children: [label, Expanded(child: SidewaysRow.of(spacing: 6, chips))],
        )
        : Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [label, Wrap(spacing: 6, runSpacing: 6, children: chips)],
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

  Widget _refineChip(_Refinement r, {required bool icon}) {
    final on = _isRefinementOn(r);
    final scheme = Theme.of(context).colorScheme;
    return FilterChip(
        visualDensity: VisualDensity.compact,
        selected: on,
        showCheckmark: false,
        labelPadding: const EdgeInsets.symmetric(horizontal: 3),
        avatar: on || icon
            ? Icon(on ? Icons.check : r.icon, size: 15, color: on ? scheme.onPrimary : null)
            : null,
        label: Text(on ? '${r.label}, on' : r.label,
            style: const TextStyle(fontSize: 12)),
        onSelected:
            _ctrl.isGenerating ? null : (_) => _toggleRefinement(r, on),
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

  Timetable _generatedToTimetable(GeneratedTimetable g, String title) {
    final now = DateTime.now();
    return Timetable(
      id: 'generated $title',
      name: title,
      createdAt: now,
      updatedAt: now,
      campus: CampusService.currentCampus,
      availableCourses: widget.availableCourses,
      selectedSections: [
        for (final s in g.sections)
          SelectedSection(courseCode: s.courseCode, sectionId: s.sectionId, section: s.section),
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

/// An option by the shape of its week, what it is best at, and how far it is
/// from the one it is compared with.
class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.title,
    required this.sections,
    required this.notes,
    required this.gaps,
    required this.changes,
    required this.copies,
    required this.isShown,
    required this.isPinned,
    required this.isPicked,
    required this.across,
    required this.onTap,
  });

  final String title;
  final List<SelectedSection> sections;
  final OptionNotes notes;

  /// Null where a class time is unknown.
  final String? gaps;

  /// Null for the option the others are compared with.
  final OptionNotes? changes;
  final int copies;
  final bool isShown;

  /// The one the others are compared with.
  final bool isPinned;

  /// For comparing side by side.
  final bool isPicked;

  /// In a row of them, so as narrow as its week.
  final bool across;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final changed = changes?.changed.length;
    final lines = [
      for (final fact in notes.best)
        (
          switch (fact) {
            WeekFact.freeDays => 'Most days off',
            WeekFact.start => 'Latest start',
            WeekFact.finish => 'Ends earliest',
            WeekFact.gaps => 'Fewest gaps',
          },
          true,
        ),
      if (gaps case final gaps? when !notes.best.contains(WeekFact.gaps))
        (gaps == 'None' ? 'No gaps' : 'Gaps $gaps', false),
      if (changed != null && changed > 0)
        ('$changed ${changed == 1 ? 'class differs' : 'classes differ'}', false),
      if (copies > 0) ('$copies more like it', false),
    ];
    final print = WeekPrint(
      sections: sections,
      outlined: [for (final c in changes?.changed ?? const []) c.now.section],
      tile: across ? const Size(16, 7) : const Size(14, 7),
      semanticLabel: '',
    );
    final words = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (line, isBest) in lines)
          Text(
            line,
            style: TextStyle(
              fontSize: 12,
              height: 1.3,
              fontWeight: isBest ? FontWeight.w600 : FontWeight.w400,
              color:
                  isBest ? AppDesign.success(context) : scheme.onSurfaceVariant,
            ),
          ),
      ],
    );
    final name = Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        Flexible(
          child: Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
          ),
        ),
        if (isPinned) Icon(Icons.push_pin_rounded, size: 14, color: scheme.primary),
        if (isPicked) Icon(Icons.check_box, size: 15, color: scheme.primary),
      ],
    );
    return Semantics(
      button: true,
      selected: isShown,
      label: '$title${isPinned ? ', pinned' : ''}. ${[for (final (line, _) in lines) line].join(', ')}',
      excludeSemantics: true,
      onTap: onTap,
      child: Padding(
        padding: EdgeInsets.only(bottom: across ? 0 : 6),
        child: TabulrSurface(
          onTap: onTap,
          borderColor: isShown ? scheme.primary : null,
          padding: const EdgeInsets.all(8),
          child:
              across
                  ? SizedBox(
                    width: MediaQuery.textScalerOf(context).scale(98),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 5,
                      children: [name, print, words],
                    ),
                  )
                  : Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 10,
                    children: [
                      print,
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [name, words],
                        ),
                      ),
                    ],
                  ),
        ),
      ),
    );
  }
}
