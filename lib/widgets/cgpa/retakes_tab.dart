import '../common/app_button_styles.dart';
import 'package:flutter/material.dart';
import '../../models/cgpa_data.dart';
import '../../utils/design_constants.dart';
import '../../constants/app_constants.dart';
import '../common/app_dropdown.dart';
import '../common/empty_state_widget.dart';
import '../common/tabulr_surface.dart';
import '../../utils/grade_utils.dart' as grade_utils;

/// Which cleared courses could be repeated to reach [target].
class RetakesTab extends StatefulWidget {
  const RetakesTab({
    super.key,
    required this.cgpaData,
    required this.target,
    this.elsewhere,
  });

  final CGPAData cgpaData;
  final double target;

  /// Shown when the target is out of reach here.
  final Widget? elsewhere;

  /// The CGPA with an A in every retake a plan can use.
  static double bestPossible(CGPAData data) {
    final credits = data.effectiveTotalCredits;
    if (credits <= 0) return 0;
    final gain = _mostToGain(_candidatesIn(data).where((c) => c.selected), 10)
        .fold(0.0, (sum, c) => sum + c.credits * (10 - c.currentGradePoints));
    return (data.effectiveTotalGradePoints + gain) / credits;
  }

  /// More would mean too many combinations to try.
  static const _maxCourses = 8;

  /// The courses a retake at [best] points would lift the CGPA most with.
  static List<_RepeatCandidate> _mostToGain(
    Iterable<_RepeatCandidate> courses,
    double best,
  ) {
    double gain(_RepeatCandidate c) => c.credits * (best - c.currentGradePoints);
    return (courses.toList()..sort((a, b) => gain(b).compareTo(gain(a))))
        .take(_maxCourses)
        .toList();
  }

  static List<_RepeatCandidate> _candidatesIn(CGPAData data) {
    // Same attempt rule as the CGPA itself.
    final latest = {
      for (final a in data.latestAttempts().values)
        a.entry.courseCode: _CandidateInfo(
          entry: a.entry,
          semester: a.semester,
        ),
    };

    final history = data.attemptHistory();
    return latest.values
            .where(
              (c) => c.entry.gradePoints < 10.0 && c.entry.gradePoints > 0.0,
            )
            .map((c) {
              final taken = history[c.entry.courseCode] ?? [c.semester];
              return _RepeatCandidate(
                courseCode: c.entry.courseCode,
                courseTitle: c.entry.courseTitle,
                credits: c.entry.credits,
                currentGrade: c.entry.grade!,
                currentGradePoints: c.entry.gradePoints,
                semester: c.semester,
                takenIn: taken,
                selected: taken.length - 1 < CGPAData.maxRepeats,
              );
            })
            .toList()
          ..sort(
            (a, b) => a.currentGradePoints.compareTo(b.currentGradePoints),
          );
  }

  @override
  State<RetakesTab> createState() => _RetakesTabState();
}

