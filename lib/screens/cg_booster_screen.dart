import 'package:flutter/material.dart';
import '../models/cgpa_data.dart';
import '../services/ui/responsive_service.dart';
import '../utils/design_constants.dart';
import '../constants/app_constants.dart';
import '../utils/page_info_helper.dart';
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

  @override
  Widget build(BuildContext context) {
    final isMobile = ResponsiveService.isMobile(context);
    final scheme = Theme.of(context).colorScheme;

    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        title: 'CG Booster',
        actions: [PageInfoHelper.infoButton(context, PageInfoHelper.cgBooster)],
      ),
      body:
          _candidates.isEmpty
              ? _buildEmptyState(scheme)
              : LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 840;
                  final target = _buildTargetPanel(scheme);
                  final results = _buildResults(scheme);
                  final courses = _buildCandidatesList(scheme);
                  return SingleChildScrollView(
                    padding: EdgeInsets.all(isMobile ? 12 : 24),
                    child: Center(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 1100),
                        child:
                            wide
                                // Setup left, answer right: nothing to scroll
                                // past to see what a change did.
                                ? Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(
                                      child: Column(
                                        children: [
                                          target,
                                          const SizedBox(height: 12),
                                          courses,
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 16),
                                    Expanded(child: results),
                                  ],
                                )
                                // Phone: the answer sits right under the
                                // question; the course list is for tuning.
                                : Column(
                                  crossAxisAlignment: CrossAxisAlignment.stretch,
                                  children: [
                                    target,
                                    const SizedBox(height: 12),
                                    results,
                                    const SizedBox(height: 12),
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

  Widget _buildEmptyState(ColorScheme scheme) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.school_outlined,
            size: 64,
            color: scheme.onSurface.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 16),
          Text(
            'No graded courses found',
            style: TextStyle(color: scheme.onSurface.withValues(alpha: 0.7)),
          ),
          const SizedBox(height: 8),
          Text(
            'Import your grades in the CGPA calculator first.',
            style: TextStyle(
              fontSize: 13,
              color: scheme.onSurface.withValues(alpha: 0.7),
            ),
          ),
        ],
      ),
    );
  }

  /// Current CG → target on one line; the knobs most people never touch
  /// fold away under Advanced.
  Widget _buildTargetPanel(ColorScheme scheme) {
    final unit = widget.cgpaData.isInCreditHours == true ? 'hours' : 'units';
    return TabulrSurface(
      level: TabulrSurfaceLevel.panel,
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Now',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                  Text(
                    _currentCGPA.toStringAsFixed(2),
                    style: TextStyle(
                      fontSize: 28,
                      fontWeight: FontWeight.bold,
                      color: scheme.onSurface,
                      height: 1.1,
                    ),
                  ),
                  Text(
                    'over ${_totalCredits.toStringAsFixed(0)} $unit',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurface.withValues(alpha: 0.7),
                    ),
                  ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: Icon(Icons.arrow_forward_rounded, color: scheme.primary),
              ),
              Expanded(
                child: TextField(
                  controller: _targetController,
                  onChanged: (_) => _recalculate(),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: scheme.primary,
                  ),
                  decoration: AppDesign.inputDecoration(
                    context,
                    label: 'Target CG',
                    hint: 'e.g. 8.0',
                  ),
                ),
              ),
            ],
          ),
          Theme(
            // ExpansionTile draws divider lines that clash with the panel.
            data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
            child: ExpansionTile(
              tilePadding: EdgeInsets.zero,
              childrenPadding: const EdgeInsets.only(bottom: 12),
              title: Text(
                'Advanced settings',
                style: TextStyle(fontSize: 14, color: scheme.onSurface),
              ),
              subtitle: _advancedSummary(scheme),
              children: [
                TextField(
                  controller: _maxCreditsController,
                  onChanged: (_) => _recalculate(),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: AppDesign.inputDecoration(
                    context,
                    label: 'Most $unit you would repeat',
                    hint: 'No limit',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: _bestGrade,
                  decoration: AppDesign.inputDecoration(
                    context,
                    label: 'Best grade you expect in a retake',
                  ),
                  items: [
                    // E can't improve anything, so it is no use as a cap.
                    for (final g in _grades.where((g) => g != 'E'))
                      DropdownMenuItem(
                        value: g,
                        child: Text(
                          '$g (${_gradePoints[_grades.indexOf(g)].toStringAsFixed(0)} points)',
                        ),
                      ),
                  ],
                  onChanged: (g) {
                    if (g == null) return;
                    _bestGrade = g;
                    _recalculate();
                  },
                ),
                const SizedBox(height: 6),
                Text(
                  'Plans only use grades up to this. Courses where you '
                  'already have it or better are skipped.',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurface.withValues(alpha: 0.7),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Says which advanced settings are on, so a folded panel can't hide why
  /// the results look the way they do.
  Widget? _advancedSummary(ColorScheme scheme) {
    final parts = [
      if (_bestGrade != 'A') 'grades up to $_bestGrade',
      if (double.tryParse(_maxCreditsController.text.trim()) case final m?)
        'at most ${m.toStringAsFixed(0)} to repeat',
    ];
    if (parts.isEmpty) return null;
    return Text(
      parts.join(' · '),
      style: TextStyle(fontSize: 12, color: scheme.primary),
    );
  }

  Widget _buildCandidatesList(ColorScheme scheme) {
    final open = _candidates.where((c) => !c.atRepeatLimit).toList();
    final ticked = open.where((c) => c.selected).length;
    return TabulrSurface(
      level: TabulrSurfaceLevel.panel,
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'Courses to consider · $ticked of ${open.length}',
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              TextButton(
                onPressed: () {
                  final allSelected = open.every((c) => c.selected);
                  for (final c in open) {
                    c.selected = !allSelected;
                  }
                  _recalculate();
                },
                child: Text(
                  open.every((c) => c.selected) ? 'Deselect all' : 'Select all',
                ),
              ),
            ],
          ),
          ..._candidates.map((c) => _buildCandidateRow(c, scheme)),
        ],
      ),
    );
  }

  /// "Repeated once (2-1)" style note, or the reason it can't be retaken.
  Widget? _repeatNote(_RepeatCandidate c, ColorScheme scheme) {
    final repeats = c.takenIn.length - 1;
    if (repeats <= 0) return null;
    final when = c.takenIn.skip(1).join(', ');
    final times =
        repeats == 1 ? 'once' : (repeats == 2 ? 'twice' : '$repeats times');
    final text =
        c.atRepeatLimit
            ? 'Repeated $times ($when) · no more retakes allowed'
            : 'Repeated $times ($when)';
    final color = c.atRepeatLimit ? scheme.error : scheme.tertiary;
    return Padding(
      padding: const EdgeInsets.only(top: 2),
      child: Row(
        children: [
          Icon(
            c.atRepeatLimit ? Icons.block : Icons.replay,
            size: 12,
            color: color,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: color,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCandidateRow(_RepeatCandidate candidate, ColorScheme scheme) {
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
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          children: [
            SizedBox(
              width: 24,
              height: 24,
              child: Checkbox(
                value: candidate.selected,
                onChanged: locked ? null : (_) => toggle(),
                visualDensity: VisualDensity.compact,
              ),
            ),
            const SizedBox(width: 10),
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
                            fontSize: 13,
                            color: scheme.onSurface.withValues(
                              alpha: dim ? 0.4 : 0.7,
                            ),
                          ),
                        ),
                      ],
                    ),
                    style: TextStyle(
                      color: scheme.onSurface.withValues(alpha: dim ? 0.5 : 1),
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (note != null) note,
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              '${candidate.credits.toStringAsFixed(0)}'
              '${widget.cgpaData.isInCreditHours == true ? ' ch' : ' cr'}',
              style: TextStyle(
                fontSize: 12,
                color: scheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 36,
              padding: const EdgeInsets.symmetric(vertical: 2),
              decoration: BoxDecoration(
                color: _gradeColor(
                  candidate.currentGrade,
                ).withValues(alpha: 0.15),
                borderRadius: AppDesign.cardBorderRadius(context),
              ),
              child: Text(
                candidate.currentGrade,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: _gradeColor(candidate.currentGrade),
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildResults(ColorScheme scheme) {
    final status = _status;
    if (status != null) {
      return TabulrSurface(
        level: TabulrSurfaceLevel.panel,
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Icon(Icons.bolt, color: scheme.primary),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                status,
                style: TextStyle(color: scheme.onSurface.withValues(alpha: 0.8)),
              ),
            ),
          ],
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            _results.length == 1
                ? '1 way to get there'
                : '${_results.length} ways to get there, fewest ${widget.cgpaData.isInCreditHours == true ? 'hours' : 'units'} first',
            style: TextStyle(fontWeight: FontWeight.w600, color: scheme.onSurface),
          ),
        ),
        ..._results.asMap().entries.map(
          (e) => _buildResultCard(e.key, e.value, scheme),
        ),
      ],
    );
  }

  Widget _buildResultCard(int index, _BoostResult result, ColorScheme scheme) {
    final cgDelta = result.resultingCG - _currentCGPA;
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: AppDesign.cardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  color: scheme.primary.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    '${index + 1}',
                    style: TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 13,
                      color: scheme.primary,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                'CG ${result.resultingCG.toStringAsFixed(2)}',
                style: TextStyle(
                  fontWeight: FontWeight.bold,
                  fontSize: 16,
                  color: scheme.onSurface,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: Colors.green.withValues(alpha: 0.1),
                  borderRadius: AppDesign.cardBorderRadius(context),
                ),
                child: Text(
                  '+${cgDelta.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Colors.green,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '${result.totalRepeatCredits.toStringAsFixed(0)} '
                '${widget.cgpaData.isInCreditHours == true ? 'hours' : 'units'}',
                style: TextStyle(
                  fontSize: 13,
                  color: scheme.onSurface.withValues(alpha: 0.6),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ...result.changes.map(
            (change) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: Row(
                children: [
                  Expanded(
                    flex: 3,
                    child: Text(
                      '${change.courseCode} (${change.credits.toStringAsFixed(0)} cr)',
                      style: TextStyle(fontSize: 13, color: scheme.onSurface),
                    ),
                  ),
                  Container(
                    width: 36,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: _gradeColor(
                        change.oldGrade,
                      ).withValues(alpha: 0.1),
                      borderRadius: AppDesign.cardBorderRadius(context),
                    ),
                    child: Text(
                      change.oldGrade,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _gradeColor(change.oldGrade),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    child: Icon(
                      Icons.arrow_forward,
                      size: 14,
                      color: scheme.onSurface.withValues(alpha: 0.4),
                    ),
                  ),
                  Container(
                    width: 36,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: _gradeColor(
                        change.newGrade,
                      ).withValues(alpha: 0.15),
                      borderRadius: AppDesign.cardBorderRadius(context),
                    ),
                    child: Text(
                      change.newGrade,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: _gradeColor(change.newGrade),
                      ),
                      textAlign: TextAlign.center,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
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
