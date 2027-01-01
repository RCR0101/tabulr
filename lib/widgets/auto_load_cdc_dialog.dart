import 'package:flutter/material.dart';

import '../constants/app_constants.dart';
import '../models/cdc_slot.dart';
import '../models/course.dart';
import '../services/core/sample_timetable_service.dart';
import '../services/data/auth_service.dart';
import '../services/data/branch_structure_service.dart';
import '../services/data/config_service.dart';
import '../services/data/courses_master_service.dart';
import '../services/data/profile_service.dart';
import '../services/data/student_batch.dart';
import '../services/ui/responsive_service.dart';
import '../services/ui/secure_logger.dart';
import '../utils/branch_constants.dart' as constants;
import '../utils/design_constants.dart';
import 'common/app_button.dart';
import 'common/app_dialog.dart';
import 'common/app_dropdown.dart';
import 'degree_card.dart';

class AutoLoadCDCResult {
  final String primaryBranch;
  final String? secondaryBranch;
  final String semester;
  final Set<String> chosen;
  final int? batch;

  AutoLoadCDCResult({
    required this.primaryBranch,
    this.secondaryBranch,
    required this.semester,
    this.chosen = const {},
    this.batch,
  });

  /// The profile's degree and semester, or null when the student still has
  /// something to answer: a gap in the profile, a semester not on offer, or a
  /// choice between core courses.
  static Future<AutoLoadCDCResult?> fromProfile(List<String> semesters) async {
    try {
      final profile = await ProfileService().load();
      final branch = profile.primaryBranch, semester = profile.currentSemester;
      final names = constants.branchCodeToName;
      if (!names.containsKey(branch) || !semesters.contains(semester)) {
        return null;
      }
      final second = profile.secondaryBranch;
      final result = AutoLoadCDCResult(
        primaryBranch: branch!,
        secondaryBranch:
            names.containsKey(second) && second != branch ? second : null,
        semester: semester!,
        batch: clampedStudentBatch(),
      );
      final slots = await BranchStructureService()
          .getCoreCourseSlots(
            result.semester,
            result.primaryBranch,
            null,
            result.secondaryBranch,
            batch: result.batch,
          )
          .timeout(AppDurations.shortNetworkTimeout);
      return slots.any((slot) => slot.isChoice) ? null : result;
    } catch (_) {
      return null; // The form asks instead.
    }
  }
}

/// Reusable branch and semester picker used inline and inside a dialog.
class AutoLoadCDCSelector extends StatefulWidget {
  /// What this student last answered here, or null.
  static AutoLoadCDCResult? get lastAnswer {
    final last = _AutoLoadCDCSelectorState._last;
    return last?.$1 != null && last?.$1 == _AutoLoadCDCSelectorState._user ? last?.$2 : null;
  }

  const AutoLoadCDCSelector({
    super.key,
    required this.onSelected,
    this.semesters,
    this.semester,
    this.initialValue,
    this.onCancel,
    this.actionLabel = 'Add courses',
    this.dialogTitle,
  });

  final List<String>? semesters;

  /// The one it opens on, when the page is already showing one.
  final String? semester;
  final AutoLoadCDCResult? initialValue;
  final ValueChanged<AutoLoadCDCResult> onSelected;
  final VoidCallback? onCancel;
  final String actionLabel;

  /// Set when it is the inside of a pop-up rather than part of a page.
  final String? dialogTitle;

  @override
  State<AutoLoadCDCSelector> createState() => _AutoLoadCDCSelectorState();
}

class _AutoLoadCDCSelectorState extends State<AutoLoadCDCSelector> {
  final List<String> _branches = constants.branchCodeToName.keys.toList()
    ..sort();

  late final List<String> _semesters =
      widget.semesters ?? SemesterConstants.yearsOneToFour;
  String? _selectedBranch;
  String? _selectedSecondaryBranch;
  String? _selectedSemester;
  int? _selectedBatch;
  int? _detectedBatch;
  List<CdcSlot>? _choices;
  final Map<int, String> _picks = {};
  bool _resolving = false;

  /// Whether the whole form shows, not just the saved degree and a semester.
  bool _editing = false;
  bool _fromProfile = false;

  String get _semesterHint {
    return 'The ones for your degree and semester';
  }

  bool get _canSubmit => _selectedBranch != null && _selectedSemester != null;
  bool get _canAdvance =>
      !_resolving &&
      (_choices == null ? _canSubmit : _picks.length == _choices!.length);

