import 'package:flutter/material.dart';
import '../models/cgpa_data.dart';
import '../utils/design_constants.dart';
import '../constants/app_constants.dart';
import '../utils/page_info_helper.dart';
import '../widgets/common/app_dropdown.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/tabulr_surface.dart';
import '../utils/grade_utils.dart' as grade_utils;

class CGBoosterScreen extends StatefulWidget {
  final CGPAData cgpaData;

  const CGBoosterScreen({super.key, required this.cgpaData});

  @override
  State<CGBoosterScreen> createState() => _CGBoosterScreenState();
}

class _CGBoosterScreenState extends State<CGBoosterScreen> {
  final TextEditingController _targetController = TextEditingController();
  final TextEditingController _maxCreditsController = TextEditingController();
  List<_RepeatCandidate> _candidates = [];
  List<_BoostResult> _results = [];

  /// Why there are no results yet, shown where the results would be.
  String? _status = 'Enter a target CG to see which retakes get you there.';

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
    _buildCandidates();
  }

  @override
  void dispose() {
    _targetController.dispose();
    _maxCreditsController.dispose();
    super.dispose();
  }

  void _buildCandidates() {
    // Shared with the CGPA and Grade Planner so all three agree on which
    // attempt of a repeated course is the current one — iterating the semester
    // map directly would order by Firestore's lexicographic doc IDs, which puts
    // summer terms after final year.
    final latest = {
      for (final a in widget.cgpaData.latestAttempts().values)
        a.entry.courseCode: _CandidateInfo(
          entry: a.entry,
          semester: a.semester,
        ),
    };

    final history = widget.cgpaData.attemptHistory();
    _candidates =
        latest.values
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

  /// Re-runs the search on every input change. At most 2^8 subsets, so this
  /// is instant and the page needs no "calculate" button.
  void _recalculate() {
    final targetText = _targetController.text.trim();
    final targetCG = double.tryParse(targetText);
    final maxCredits =
        double.tryParse(_maxCreditsController.text.trim()) ?? double.infinity;
    final selected = _candidates.where((c) => c.selected).toList();

    String? status;
    var results = <_BoostResult>[];
    if (targetText.isEmpty) {
      status = 'Enter a target CG to see which retakes get you there.';
    } else if (targetCG == null || targetCG <= 0 || targetCG > 10) {
      status = 'Target CG must be between 0 and 10.';
    } else if (targetCG <= _currentCGPA) {
      status = 'You are already at ${_currentCGPA.toStringAsFixed(2)}.';
    } else if (selected.isEmpty) {
      status = 'Tick at least one course to consider.';
    } else {
      results = _findRepeatCombinations(
        targetCG: targetCG,
        maxCredits: maxCredits,
        candidates: selected,
      );
      if (results.isEmpty) {
        status =
            _bestGrade == 'A'
                ? 'No mix of the ticked courses reaches $targetText.'
                : 'No mix reaches $targetText with grades up to $_bestGrade.';
      }
    }
    setState(() {
      _results = results;
      _status = status;
    });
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

    // Generate subsets up to size 8 to keep it tractable
    final maxSubsetSize = n.clamp(0, 8);

    for (int mask = 1; mask < (1 << maxSubsetSize); mask++) {
      final subset = <_RepeatCandidate>[];
      double subsetCredits = 0;
      for (int i = 0; i < maxSubsetSize; i++) {
        if (mask & (1 << i) != 0) {
          subset.add(candidates[i]);
          subsetCredits += candidates[i].credits;
        }
      }
      if (subsetCredits > maxCredits) continue;

      // Calculate the grade points freed up by removing old grades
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

  // Assign minimum grades to each course in subset to reach the target.
  // Strategy: give each course the lowest grade that still improves, then
  // bump from worst-graded upward until target is met.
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

    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        titleWidget: AppDesign.iconTitle(
          context,
          icon: Icons.trending_up_rounded,
          title: 'CG Booster',
          subtitle: 'Find retakes to hit a target CGPA',
        ),
        actions: [PageInfoHelper.infoButton(context, PageInfoHelper.cgBooster)],
      ),
      body:
          _candidates.isEmpty
              ? const EmptyStateWidget(
                icon: Icons.school_outlined,
                title: 'No graded courses yet',
                subtitle: 'Add your grades in the CGPA calculator first.',
              )
              : LayoutBuilder(
                builder: (context, constraints) {
                  // Same cards as Grade Planner and Trends. Wide screens put
                  // the answer beside the inputs so a change shows at once.
                  final wide = constraints.maxWidth >= 840;
                  const gap = SizedBox(
                    height: AppDesign.spacingMd,
                    width: AppDesign.spacingMd,
                  );
                  final header = _headerCard(scheme);
                  final target = _card(
                    title: 'Where do you want to get?',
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
                                          header,
                                          gap,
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
                                    header,
                                    gap,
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
              ),
    );
  }

  /// The stat card Trends opens with, so the CG screens read as one set.
  Widget _headerCard(ColorScheme scheme) {
    final text = Theme.of(context).textTheme;
    return TabulrSurface(
      level: TabulrSurfaceLevel.raised,
      padding: const EdgeInsets.all(AppDesign.spacingLg),
      child: SizedBox(
        width: double.infinity,
        child: Wrap(
          spacing: AppDesign.spacingMd,
          runSpacing: AppDesign.spacingXs,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.end,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Current CGPA',
                  style: text.labelMedium?.copyWith(
                    color: scheme.onSurface.withValues(
                      alpha: AppDesign.opacityMedium,
                    ),
                  ),
                ),
                Text(
                  _currentCGPA.toStringAsFixed(2),
                  style: text.displaySmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
              ],
            ),
            Text(
              'over ${_totalCredits.toStringAsFixed(0)} $_unit',
              style: text.labelMedium?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// A titled panel, as `_card` in the trajectory screen.
  Widget _card({required String title, Widget? trailing, required Widget child}) {
    return TabulrSurface(
      padding: const EdgeInsets.all(AppDesign.spacingMd),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (trailing != null) trailing,
            ],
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
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _targetController,
                onChanged: (_) => _recalculate(),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: AppDesign.inputDecoration(
                  context,
                  label: 'Target CGPA',
                  hint: 'e.g. 8.0',
                ),
              ),
            ),
            const SizedBox(width: AppDesign.spacingSm),
            Expanded(
              child: TextField(
                controller: _maxCreditsController,
                onChanged: (_) => _recalculate(),
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: AppDesign.inputDecoration(
                  context,
                  label: 'Max $_unit',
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
        style: TextButton.styleFrom(
          visualDensity: VisualDensity.compact,
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          padding: const EdgeInsets.symmetric(horizontal: AppDesign.spacingSm),
          minimumSize: Size.zero,
        ),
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
          color: color,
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
      return _card(
        title: 'Ways to get there',
        child: Text(
          status,
          style: text.bodyMedium?.copyWith(
            color: scheme.onSurface.withValues(alpha: 0.7),
          ),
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

  Widget _resultRow(int index, _BoostResult result, ColorScheme scheme) {
    final text = Theme.of(context).textTheme;
    final success = AppDesign.success(context);
    final delta = result.resultingCG - _currentCGPA;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              'Option ${index + 1}',
              style: text.labelMedium?.copyWith(
                color: scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(width: AppDesign.spacingSm),
            Text(
              'CGPA ${result.resultingCG.toStringAsFixed(2)}',
              style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(width: AppDesign.spacingXs),
            Icon(Icons.trending_up, size: 16, color: success),
            const SizedBox(width: AppDesign.spacingXxs),
            Text(
              '+${delta.toStringAsFixed(2)}',
              style: text.labelMedium?.copyWith(
                color: success,
                fontWeight: FontWeight.w600,
              ),
            ),
            const Spacer(),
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
