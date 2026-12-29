import 'package:flutter/material.dart';
import '../constants/app_constants.dart';
import '../models/course.dart';
import '../models/timetable.dart' as tt;
import '../models/timetable_selection_link.dart';
import '../services/core/sample_timetable_service.dart';
import '../services/core/timetable_ranker.dart';
import '../services/core/timetable_service.dart';
import '../services/data/auth_service.dart';
import '../services/data/campus_service.dart';
import '../services/data/config_service.dart';
import '../services/data/course_data_service.dart';
import '../services/ui/secure_logger.dart';
import '../services/ui/toast_service.dart';
import '../utils/branch_constants.dart' as branch_constants;
import '../utils/design_constants.dart';
import '../widgets/auto_load_cdc_dialog.dart';
import '../widgets/common/app_button.dart';
import '../widgets/common/app_dialog.dart';
import '../widgets/common/carousel_pager.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/error_dialog.dart';
import '../widgets/sample_timetable_card.dart';
import '../utils/page_info_helper.dart';

/// Ready-made timetables for a branch's core courses in one semester.
class SampleTimetablesScreen extends StatefulWidget {
  const SampleTimetablesScreen({
    super.key,
    this.selectionLink,
    this.courseLoader,
    this.initialPick,
    this.sampleBuilder,
  });

  /// Non-null when opened from inside the editor, in which case a sample can be
  /// added straight to the timetable being edited.
  final TimetableSelectionLink? selectionLink;

  /// Lets previews render the setup state without starting remote data access.
  final Future<List<Course>> Function()? courseLoader;

  final AutoLoadCDCResult? initialPick;
  final Future<SampleTimetables> Function(
    AutoLoadCDCResult pick,
    List<Course> courses,
  )?
  sampleBuilder;

  @override
  State<SampleTimetablesScreen> createState() => _SampleTimetablesScreenState();
}

class _SampleTimetablesScreenState extends State<SampleTimetablesScreen> {
  List<Course> _courses = [];
  List<String> _semesters = SemesterConstants.yearsOneToFour;
  SampleTimetables? _result;
  AutoLoadCDCResult? _picked;

  bool _loading = true;
  bool _loadFailed = false;
  bool _generating = false;

  /// The generator's own refusal, when it threw one — an exam clash names the
  /// two courses and the slot they share, which is the whole answer.
  String? _error;

  final _pageController = PageController(viewportFraction: 0.92);
  int _page = 0;