  @override
  void initState() {
    super.initState();
    _detectedBatch = clampedStudentBatch();
    final initial = widget.initialValue;
    if (initial != null) {
      _selectedBranch = initial.primaryBranch;
      _selectedSecondaryBranch = initial.secondaryBranch;
      if (_semesters.contains(initial.semester)) {
        _selectedSemester = initial.semester;
      }
      _selectedBatch = initial.batch?.clamp(2024, 2026) ?? _detectedBatch;
      return;
    }
    _selectedBatch = _detectedBatch;
    if (_semesters.contains(widget.semester)) _selectedSemester = widget.semester;

    // Profile access is best-effort because previews and tests may not boot Firebase.
    try {
      final profile = ProfileService().cached;
      if (_branches.contains(profile.primaryBranch)) {
        _selectedBranch = profile.primaryBranch;
        _fromProfile = true;
      }
      if (_branches.contains(profile.secondaryBranch) &&
          profile.secondaryBranch != _selectedBranch) {
        _selectedSecondaryBranch = profile.secondaryBranch;
      }
      if (_semesters.contains(profile.currentSemester)) {
        _selectedSemester ??= profile.currentSemester;
      }
    } catch (_) {
      // Empty fields are valid when no profile service is available.
    }
    // Answered here before, on another page: not asked again.
    if (AutoLoadCDCSelector.lastAnswer case final last?) {
      _selectedBranch ??= last.primaryBranch;
      if (_semesters.contains(last.semester)) _selectedSemester ??= last.semester;
    }
    final likely = likelySemester(currentStudentBatch(), ConfigService().currentTerm);
    if (_semesters.contains(likely)) _selectedSemester ??= likely;
  }

  /// The latest answer and whose it was, for as long as the app is open.
  static (String?, AutoLoadCDCResult)? _last;
  static String? get _user {
    try {
      return AuthService().userDocId;
    } catch (_) {
      return null; // Firebase isn't up: previews and tests
    }
  }

  void _finish() {
    _last = (_user, _result);
    widget.onSelected(_result);
  }

