import 'dart:async';
import 'package:flutter/material.dart';
import '../models/course.dart';
import '../utils/design_constants.dart';
import '../models/timetable_constraints.dart';
import '../models/timetable.dart' as timetable;
import '../services/data/course_data_service.dart';
import '../services/data/auth_service.dart';
import '../services/data/campus_service.dart';
import '../services/data/user_settings_service.dart';
import '../services/core/sample_timetable_service.dart';
import '../services/ui/toast_service.dart';
import '../widgets/timetable_generator_widget.dart';
import '../widgets/generator/semester_review.dart';
import '../widgets/error_dialog.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/app_button.dart';
import '../widgets/common/empty_state_widget.dart';
import '../utils/page_info_helper.dart';
import '../widgets/common/tabulr_mark.dart';
import '../widgets/timetable/course_palette.dart';

/// How the editor should consume a chosen generated timetable.
enum GeneratorApplyMode { applyToCurrent, saveAsNew }

/// The generator's return value: the picked sections plus whether they replace
/// the current timetable or become a brand-new one (keeping the current intact).
class GeneratorSelection {
  final List<timetable.SelectedSection> sections;
  final GeneratorApplyMode mode;
  final String suggestedName;

  /// What the run counted in, so the receiving timetable is put on the same
  /// basis.
  final CreditBasis creditBasis;

  GeneratorSelection({
    required this.sections,
    required this.mode,
    required this.suggestedName,
    this.creditBasis = CreditBasis.units,
  });
}

class GeneratorScreen extends StatefulWidget {
  const GeneratorScreen({
    super.key,
    this.currentCourses = const {},
    this.semester,
    this.creditBasis = CreditBasis.units,
  });

  /// What the open timetable holds and counts in, offered as a starting point.
  final SemesterDraft? semester;
  final Set<String> currentCourses;
  final CreditBasis creditBasis;

  @override
  State<GeneratorScreen> createState() => _GeneratorScreenState();
}

class _GeneratorScreenState extends State<GeneratorScreen> {
  final CourseDataService _courseDataService = CourseDataService();
  List<Course> _availableCourses = [];
  bool _isLoading = true;
  SemesterChoice? _choice;
  StreamSubscription<Campus>? _campusSubscription;

  // Bumped per load; a stale campus-change reload that finishes late compares
  // unequal and drops its result instead of overwriting fresher data.
  int _loadSeq = 0;

  @override
  void initState() {
    super.initState();
    _loadCourses();

    final startingCampus = CampusService.currentCampus;
    _campusSubscription = CampusService.campusChangeStream.listen((campus) {
      if (!mounted) return;
      if (widget.semester != null) {
        if (campus == startingCampus) return;
        final generator = ModalRoute.of(context);
        if (generator != null && generator.isActive) {
          Navigator.of(context).popUntil((route) => route == generator);
          Navigator.pop(context);
        }
        return;
      }
      _loadCourses();
    });
  }

  @override
  void dispose() {
    _campusSubscription?.cancel();
    super.dispose();
  }