class _RetakesTabState extends State<RetakesTab>
    with AutomaticKeepAliveClientMixin {
  final TextEditingController _maxCreditsController = TextEditingController();
  late final List<_RepeatCandidate> _candidates = RetakesTab._candidatesIn(
    widget.cgpaData,
  );
  List<_BoostResult> _results = [];

  /// Why there are no results yet, shown where the results would be.
  String? _status;
  bool _outOfReach = false;

  /// The best grade the student expects in a retake. Combinations never plan
  /// above it, so "repeat it and get an A" stops being the only answer.
  String _bestGrade = 'A';
  int get _capIdx => _grades.indexOf(_bestGrade);

  static final _grades = GradeConstants.normal;
  static final _gradePoints = GradeConstants.points;

  double get _currentCGPA => widget.cgpaData.cgpa;
  double get _totalCredits => widget.cgpaData.effectiveTotalCredits;
  double get _totalGradePoints => widget.cgpaData.effectiveTotalGradePoints;

  Color _gradeColor(String grade) =>
      grade_utils.getGradeColor(grade, scheme: Theme.of(context).colorScheme);

  @override
  void initState() {
    super.initState();
    _search();
  }

  @override
  bool get wantKeepAlive => true;

  @override
  void didUpdateWidget(RetakesTab old) {
    super.didUpdateWidget(old);
    if (old.target != widget.target) _search();
  }

  @override
  void dispose() {
    _maxCreditsController.dispose();
    super.dispose();
  }

  /// Re-runs the search on every input change. At most 2^8 subsets, so this
  /// is instant and the page needs no "calculate" button.
  void _recalculate() => setState(_search);

  void _search() {
    final targetCG = widget.target;
    final targetText = targetCG.toStringAsFixed(2);
    final maxCredits =
        double.tryParse(_maxCreditsController.text.trim()) ?? double.infinity;
    final selected = _candidates.where((c) => c.selected).toList();

    String? status;
    var results = <_BoostResult>[];
    var outOfReach = false;
    if (targetCG <= _currentCGPA) {
      status = 'You are already at ${_currentCGPA.toStringAsFixed(2)}.';
    } else if (selected.isEmpty) {
      status = 'Tick at least one course to consider.';
    } else {
      results = _findRepeatCombinations(
        targetCG: targetCG,
        maxCredits: maxCredits,
        candidates: RetakesTab._mostToGain(
          selected.where((c) => c.credits <= maxCredits),
          _gradeToPoints(_bestGrade),
        ),
      );
      if (results.isEmpty) {
        outOfReach = true;
        status =
            _bestGrade == 'A'
                ? 'No mix of ${selected.length > RetakesTab._maxCourses ? 'up to ${RetakesTab._maxCourses} of ' : ''}the ticked courses reaches $targetText.'
                : 'No mix reaches $targetText with grades up to $_bestGrade.';
      }
    }
    _results = results;
    _status = status;
    _outOfReach = outOfReach;
  }

  /// Each ticked course retaken on its own at the best grade expected, for when
  /// there is no plan to show. Biggest change first.
  List<_BoostResult> get _oneByOne {
    final maxCredits =
        double.tryParse(_maxCreditsController.text.trim()) ?? double.infinity;
    final best = _gradeToPoints(_bestGrade);
    return [
      for (final c in _candidates)
        if (c.selected &&
            c.credits <= maxCredits &&
            c.currentGradePoints < best)
          _BoostResult(
            changes: [
              _CourseChange(
                courseCode: c.courseCode,
                courseTitle: c.courseTitle,
                credits: c.credits,
                oldGrade: c.currentGrade,
                newGrade: _bestGrade,
              ),
            ],
            resultingCG:
                (_totalGradePoints + c.credits * (best - c.currentGradePoints)) /
                _totalCredits,
            totalRepeatCredits: c.credits,
          ),
    ]..sort((a, b) => b.resultingCG.compareTo(a.resultingCG));
  }

  List<_BoostResult> _findRepeatCombinations({
    required double targetCG,
    required double maxCredits,
    required List<_RepeatCandidate> candidates,
  }) {
    final results = <_BoostResult>[];
    final n = candidates.length;

    // Required total grade points to hit target
    final requiredTotalGP = targetCG * _totalCredits;

    for (int mask = 1; mask < (1 << n); mask++) {
      final subset = <_RepeatCandidate>[];
      double subsetCredits = 0;
      for (int i = 0; i < n; i++) {
        if (mask & (1 << i) != 0) {
          subset.add(candidates[i]);
          subsetCredits += candidates[i].credits;
        }
      }
      if (subsetCredits > maxCredits) continue;

      double oldGP = 0;
      for (final c in subset) {
        oldGP += c.credits * c.currentGradePoints;
      }
      final baseGP = _totalGradePoints - oldGP;

      // For each course in the subset, find the minimum new grade needed
      // Try assigning the best possible grades starting from A
      final newGrades = _assignMinGrades(
        subset: subset,
        baseGP: baseGP,
        requiredTotalGP: requiredTotalGP,
      );

      if (newGrades == null) continue;

      // Verify all new grades are strictly better than old ones
      bool allBetter = true;
      for (int i = 0; i < subset.length; i++) {
        final newGP = _gradeToPoints(newGrades[i]);
        if (newGP <= subset[i].currentGradePoints) {
          allBetter = false;
          break;
        }
      }
      if (!allBetter) continue;

      double newTotalGP = baseGP;
      for (int i = 0; i < subset.length; i++) {
        newTotalGP += subset[i].credits * _gradeToPoints(newGrades[i]);
      }
      final resultingCG = newTotalGP / _totalCredits;

      if (resultingCG < targetCG - 0.005) continue;

      final courseChanges = <_CourseChange>[];
      for (int i = 0; i < subset.length; i++) {
        courseChanges.add(
          _CourseChange(
            courseCode: subset[i].courseCode,
            courseTitle: subset[i].courseTitle,
            credits: subset[i].credits,
            oldGrade: subset[i].currentGrade,
            newGrade: newGrades[i],
          ),
        );
      }

      results.add(
        _BoostResult(
          changes: courseChanges,
          resultingCG: resultingCG,
          totalRepeatCredits: subsetCredits,
        ),
      );
    }

    // Sort: fewest credits first, then fewest courses, then closest to target
    results.sort((a, b) {
      final creditCmp = a.totalRepeatCredits.compareTo(b.totalRepeatCredits);
      if (creditCmp != 0) return creditCmp;
      final countCmp = a.changes.length.compareTo(b.changes.length);
      if (countCmp != 0) return countCmp;
      return (a.resultingCG - targetCG).abs().compareTo(
        (b.resultingCG - targetCG).abs(),
      );
    });

    // Deduplicate by course set
    final seen = <String>{};
    final unique = <_BoostResult>[];
    for (final r in results) {
      final key = r.changes
          .map((c) => '${c.courseCode}:${c.newGrade}')
          .join('|');
      if (seen.add(key)) unique.add(r);
      if (unique.length >= 10) break;
    }

    return unique;
  }

  // Gives each course the lowest grade that still improves, then raises the
  // worst until the target is met.
  List<String>? _assignMinGrades({
    required List<_RepeatCandidate> subset,
    required double baseGP,
    required double requiredTotalGP,
  }) {
    // Start each course at the minimum improvement grade
    final gradeIndices = <int>[];
    for (final c in subset) {
      final currentIdx = _gradePoints.indexWhere(
        (gp) => gp == c.currentGradePoints,
      );
      final minBetterIdx = currentIdx >= 1 ? currentIdx - 1 : -1;
      // Already at or above the cap: a retake can't improve it.
      if (minBetterIdx < _capIdx) return null;
      gradeIndices.add(minBetterIdx);
    }

    // Check if achievable even with every course at the cap
    double maxGP = baseGP;
    for (final c in subset) {
      maxGP += c.credits * _gradePoints[_capIdx];
    }
    if (maxGP < requiredTotalGP) return null;

    // Iteratively improve the worst grade until target is met
    for (int iter = 0; iter < 100; iter++) {
      double currentGP = baseGP;
      for (int i = 0; i < subset.length; i++) {
        currentGP += subset[i].credits * _gradePoints[gradeIndices[i]];
      }
      if (currentGP >= requiredTotalGP) {
        return gradeIndices.map((i) => _grades[i]).toList();
      }

      // Find the course with the worst new grade and bump it
      int worstIdx = -1;
      int worstGrade = -1;
      for (int i = 0; i < gradeIndices.length; i++) {
        if (gradeIndices[i] > _capIdx && gradeIndices[i] > worstGrade) {
          worstGrade = gradeIndices[i];
          worstIdx = i;
        }
      }
      if (worstIdx == -1) return null;
      gradeIndices[worstIdx]--;
    }

    return null;
  }

  double _gradeToPoints(String grade) => GradeConstants.pointsFor(grade);

  String get _unit =>
      widget.cgpaData.isInCreditHours == true ? 'hours' : 'units';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    super.build(context);
    if (_candidates.isEmpty) {
      return const EmptyStateWidget(
        icon: Icons.school_outlined,
        title: 'No courses to retake',
        subtitle: 'Grades below A in your CGPA calculator show up here.',
      );
    }
    return LayoutBuilder(
                builder: (context, constraints) {
                  // Same cards as Grade Planner and Trends. Wide screens put
                  // the answer beside the inputs so a change shows at once.
                  final wide = constraints.maxWidth >= 840;
                  const gap = SizedBox(
                    height: AppDesign.spacingMd,
                    width: AppDesign.spacingMd,
                  );
                  final target = _card(
                    title: 'Your limits',
                    child: _targetInputs(scheme),
                  );
                  final results = _resultsCard(scheme);
                  final courses = _coursesCard(scheme);
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(AppDesign.spacingMd),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1100),
                        child:
                            wide
                                ? Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        children: [
                                          target,
                                          gap,
                                          courses,
                                        ],
                                      ),
                                    ),
                                    gap,
                                    Expanded(child: results),
                                  ],
                                )
                                : Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    target,
                                    gap,
                                    results,
                                    gap,
                                    courses,
                                  ],
                                ),
                      ),
                    ),
                  );
                },
              );
  }

  /// A titled panel, as `_card` in the trajectory screen.
  Widget _card({required String title, Widget? trailing, required Widget child}) {
    return TabulrSurface(
      padding: const EdgeInsets.all(AppDesign.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: double.infinity,
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: AppDesign.spacingSm,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                if (trailing != null) trailing,
              ],
            ),
          ),
          const SizedBox(height: 12),
          child,
        ],
      ),
    );
  }

  Widget _targetInputs(ColorScheme scheme) {
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'This is only the maths. Check with BITS which courses you may repeat.',
          style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _maxCreditsController,
                onChanged: (_) => _recalculate(),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: AppDesign.inputDecoration(
                  context,
                  label: 'Most $_unit you would retake',
                  hint: 'No limit',
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: Text(
                'Best grade you expect in a retake',
                style: text.bodyMedium,
              ),
            ),
            AppDropdown<String>(
              value: _bestGrade,
              width: 96,
              height: 40,
              isExpanded: true,
              items: [
                // E can't improve anything, so it is no use as a cap.
                for (final g in _grades.where((g) => g != 'E'))
                  DropdownMenuItem(value: g, child: Text(g)),
              ],
              onChanged: (g) {
                if (g == null) return;
                _bestGrade = g;
                _recalculate();
              },
            ),
          ],
        ),
        const SizedBox(height: AppDesign.spacingXs),
        Text(
          'Plans only use grades up to this, so a course where you already '
          'have it is left out.',
          style: text.bodySmall?.copyWith(
            color: scheme.onSurface.withValues(alpha: 0.7),
          ),
        ),
      ],
    );
  }

  Widget _coursesCard(ColorScheme scheme) {
    final open = _candidates.where((c) => !c.atRepeatLimit).toList();
    final ticked = open.where((c) => c.selected).length;
    return _card(
      title: 'Courses to consider · $ticked of ${open.length}',
      trailing: TextButton(
        // Compact, so this card's title line is as tall as the others'.
        style: AppButtonStyles.inline,
        onPressed: () {
          final allSelected = open.every((c) => c.selected);
          for (final c in open) {
            c.selected = !allSelected;
          }
          _recalculate();
        },
        child: Text(open.every((c) => c.selected) ? 'Deselect all' : 'Select all'),
      ),
      child: Column(
        children: [
          for (final c in _candidates) _buildCandidateRow(c, scheme),
        ],
      ),
    );
  }

  /// "Repeated once (2-1)", or the reason a course can't be retaken.
  Widget? _repeatNote(_RepeatCandidate c, ColorScheme scheme) {
    final repeats = c.takenIn.length - 1;
    if (repeats <= 0) return null;
    final when = c.takenIn.skip(1).join(', ');
    final times =
        repeats == 1 ? 'once' : (repeats == 2 ? 'twice' : '$repeats times');
    final color = c.atRepeatLimit ? scheme.error : scheme.tertiary;
    return Padding(
      padding: const EdgeInsets.only(top: AppDesign.spacingXxs),
      child: Row(
        children: [
          Icon(
            c.atRepeatLimit ? Icons.block : Icons.replay,
            size: 12,
            color: color,
          ),
          const SizedBox(width: AppDesign.spacingXs),
          Flexible(
            child: Text(
              c.atRepeatLimit
                  ? 'Repeated $times ($when) · no more retakes allowed'
                  : 'Repeated $times ($when)',
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _gradePill(String grade, {bool strong = false}) {
    final color = _gradeColor(grade);
    return Container(
      width: 36,
      padding: const EdgeInsets.symmetric(vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: strong ? 0.18 : 0.1),
        borderRadius: AppDesign.chipBorderRadius(context),
      ),
      child: Text(
        grade,
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
          // The grade colour on its own tint is too faint to read.
          color: Theme.of(context).colorScheme.onSurface,
        ),
      ),
    );
  }

  Widget _buildCandidateRow(_RepeatCandidate candidate, ColorScheme scheme) {
    final text = Theme.of(context).textTheme;
    final locked = candidate.atRepeatLimit;
    final note = _repeatNote(candidate, scheme);
    // Locked rows stay readable; the red note says why.
    final dim = !candidate.selected && !locked;
    void toggle() {
      candidate.selected = !candidate.selected;
      _recalculate();
    }

    return InkWell(
      borderRadius: AppDesign.buttonBorderRadius(context),
      onTap: locked ? null : toggle,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppDesign.spacingSm),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: Semantics(
                label: 'Include ${candidate.courseCode}',
                child: Checkbox(
                  value: candidate.selected,
                  onChanged: locked ? null : (_) => toggle(),
                  visualDensity: VisualDensity.compact,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${candidate.courseCode}  ',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextSpan(
                          text: candidate.courseTitle,
                          style: TextStyle(
                            color: scheme.onSurface.withValues(
                              alpha: dim ? 0.45 : 0.7,
                            ),
                          ),
                        ),
                      ],
                    ),
                    style: text.bodyMedium?.copyWith(
                      color: scheme.onSurface.withValues(alpha: dim ? 0.55 : 1),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (note != null) note,
                ],
              ),
            ),
            const SizedBox(width: AppDesign.spacingSm),
            Text(
              '${candidate.credits.toStringAsFixed(0)} $_unit',
              style: text.labelSmall?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(width: AppDesign.spacingSm),
            _gradePill(candidate.currentGrade, strong: true),
          ],
        ),
      ),
    );
  }

  /// Every way to reach the target, in one card: the options are rows, not
  /// a stack of boxes.
  Widget _resultsCard(ColorScheme scheme) {
    final text = Theme.of(context).textTheme;
    final status = _status;
    if (status != null) {
      final single = _oneByOne;
      return _card(
        title: single.isEmpty ? 'Ways to get there' : 'What each retake could do',
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              status,
              style: text.bodyMedium?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            if (_outOfReach)
              if (widget.elsewhere case final other?) other,
            for (final r in single) ...[
              Divider(height: 24, color: AppDesign.dividerColor(context)),
              _resultRow(null, r, scheme),
            ],
          ],
        ),
      );
    }
    return _card(
      title: 'Ways to get there',
      trailing: Text(
        '${_results.length} found · fewest $_unit first',
        style: text.labelMedium?.copyWith(
          color: scheme.onSurface.withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        children: [
          for (final (i, r) in _results.indexed) ...[
            if (i > 0) Divider(height: 24, color: AppDesign.dividerColor(context)),
            _resultRow(i, r, scheme),
          ],
        ],
      ),
    );
  }

  Widget _resultRow(int? index, _BoostResult result, ColorScheme scheme) {
    final text = Theme.of(context).textTheme;
    final success = AppDesign.success(context);
    // From the figures as shown, so 8.34 to 8.40 reads +0.06.
    double shown(double x) => (x * 100).round() / 100;
    final delta = shown(result.resultingCG) - shown(_currentCGPA);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Wraps with large text instead of running off the card.
        Wrap(
          spacing: AppDesign.spacingSm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (index != null) Text(
              'Option ${index + 1}',
              style: text.labelMedium?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            Text(
              'CGPA ${result.resultingCG.toStringAsFixed(2)}',
              style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            Text(
              '+${delta.toStringAsFixed(2)}',
              style: text.labelMedium?.copyWith(
                color: success,
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              '${result.totalRepeatCredits.toStringAsFixed(0)} $_unit',
              style: text.labelMedium?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
        const SizedBox(height: AppDesign.spacingSm),
        for (final change in result.changes)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: AppDesign.spacingXxs),
            child: Row(
              children: [
                Expanded(
                  child: Text.rich(
                    TextSpan(
                      children: [
                        TextSpan(
                          text: '${change.courseCode}  ',
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        TextSpan(
                          text: change.courseTitle,
                          style: TextStyle(
                            color: scheme.onSurface.withValues(alpha: 0.7),
                          ),
                        ),
                      ],
                    ),
                    style: text.bodyMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: AppDesign.spacingSm),
                _gradePill(change.oldGrade),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDesign.spacingXs,
                  ),
                  child: Icon(
                    Icons.arrow_forward,
                    size: 14,
                    color: scheme.onSurface.withValues(alpha: 0.6),
                  ),
                ),
                _gradePill(change.newGrade, strong: true),
              ],
            ),
          ),
      ],
    );
  }
}