  @override
  void initState() {
    super.initState();
    _picked = widget.initialPick;
    _load();
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loadFailed) {
      setState(() {
        _loading = true;
        _loadFailed = false;
      });
    }
    try {
      final courses =
          await (widget.courseLoader?.call() ??
              CourseDataService().fetchCourses());
      final semesters = await SampleTimetableService.semestersFor(courses);
      if (!mounted) return;
      setState(() {
        _courses = courses;
        _semesters = semesters;
        _loading = false;
      });
      final initial = _picked;
      if (initial != null) await _generate(initial);
    } catch (e) {
      if (!mounted) return;
      SecureLogger.error('UI', 'Error loading courses for samples', e);
      setState(() {
        _loading = false;
        _loadFailed = true;
      });
    }
  }

  Future<void> _changePick() async {
    final result = await AppDialog.open<AutoLoadCDCResult>(
      context: context,
      builder: (_) => AutoLoadCDCDialog(
        title: 'Pick a sample',
        semesters: _semesters,
        initialValue: _picked,
      ),
    );
    if (result == null || !mounted) return;
    setState(() => _picked = result);
    await _generate(result);
  }

  Future<void> _selectInitial(AutoLoadCDCResult result) async {
    setState(() => _picked = result);
    await _generate(result);
  }

  /// A newer pick supersedes an older one still generating: landing last,
  /// the old result showed under the new pick's name and saved as it.
  int _generateSeq = 0;

  Future<void> _generate(AutoLoadCDCResult pick) async {
    final seq = ++_generateSeq;
    setState(() {
      _generating = true;
      _result = null;
      _error = null;
      _page = 0;
    });
    try {
      final customBuilder = widget.sampleBuilder;
      final result =
          customBuilder != null
              ? await customBuilder(pick, _courses)
              : await SampleTimetableService.build(
                primaryBranch: pick.primaryBranch,
                secondaryBranch: pick.secondaryBranch,
                semester: pick.semester,
                availableCourses: _courses,
                chosen: pick.chosen,
                batch: pick.batch,
              );
      if (!mounted || seq != _generateSeq) return;
      setState(() {
        _result = result;
        _generating = false;
      });
      if (_pageController.hasClients) _pageController.jumpToPage(0);
    } catch (e) {
      if (!mounted || seq != _generateSeq) return;
      setState(() {
        _generating = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  List<tt.SelectedSection> _sectionsOf(RankedTimetable ranked) => [
    for (final s in ranked.timetable.sections)
      tt.SelectedSection(
        courseCode: s.courseCode,
        sectionId: s.sectionId,
        section: s.section,
      ),
  ];

  String _nameFor(RankedTimetable ranked) {
    final pick = _picked;
    return pick == null
        ? 'Sample timetable'
        : 'Sample ${pick.semester} · ${pick.primaryBranch}';
  }

  void _offerActions(RankedTimetable ranked) {
    final sections = _sectionsOf(ranked);
    final link = widget.selectionLink;
    // See GeneratorScreen: a guest would lose the timetable they have.
    final guest = AuthService().isGuest;

    AppDialog.adaptive(
      context: context,
      title: 'Use this sample',
      subtitle:
          guest
              ? 'Guests have one timetable at a time. Sign in to keep more.'
              : null,
      icon: Icons.calendar_view_week,
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final s in sections) Text('${s.courseCode}  ·  ${s.sectionId}'),
        ],
      ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.pop(context),
        ),
        if (link == null)
          AppButton(
            label: 'Overwrite…',
            variant: AppButtonVariant.secondary,
            onTap: () {
              Navigator.pop(context);
              _overwrite(sections);
            },
          ),
        if (!guest)
          AppButton(
            label: 'Save as new',
            variant:
                link == null
                    ? AppButtonVariant.primary
                    : AppButtonVariant.secondary,
            onTap: () {
              Navigator.pop(context);
              _saveAsNew(sections, _nameFor(ranked));
            },
          ),
        if (link != null)
          AppButton(
            label: 'Add to this timetable',
            onTap: () {
              Navigator.pop(context);
              _addToOpenTimetable(link, sections);
            },
          ),
      ],
    );
  }

  /// Adds one section at a time through the editor, so clashes are refused and
  /// explained.
  void _addToOpenTimetable(
    TimetableSelectionLink link,
    List<tt.SelectedSection> sections,
  ) {
    final already = {
      for (final s in link.selectedSections) '${s.courseCode}|${s.sectionId}',
    };
    var added = 0;
    for (final section in sections) {
      if (already.contains('${section.courseCode}|${section.sectionId}')) {
        continue;
      }
      link.onSectionToggle(section.courseCode, section.sectionId, false);
      added++;
    }
    if (added == 0) {
      ToastService.showInfo('Every section of this sample is already on it');
    }
  }

  Future<void> _saveAsNew(
    List<tt.SelectedSection> sections,
    String name,
  ) async {
    try {
      await SampleTimetableService.saveAsNew(
        sections,
        name,
        basis: _result?.basis ?? CreditBasis.units,
      );
      if (!mounted) return;
      ToastService.showSuccess('Saved as "$name"');
    } catch (e) {
      if (mounted) ErrorDialog.show(context, 'Could not save: $e');
    }
  }

  Future<void> _overwrite(List<tt.SelectedSection> sections) async {
    final List<tt.Timetable> timetables;
    try {
      // The sample is built from this campus's current courses.
      timetables = [
        for (final t in await TimetableService().getAllTimetables())
          if (t.campus == CampusService.currentCampus &&
              !ConfigService().isPastTerm(t.term))
            t,
      ];
    } catch (_) {
      ToastService.showError("Couldn't load your timetables. Try again.");
      return;
    }
    if (!mounted) return;
    if (timetables.isEmpty) {
      ToastService.showInfo(
        'You have no timetables for this campus and semester to overwrite',
      );
      return;
    }

    final target = await AppDialog.adaptive<tt.Timetable>(
      context: context,
      title: 'Overwrite which timetable?',
      icon: Icons.swap_horiz_rounded,
      content: Column(
        children: [
          for (final t in timetables)
            AppDialogOption(
              icon: Icons.view_week_outlined,
              title: t.name,
              subtitle: '${t.selectedSections.length} sections',
              onTap: () => Navigator.pop(context, t),
            ),
        ],
      ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.pop(context),
        ),
      ],
    );
    if (target == null || !mounted) return;

    // Destructive and not undoable from here — the sections it drops are gone
    // once saved, so it is asked for plainly rather than assumed.
    final confirmed = await AppDialog.confirm(
      context: context,
      title: 'Replace "${target.name}"?',
      message:
          'Its ${target.selectedSections.length} section'
          '${target.selectedSections.length == 1 ? '' : 's'} will be replaced '
          'by this sample.',
      confirmLabel: 'Replace',
      isDangerous: true,
    );
    if (!confirmed) return;

    try {
      await SampleTimetableService.overwrite(
        target,
        sections,
        _courses,
        basis: _result?.basis ?? CreditBasis.units,
      );
      if (!mounted) return;
      ToastService.showSuccess('Replaced "${target.name}"');
    } catch (e) {
      if (mounted) ErrorDialog.show(context, 'Could not overwrite: $e');
    }
  }

  @override
  Widget build(BuildContext context) {
    final pick = _picked;
    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        titleWidget: AppDesign.iconTitle(
          context,
          icon: Icons.calendar_view_week_outlined,
          title: 'Sample Timetables',
          subtitle: 'Ready-made weeks of your compulsory courses',
        ),
        actions: [
          PageInfoHelper.infoButton(context, PageInfoHelper.sampleTimetables),
        ],
      ),
      body:
          _loading
              ? Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 820),
                  child: const TimetableListSkeleton(count: 3),
                ),
              )
              : _loadFailed
              ? EmptyStateWidget(
                icon: Icons.cloud_off_outlined,
                title: "Couldn't load the courses",
                subtitle: 'Check your connection and try again.',
                actionLabel: 'Try again',
                actionIcon: Icons.refresh,
                onAction: _load,
              )
              : pick == null
              ? _setup()
              : Column(
                children: [_pickHeader(pick), Expanded(child: _results())],
              ),
    );
  }

  Widget _pickHeader(AutoLoadCDCResult pick) {
    final scheme = Theme.of(context).colorScheme;
    final name = branch_constants.branchLabel(pick.primaryBranch);
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(
        AppDesign.spacingMd,
        AppDesign.spacingSm,
        AppDesign.spacingMd,
        AppDesign.spacingXs,
      ),
      padding: const EdgeInsets.fromLTRB(AppDesign.spacingMd, 10, 10, 10),
      decoration: BoxDecoration(
        color: AppDesign.cardColor(context),
        borderRadius: AppDesign.cardBorderRadius(context),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(name, style: const TextStyle(fontWeight: FontWeight.w600)),
                  Text(
                    'Semester ${pick.semester}',
                    style: TextStyle(
                      fontSize: 12,
                      color: scheme.onSurface.withValues(
                        alpha: AppDesign.opacityMedium,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: _generating ? null : _changePick,
              icon: const Icon(Icons.edit, size: 16),
              label: const Text('Change'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _setup() {
    final scheme = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      padding: const EdgeInsets.all(AppDesign.spacingLg),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 820),
          child: Container(
            padding: const EdgeInsets.all(AppDesign.spacingLg),
            decoration: BoxDecoration(
              color: AppDesign.cardColor(context),
              borderRadius: AppDesign.cardBorderRadius(context),
            ),
            child: Material(
              type: MaterialType.transparency,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: scheme.primary,
                          borderRadius: AppDesign.innerBorderRadius(context),
                        ),
                        child: Icon(
                          Icons.calendar_view_week_rounded,
                          color: scheme.onPrimary,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Start with your compulsory courses',
                              style: Theme.of(context).textTheme.headlineSmall
                                  ?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'Choose your branch and semester to see timetables with your compulsory courses and no clashes.',
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 28),
                  AutoLoadCDCSelector(
                    semesters: _semesters,
                    actionLabel: 'Generate samples',
                    onSelected: _selectInitial,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _results() {
    if (_generating) {
      return const GenericListSkeleton(count: 4);
    }

    // The generator threw: an exam clash, or a course missing from the
    // catalog. Its own sentence names the courses, so it is shown as written.
    final error = _error;
    if (error != null) {
      return _explain(Icons.error_outline, error, isError: true);
    }

    final result = _result;
    if (result == null) {
      return const SizedBox.shrink();
    }

    // Three different answers, which used to be one empty list.
    if (!result.hasPackage) {
      final pick = _picked!;
      return _explain(
        Icons.inbox_outlined,
        result.leftOut.isNotEmpty
            ? 'The core courses for this semester have no class times listed: '
                '${result.leftOut.join(', ')}.'
            : 'No core courses are published for '
                '${branch_constants.branchLabel(pick.primaryBranch)} in '
                '${pick.semester} on this campus, so there is nothing to build '
                'a sample from.',
      );
    }
    if (result.samples.isEmpty) {
      final blocking = result.blocking;
      return _explain(
        Icons.warning_amber,
        blocking == null
            ? 'The ${result.codes.length} core courses for this semester cannot '
                'all fit in one week: no clash-free arrangement of their '
                'sections exists.\n\n${result.codes.join(', ')}'
            : '${blocking.$1} and ${blocking.$2} clash in every combination of '
                'their sections, so no timetable can hold both.\n\nThis is the '
                'published package, not a limit of the generator, so it is worth '
                'raising with your department.',
        isError: true,
      );
    }

    final samples = result.samples;
    return Column(
      children: [
        if (result.leftOut.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
            child: Text(
              'Not included: ${result.leftOut.join(', ')}. No class times are listed for ${result.leftOut.length == 1 ? 'it' : 'them'}.',
              textAlign: TextAlign.center,
            ),
          ),
        Expanded(
          child: PageView.builder(
            controller: _pageController,
            onPageChanged: (i) => setState(() => _page = i),
            itemCount: samples.length,
            itemBuilder: (context, i) => _sampleCard(samples[i]),
          ),
        ),
        _pager(samples.length),
      ],
    );
  }

  Widget _sampleCard(RankedTimetable ranked) => SampleTimetableCard(
    generated: ranked.timetable,
    slots: TimetableService().generateTimetableSlots(
      _sectionsOf(ranked),
      _courses,
      campus: CampusService.currentCampus,
    ),
    onUse: () => _offerActions(ranked),
  );

  /// Swipe position. The cards scroll horizontally, so there is nothing on
  /// screen to say how many there are or where you are in them.
  Widget _pager(int count) =>
      CarouselPager(page: _page, count: count, onGoTo: _goTo);

  void _goTo(int page) => _pageController.animateToPage(
    page,
    duration: const Duration(milliseconds: 250),
    curve: Curves.easeOut,
  );

  Widget _explain(IconData icon, String message, {bool isError = false}) {
    final scheme = Theme.of(context).colorScheme;
    final color =
        isError
            ? scheme.error
            : scheme.onSurface.withValues(alpha: AppDesign.opacityMedium);
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 48, color: color),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            AppButton(
              label: 'Pick another semester',
              variant: AppButtonVariant.secondary,
              onTap: _changePick,
            ),
          ],
        ),
      ),
    );
  }
}