  Future<void> _loadCourses() async {
    final seq = ++_loadSeq;
    try {
      setState(() {
        _isLoading = true;
      });

      // Load courses directly for current campus without affecting campus selection
      final courses = await _courseDataService.fetchCourses();

      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _availableCourses = courses;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _isLoading = false;
      });
      _showErrorDialog('Error loading courses: $e');
    }
  }

  void _showErrorDialog(String message) {
    ErrorDialog.show(context, message);
  }

  int _savedHere = 0;

  /// What the week is like ("Afternoons free"), without the section codes an
  /// option can also be described by. Those are on its card.
  String _nameFromOption(String id) {
    final like = id.split(', ').where((part) => !RegExp(r'^[A-Z]+ [A-Z]\d').hasMatch(part));
    final name = like.isEmpty ? 'Generated week' : like.join(', ');
    return _savedHere == 0 ? name : '$name ${_savedHere + 1}';
  }

  void _onTimetableSelected(GeneratedTimetable generated) {
    // Convert SelectedSection from timetable_constraints to timetable models
    final timetableSections = CoursePalette.coloured(
      context,
      generated.sections.map((s) => timetable.SelectedSection(
        courseCode: s.courseCode,
        sectionId: s.sectionId,
        section: s.section,
      )),
    );

    final semester = widget.semester;
    final suggestedName = semester == null ? _nameFromOption(generated.id) :
        'Semester ${semester.number} · ${_nameFromOption(generated.id)}';

    void finish(GeneratorApplyMode mode) {
      Navigator.pop(context); // dismiss dialog
      if (mode == GeneratorApplyMode.saveAsNew) {
        // Persist it as its own timetable and stay on the generator so the user
        // can keep saving more options. Only "apply to current" leaves.
        _saveAsNewTimetable(
            timetableSections, suggestedName, generated.creditBasis);
      } else {
        Navigator.pop(
          context,
          GeneratorSelection(
            sections: timetableSections,
            mode: mode,
            suggestedName: suggestedName,
            creditBasis: generated.creditBasis,
          ),
        );
      }
    }

    // A guest's page only ever opens the newest timetable, so saving a new one
    // would put the current one out of reach.
    final guest = AuthService().isGuest;
    AppDialog.adaptive(
      context: context,
      title: 'Use this timetable?',
      subtitle:
          semester != null ? (guest
              ? 'Copy the sections to keep this option. Sign in to save multiple timetables.'
              : 'Save as a new timetable. Your existing weeks and semester plan stay unchanged.') :
          guest
              ? 'It replaces the one you are editing. Guests have one timetable '
                  'at a time; sign in to keep more.'
              : 'Replace the one you are editing, or save this as a new one',
      icon: Icons.check_circle_outline_rounded,
      content: Wrap(
        spacing: 8,
        runSpacing: 8,
        children: [
          for (final s in timetableSections)
            Chip(label: Text('${s.courseCode}  ${s.sectionId}')),
        ],
      ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.pop(context),
        ),
        if (!guest)
          AppButton(
            label: 'Save as new',
            variant: AppButtonVariant.secondary,
            onTap: () => finish(GeneratorApplyMode.saveAsNew),
          ),
        if (semester != null && guest)
          AppButton(label: 'Copy sections', onTap: () {
            Navigator.pop(context);
            ToastService.copy(timetableSections.map((s) => '${s.courseCode} ${s.sectionId}').join('\n'),
                'Copied generated sections');
          }),
        if (semester == null) AppButton(
          label: 'Replace current',
          onTap: () => finish(GeneratorApplyMode.applyToCurrent),
        ),
      ],
    );
  }

  Future<void> _saveAsNewTimetable(
    List<timetable.SelectedSection> sections,
    String suggestedName,
    CreditBasis basis,
  ) async {
    try {
      final tt = await SampleTimetableService.saveAsNew(sections, suggestedName,
          basis: basis);
      if (!mounted) return;
      _savedHere++;
      ToastService.showSuccess('Saved “${tt.name}” in My timetables');
    } catch (e) {
      if (mounted) ErrorDialog.show(context, 'Error saving new timetable: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      appBar: AppDesign.appBar(
        context,
        titleWidget: AppDesign.iconTitle(
          context,
          icon: Icons.auto_awesome_mosaic,
          title: 'Timetable Generator',
          subtitle: 'Automatic Scheduling',
        ),
        leading: IconButton(
          icon: Icon(Icons.arrow_back, color: Theme.of(context).colorScheme.onSurface),
          onPressed: () => Navigator.pop(context),
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
        ),
        actions: [PageInfoHelper.infoButton(context, PageInfoHelper.generator)],
      ),
      body: _isLoading
          ? Center(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const TileLoader(),
                  const SizedBox(height: 16),
                  Text(
                    'Loading courses…',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.7),
                      fontSize: 14,
                    ),
                  ),
                ],
              ),
            )
              : widget.semester != null && _choice == null && _availableCourses.isNotEmpty
                  ? SemesterReview(draft: widget.semester!, catalogue: _availableCourses,
                      campus: CampusService.currentCampusDisplayName,
                      start: (choice) => setState(() => _choice = choice))
              : _availableCourses.isEmpty
                  ? EmptyStateWidget(
                      icon: Icons.school_outlined,
                      title: 'No courses available',
                      subtitle: 'Please ensure course data is loaded for this campus.',
                      actionLabel: 'Retry',
                      actionIcon: Icons.refresh_rounded,
                      onAction: _loadCourses,
                    )
                  : Container(
                  padding: const EdgeInsets.all(16),
                  child: TimetableGeneratorWidget(
                    availableCourses: _availableCourses,
                    currentCourses: widget.currentCourses,
                    creditBasis: _choice?.basis ?? widget.creditBasis,
                    mandatory: _choice?.codes ?? const {},
                    shortlist: UserSettingsService().electiveShortlist,
                    askFirst: true,
                    onTimetableSelected: _onTimetableSelected,
                  ),
                ),
    );
  }
}