class _CandidateInfo {
  final CourseEntry entry;
  final String semester;
  _CandidateInfo({required this.entry, required this.semester});
}

class _RepeatCandidate {
  final String courseCode;
  final String courseTitle;
  final double credits;
  final String currentGrade;
  final double currentGradePoints;
  final String semester;

  /// Semesters it was registered in, oldest first (see
  /// [CGPAData.attemptHistory]).
  final List<String> takenIn;
  bool selected;

  bool get atRepeatLimit => takenIn.length - 1 >= CGPAData.maxRepeats;

  _RepeatCandidate({
    required this.courseCode,
    required this.courseTitle,
    required this.credits,
    required this.currentGrade,
    required this.currentGradePoints,
    required this.semester,
    required this.takenIn,
    this.selected = true,
  });
}

class _BoostResult {
  final List<_CourseChange> changes;
  final double resultingCG;
  final double totalRepeatCredits;

  _BoostResult({
    required this.changes,
    required this.resultingCG,
    required this.totalRepeatCredits,
  });
}

class _CourseChange {
  final String courseCode;
  final String courseTitle;
  final double credits;
  final String oldGrade;
  final String newGrade;

  _CourseChange({
    required this.courseCode,
    required this.courseTitle,
    required this.credits,
    required this.oldGrade,
    required this.newGrade,
  });
}