  AutoLoadCDCResult get _result => AutoLoadCDCResult(
    primaryBranch: _selectedBranch!,
    secondaryBranch: _selectedSecondaryBranch,
    semester: _selectedSemester!,
    chosen: _picks.values.toSet(),
    batch: _selectedBatch,
  );

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() => _resolving = true);

    List<CdcSlot> slots;
    try {
      slots = await BranchStructureService().getCoreCourseSlots(
        _selectedSemester!,
        _selectedBranch!,
        null,
        _selectedSecondaryBranch,
        batch: _selectedBatch,
      );
    } catch (error) {
      SecureLogger.warning('AUTO_LOAD_CDC', 'Could not resolve optional CDCs', {
        'error': error.toString(),
      });
      slots = const [];
    }
    // The choices are listed by name.
    await CoursesMasterService().ready();
    if (!mounted) return;

    final choices = [
      for (final slot in slots)
        if (slot.isChoice) slot,
    ];
    if (choices.isEmpty) {
      setState(() => _resolving = false);
      _finish();
      return;
    }

    final previous = widget.initialValue?.chosen ?? const <String>{};
    setState(() {
      _choices = choices;
      _picks.clear();
      for (var index = 0; index < choices.length; index++) {
        for (final option in choices[index].options) {
          if (previous.contains(option)) {
            _picks[index] = option;
            break;
          }
        }
      }
      _resolving = false;
    });
  }

  void _advance() {
    if (_choices == null) {
      _submit();
    } else {
      _finish();
    }
  }

  void _back() {
    if (_choices == null) {
      widget.onCancel?.call();
      return;
    }
    setState(() {
      _choices = null;
      _picks.clear();
    });
  }

  void _resetChoices() {
    _choices = null;
    _picks.clear();
  }

  @override
  Widget build(BuildContext context) {
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final steps = AnimatedSwitcher(
          duration: reduceMotion ? Duration.zero : AppDesign.animDurationNormal,
          switchInCurve: Curves.easeOutCubic,
          switchOutCurve: Curves.easeInCubic,
          transitionBuilder: (child, animation) {
            if (reduceMotion) return child;
            final isChoice = child.key == const ValueKey('choice-step');
            final forward = _choices != null;
            final dx = isChoice == forward
                ? (forward ? 0.04 : -0.04)
                : (forward ? -0.04 : 0.04);
            return FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: Offset(dx, 0),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            );
          },
          child: _choices == null
              ? _degreeStep(key: const ValueKey('degree-step'))
              : _choiceStep(key: const ValueKey('choice-step')),
        );
    if (widget.dialogTitle case final title?) {
      return AppDialogFrame(
        title: title,
        subtitle: _choices == null ? _semesterHint : null,
        icon: Icons.playlist_add_check_rounded,
        content: steps,
        actions: [
          AppButton(
            label: _choices == null ? 'Cancel' : 'Back',
            variant: AppButtonVariant.ghost,
            onTap: _back,
          ),
          AppButton(
            label: _choices == null ? widget.actionLabel : 'Use choices',
            isLoading: _resolving,
            onTap: _canAdvance ? _advance : null,
          ),
        ],
      );
    }
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        steps,
        const SizedBox(height: 20),
        LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 360;
            final backButton = widget.onCancel != null || _choices != null
                ? OutlinedButton(
                    onPressed: _back,
                    child: Text(_choices == null ? 'Cancel' : 'Back'),
                  )
                : null;
            final action = FilledButton.icon(
              onPressed: _canAdvance ? _advance : null,
              icon: _resolving
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.playlist_add_check_rounded, size: 18),
              label: Text(
                _choices == null ? widget.actionLabel : 'Use choices',
              ),
            );

            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (backButton != null) backButton,
                  if (backButton != null) const SizedBox(height: 10),
                  action,
                ],
              );
            }
            return Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (backButton != null) backButton,
                if (backButton != null) const SizedBox(width: 10),
                action,
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _degreeStep({required Key key}) => LayoutBuilder(
    key: key,
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 620;
      final branch = _field(
        label: 'Branch',
        child: AppDropdown<String>(
          value: _selectedBranch,
          decoration: AppDesign.inputDecoration(
            context,
            hint: 'Select your branch',
            prefixIcon: const Icon(Icons.account_tree_outlined),
          ),
          items: [
            for (final branch in _branches)
              DropdownMenuItem(
                value: branch,
                child: Text(
                  '$branch - ${constants.branchCodeToName[branch] ?? branch}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (value) {
            ResponsiveService.triggerSelectionFeedback(context);
            setState(() {
              _selectedBranch = value;
              if (_selectedSecondaryBranch == value) {
                _selectedSecondaryBranch = null;
              }
              _resetChoices();
            });
          },
          isExpanded: true,
        ),
      );
      final semester = _field(
        label: 'Semester',
        child: AppDropdown<String>(
          value: _selectedSemester,
          decoration: AppDesign.inputDecoration(
            context,
            hint: 'Select semester',
            prefixIcon: const Icon(Icons.calendar_today_outlined),
          ),
          items: [
            for (final semester in _semesters)
              DropdownMenuItem(
                value: semester,
                child: Text('Semester $semester'),
              ),
          ],
          onChanged: (value) {
            ResponsiveService.triggerSelectionFeedback(context);
            setState(() {
              _selectedSemester = value;
              _resetChoices();
            });
          },
          isExpanded: true,
        ),
      );

      final secondary = _field(
        label: 'Second branch (optional)',
        child: AppDropdown<String?>(
          value: _selectedSecondaryBranch,
          decoration: AppDesign.inputDecoration(
            context,
            prefixIcon: const Icon(Icons.call_split_rounded),
          ),
          items: [
            const DropdownMenuItem<String?>(
              value: null,
              child: Text('Single degree'),
            ),
            for (final branch in _branches.where(
              (item) => item != _selectedBranch,
            ))
              DropdownMenuItem<String?>(
                value: branch,
                child: Text(
                  '$branch - ${constants.branchCodeToName[branch] ?? branch}',
                  overflow: TextOverflow.ellipsis,
                ),
              ),
          ],
          onChanged: (value) {
            ResponsiveService.triggerSelectionFeedback(context);
            setState(() {
              _selectedSecondaryBranch = value;
              _resetChoices();
            });
          },
          isExpanded: true,
        ),
      );
      final yearLabel = _detectedBatch != null && _selectedBatch == _detectedBatch
          ? 'Joining year (from ID)'
          : 'Joining year (optional)';
      final batch = _field(
        label: yearLabel,
        child: AppDropdown<int?>(
          value: _selectedBatch,
          decoration: AppDesign.inputDecoration(
            context,
            hint: 'Auto / default',
            prefixIcon: const Icon(Icons.event_outlined),
          ),
          items: [
            if (_detectedBatch == null)
              const DropdownMenuItem<int?>(
                value: null,
                child: Text('Default curriculum'),
              ),
            for (final e in curriculumBatchLabels.entries)
              DropdownMenuItem<int?>(
                value: e.key,
                child: Text(e.value),
              ),
          ],
          onChanged: (value) {
            ResponsiveService.triggerSelectionFeedback(context);
            setState(() {
              _selectedBatch = value;
              _resetChoices();
            });
          },
          isExpanded: true,
        ),
      );

      if (_fromProfile && !_editing) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DegreeCard(
              branches: [
                _selectedBranch!,
                if (_selectedSecondaryBranch != null) _selectedSecondaryBranch!,
              ],
              detail: joinedLabel(_selectedBatch),
              onChange: () => setState(() => _editing = true),
            ),
            const SizedBox(height: 16),
            semester,
          ],
        );
      }

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.dialogTitle == null) ...[
            if (wide)
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Expanded(child: branch), const SizedBox(width: 16), Expanded(child: semester),
              ])
            else ...[branch, const SizedBox(height: 16), semester],
            const SizedBox(height: 8),
            ExpansionTile(
              tilePadding: const EdgeInsets.symmetric(horizontal: 10),
              title: const Text('Second branch and joining year'),
              subtitle: Text('${_selectedSecondaryBranch ?? "Single degree"} · ${joinedLabel(_selectedBatch)}'),
              children: [secondary, const SizedBox(height: 16), batch],
            ),
          ] else if (wide) ...[
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: branch),
                const SizedBox(width: 16),
                Expanded(child: semester),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: secondary),
                const SizedBox(width: 16),
                Expanded(child: batch),
              ],
            ),
          ] else ...[
            branch,
            const SizedBox(height: 16),
            semester,
            const SizedBox(height: 16),
            secondary,
            const SizedBox(height: 16),
            batch,
          ],
        ],
      );
    },
  );

  Widget _field({required String label, required Widget child}) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        label,
        style: Theme.of(
          context,
        ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w600),
      ),
      const SizedBox(height: 8),
      child,
    ],
  );

  Widget _choiceStep({required Key key}) {
    final scheme = Theme.of(context).colorScheme;
    final choices = _choices!;
    final master = CoursesMasterService();
    return Column(
      key: key,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          choices.length == 1
              ? 'You can choose between courses for one of these. Pick the one you are taking.'
              : '${choices.length} CDCs have alternatives. Pick one course from each group.',
          style: Theme.of(
            context,
          ).textTheme.bodyMedium?.copyWith(color: scheme.onSurfaceVariant),
        ),
        const SizedBox(height: 16),
        for (var index = 0; index < choices.length; index++)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: scheme.surfaceContainerLow,
              borderRadius: AppDesign.cardBorderRadius(context),
              border: Border.all(
                color: _picks.containsKey(index)
                    ? scheme.primary.withValues(alpha: 0.5)
                    : scheme.outlineVariant,
              ),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final option in choices[index].options)
                    RadioListTile<String>(
                      value: option,
                      // ignore: deprecated_member_use
                      groupValue: _picks[index],
                      // ignore: deprecated_member_use
                      onChanged: (value) {
                        ResponsiveService.triggerSelectionFeedback(context);
                        setState(() => _picks[index] = value!);
                      },
                      dense: true,
                      title: Text(
                        option,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(master.getTitle(option)),
                    ),
                ],
              ),
            ),
          ),
      ],
    );
  }
}

