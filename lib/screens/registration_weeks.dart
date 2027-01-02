part of 'registration_screen.dart';

/// What to do about a full section: the weeks that fit, and what to keep for last.
extension _RegistrationWeeks on _RegistrationState {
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
                          ? 'If ${session.simulate.join(' and ')} filled up'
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
          if (practice)
            Text(
              'Your timetable hasn’t changed.',
              style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
            ),
          if (_swaps.values.any((s) => s.isNotEmpty)) ...[
            HotSwapList(
              _swaps,
              availability: _labels,
              onSwap: practice || !canApply ? null : _swap,
            ),
            const SizedBox(height: 8),
            Text('Other weeks that fit', style: theme.textTheme.titleMedium),
          ],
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
          if (!working && plans.isNotEmpty) _weeks(practice: practice, canApply: canApply),
        ],
      ),
    );
  }

  /// The weeks that fit as a list, and the one chosen drawn beside it, or under
  /// it where there is no room.
  Widget _weeks({required bool practice, required bool canApply}) {
    // The same section with a different class moved is a detail: best one first.
    String outcome(TimetableRepairPlan p) =>
        [for (final c in p.changes) if (c.requested) '${c.courseCode} ${c.toSectionId}'].join();
    final seen = <String>{};
    final shown = _allPlans ? plans : plans.where((p) => seen.add(outcome(p))).toList();
    final chosen = plans.contains(_chosenPlan) ? _chosenPlan! : plans.first;
    // With one section full, its name is in the heading already.
    final single = {...session.blocked, ...session.simulate}.length == 1;
    int group(TimetableRepairPlan p) => p.avoided > 0 ? 2 : p.isDirect ? 0 : 1;
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 10),
      child: LayoutBuilder(
        builder: (context, box) {
          // The long list would scroll away from a week beside it.
          final beside = !_allPlans && box.maxWidth >= 520 * MediaQuery.textScalerOf(context).scale(1);
          final list = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, plan) in shown.indexed) ...[
                if (group(plan) case final now when now > 0 && (i == 0 || group(shown[i - 1]) != now))
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 10, 12, 4),
                    child: Text(
                      now == 1 ? 'If another class moves too' : 'What you avoid',
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                _week(plan, chosen: plan == chosen, single: single),
                if (!beside && plan == chosen)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(12, 8, 12, 14),
                    child: _weekShown(plan, practice: practice, canApply: canApply),
                  ),
              ],
              if (shown.length < plans.length)
                TextButton(
                  onPressed: _showAllPlans,
                  child: Text('Show ${plans.length - shown.length} more'),
                ),
            ],
          );
          if (!beside) return list;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: list),
              const SizedBox(width: 18),
              SizedBox(
                width: 190,
                child: _weekShown(chosen, practice: practice, canApply: canApply),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _week(TimetableRepairPlan plan, {required bool chosen, required bool single}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final quiet = theme.textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final warn = quiet?.copyWith(color: AppDesign.warning(context));
    final after = {for (final s in plan.newSections) Registration.id(s): s.section};
    final changes = [...plan.changes.where((c) => c.requested), ...plan.collateralChanges];
    return Semantics(
      button: true,
      selected: chosen,
      child: AppTappable(
        onTap: () => _choosePlan(plan),
        behavior: HitTestBehavior.opaque,
        borderRadius: AppDesign.buttonBorderRadius(context),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            color: chosen ? scheme.primary.withValues(alpha: .16) : null,
            borderRadius: AppDesign.buttonBorderRadius(context),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (final c in changes)
                if (after['${c.courseCode} ${c.toSectionId}'] case final to?) ...[
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: single && c.requested
                              ? c.toSectionId
                              : '${c.courseCode} ${c.fromSectionId} → ${c.toSectionId}',
                          style: theme.textTheme.titleSmall,
                        ),
                        TextSpan(text: '   ${TimeSlotInfo.compactSchedule(to.schedule, longDays: true)}'),
                      ],
                    ),
                    style: theme.textTheme.bodyMedium,
                  ),
                  if (to.instructor.isNotEmpty)
                    Text(
                      c.instructorChanged ? to.instructor : '${to.instructor} (same)',
                      style: quiet,
                    ),
                  if (session.avoiding(to) case final why?) Text(why, style: warn),
                ],
              if (plan.lostFreeDays.isNotEmpty)
                Text(
                  'You lose ${[for (final d in DayOfWeek.values) if (plan.lostFreeDays.contains(d)) getDayName(d)].join(' and ')} off',
                  style: warn,
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _weekShown(TimetableRepairPlan plan, {required bool practice, required bool canApply}) {
    void use() {
      if (!identical(widget.editor.currentTimetable, tt) || !session.allows(plan.newSections)) return;
      if (widget.editor.sectionShuffle(plan.newSections)) refresh();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        WeekPrint(
          sections: plan.newSections,
          compareWith: tt.selectedSections,
          tile: const Size(30, 13),
          dayLetters: true,
        ),
        if (!practice) ...[
          const SizedBox(height: 12),
          FilledButton(onPressed: canApply ? use : null, child: const Text('Use this week')),
          for (final c in plan.changes)
            if (c.toSectionId != null)
              TextButton(
                onPressed: () => update('${c.courseCode} ${c.toSectionId}', 'full'),
                child: Text('${c.courseCode} ${c.toSectionId} is full too'),
              ),
        ],
      ],
    );
  }

  Future<void> _avoid() async {
    final picked = await chooseAvoided(context, session);
    if (picked == null || !mounted) return;
    final ok = await session.saveAvoided(instructors: picked.instructors, hours: {for (final (d, h) in picked.hours) '${d.name} $h'});
    if (!ok) ToastService.showError('Could not save what to avoid.');
    if (mounted) refresh();
  }

  /// Above Save: what backups should keep for last.
  Widget _avoidRow() {
    final theme = Theme.of(context);
    final now = avoidedSummary(session);
    return Material(
      color: AppDesign.cardColor(context),
      borderRadius: AppDesign.cardBorderRadius(context),
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: const Icon(Icons.person_off_outlined),
        title: Text(now.isEmpty ? 'Avoid an instructor or time' : 'Avoiding', style: theme.textTheme.titleSmall),
        subtitle: Text(
          now.isEmpty ? 'They become your last backups' : now,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        trailing: const Icon(Icons.chevron_right_rounded),
        onTap: _noCourses ? null : _avoid,
      ),
    );
  }
}