class AutoLoadCDCDialog extends StatelessWidget {
  /// Editor and generator use the campus timetable. CGPA entry also needs
  /// past semesters, so it opens the unrestricted dialog directly.
  static Future<AutoLoadCDCResult?> forTimetable(
    BuildContext context,
    List<Course> courses, {
    String? term,
  }) {
    final semesters = SampleTimetableService.semestersFor(courses, term: term);
    return AppDialog.open<AutoLoadCDCResult>(
      context: context,
      builder: (_) => FutureBuilder<List<String>>(
        future: semesters,
        builder: (context, snapshot) {
          if (snapshot.hasError) return const AutoLoadCDCDialog();
          if (!snapshot.hasData) {
            return const AppDialogFrame(
              title: 'Add compulsory courses',
              content: LinearProgressIndicator(semanticsLabel: 'Finding semesters'),
            );
          }
          return AutoLoadCDCDialog(semesters: snapshot.requireData);
        },
      ),
    );
  }

  const AutoLoadCDCDialog({
    super.key,
    this.title = 'Add compulsory courses',
    this.actionLabel = 'Add courses',
    this.semesters,
    this.semester,
    this.initialValue,
  });

  final String title;
  final String actionLabel;
  final List<String>? semesters;
  final String? semester;
  final AutoLoadCDCResult? initialValue;

  @override
  Widget build(BuildContext context) => AutoLoadCDCSelector(
    dialogTitle: title,
    actionLabel: actionLabel,
    semesters: semesters,
    semester: semester,
    initialValue: initialValue,
    onCancel: () => Navigator.pop(context),
    onSelected: (result) => Navigator.pop(context, result),
  );
}
