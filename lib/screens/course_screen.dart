import '../widgets/common/hover_nudge.dart';
import '../widgets/common/section_actions.dart';
import '../utils/page_info_helper.dart';
import '../services/ui/toast_service.dart';
import '../widgets/command_palette.dart';
import 'package:flutter/material.dart';

import '../widgets/week_print.dart';
import '../models/timetable.dart';
import '../constants/app_constants.dart';
import '../models/academic_record.dart';
import '../models/course.dart';
import '../models/course_history.dart';
import '../models/elective_pool.dart';
import '../models/prerequisite.dart';
import '../repositories/prerequisites_repository.dart';
import '../services/data/academic_record_service.dart';
import '../services/data/branch_structure_service.dart';
import '../services/data/campus_service.dart';
import '../services/data/course_data_service.dart';
import '../services/data/course_history_service.dart';
import '../services/data/courses_master_service.dart';
import '../services/data/profile_service.dart';
import '../services/ui/secure_logger.dart';
import '../utils/area_accent.dart';
import '../utils/branch_constants.dart';
import '../utils/course_code.dart';
import '../utils/course_utils.dart';
import '../utils/datetime_utils.dart';
import '../utils/design_constants.dart';
import '../utils/name_utils.dart';
import '../utils/app_routes.dart';
import '../utils/page_transitions.dart';
import '../widgets/app_destinations.dart';
import '../widgets/common/accent_panel.dart';
import '../widgets/common/app_button.dart';
import '../widgets/common/app_tab_bar.dart';
import '../widgets/common/course_record_badge.dart';
import '../widgets/common/tabulr_surface.dart';
import '../widgets/course_requirements.dart';
import '../widgets/common/app_tappable.dart';
import '../widgets/details_panel.dart';
import 'acad_drives_screen.dart';
import 'person_screen.dart';

/// Everything Tabulr knows about one course, whichever screen it was tapped on.
class CourseScreen extends StatefulWidget {
  const CourseScreen({
    super.key,
    required this.code,
    this.showRequirements = false,
    this.accent,
    this.onClose,
    this.onBack,
    this.onOpenCourse,
    this.onOpenPerson,
  });

  final String code;
  final bool showRequirements;

  /// Its colour on the week it was opened from.
  final Color? accent;

  /// Set when shown as a panel beside a list, which then has no page of its
  /// own to go back from.
  final VoidCallback? onClose;
  final VoidCallback? onBack;
  final ValueChanged<String>? onOpenCourse;
  final ValueChanged<String>? onOpenPerson;

  static Future<void> open(
    BuildContext context,
    String code, {
    Color? accent,
  }) => Navigator.of(context).push(route(code, accent: accent));

  static Route<void> route(
    String code, {
    Color? accent,
    bool showRequirements = false,
  }) => FadeSlidePageRoute<void>(
    page: CourseScreen(
      code: code,
      accent: accent,
      showRequirements: showRequirements,
    ),
    settings: RouteSettings(name: AppRoutes.coursePath(code)),
  );

  /// Stand-ins for Firestore in tests.
  @visibleForTesting
  static List<Course>? offeredForTest;
  @visibleForTesting
  static List<CoursePrerequisites>? prerequisitesForTest;
  @visibleForTesting
  static bool? signedInForTest;

  @override
  State<CourseScreen> createState() => _CourseScreenState();
}

enum _Part { offered, history, requirements }

class _CourseScreenState extends State<CourseScreen> {
  static const _sectionsShown = 4;
  static const _peopleShown = 5;

  late final String _key = normalizeCourseCode(widget.code);
  late final bool _signedIn = CourseScreen.signedInForTest ?? isSignedIn();

  /// Parts load on their own, so one that fails or is slow holds up nothing.
  final Set<_Part> _loading = {};
  final Set<_Part> _failed = {};

  CourseMasterEntry? _entry;
  Course? _offered;
  CourseHistory _history = CourseHistory.empty;
  Map<String, CoursePrerequisites> _prerequisites = const {};
  AcademicRecord _record = AcademicRecord.empty;
  String? _pool;
  final _expandedSections = <SectionType>{};
  bool _allPeople = false;
  late int _tab = widget.showRequirements ? 1 : 0;

  Color get _accent => widget.accent ?? AreaAccent.of(context);

  bool _matches(String code) => normalizeCourseCode(code) == _key;

  @override
  void initState() {
    super.initState();
    CommandPaletteActions.openedCourse(widget.code);
    _load(_Part.offered);
    // Guests can only read the timetable.
    if (!_signedIn) return;
    _load(_Part.history);
    _load(_Part.requirements);
    _loadExtras();
  }

  Future<void> _load(_Part part) async {
    setState(() {
      _loading.add(part);
      _failed.remove(part);
    });
    var ok = true;
    try {
      switch (part) {
        case _Part.offered:
          final courses =
              CourseScreen.offeredForTest ??
              await CourseDataService().fetchCourses();
          final found = courses.where((c) => _matches(c.courseCode)).firstOrNull;
          // Without sections it isn't running, unless it's a project.
          _offered =
              found == null || CourseUtils.filterOutSectionless([found]).isEmpty
                  ? null
                  : found;
        case _Part.history:
          final service = CourseHistoryService();
          await service.load();
          _history = service.history;
          ok = service.error == null;
        case _Part.requirements:
          final all =
              CourseScreen.prerequisitesForTest ??
              await PrerequisitesRepository().getAllCourses(limit: 1 << 30);
          _prerequisites = {
            for (final c in all) normalizeCourseCode(c.courseCode): c,
          };
      }
    } catch (e) {
      ok = false;
      SecureLogger.warning('COURSE_PAGE', 'Failed to load ${part.name}', {
        'course': widget.code,
        'error': e.toString(),
      });
    }
    if (!mounted) return;
    setState(() {
      _loading.remove(part);
      if (!ok) _failed.add(part);
    });
  }

  /// Name, units, your grade and which kind of course it is for your branch.
  /// Each is simply left out if it can't be read.
  Future<void> _loadExtras() async {
    Future<void> quietly(Future<void> Function() read) async {
      try {
        await read();
        if (mounted) setState(() {});
      } catch (e) {
        SecureLogger.warning('COURSE_PAGE', 'Optional detail missing', {
          'course': widget.code,
          'error': e.toString(),
        });
      }
    }

    await Future.wait([
      quietly(() async {
        final master = CoursesMasterService();
        await master.loadForCampus();
        _entry =
            master.get(widget.code) ??
            master.allCourses.where((c) => _matches(c.courseCode)).firstOrNull;
      }),
      quietly(() async => _record = await AcademicRecordService().load()),
      quietly(() async {
        final branch = (await ProfileService().load()).primaryBranch;
        if (!branchCodeToName.containsKey(branch)) return;
        final pools = await BranchStructureService()
            .electivePoolsFor([branch!])
            .timeout(AppDurations.shortNetworkTimeout);
        _pool = _poolName(pools);
      }),
    ]);
  }

  String? _poolName(ElectivePools pools) {
    if (pools.isEmpty) return null;
    if (pools.cdcs.any(_matches)) return 'Compulsory for you';
    if (pools.dels.any(_matches)) return 'Discipline elective';
    if (pools.huels.any(_matches)) return 'Humanities elective';
    return 'Open elective';
  }

  String get _title {
    final title = _entry?.title ?? _offered?.courseTitle ?? '';
    return title == widget.code ? '' : title;
  }

  String? get _credits {
    final entry = _entry;
    final (amount, inHours) =
        entry != null
            ? (entry.effectiveCredits, entry.isInCreditHours)
            : _offered == null
            ? (0.0, false)
            : (
              _offered!.variants.first.isInHours
                  ? _offered!.variants.first.creditHours
                  : _offered!.variants.first.credits,
              _offered!.variants.first.isInHours,
            );
    if (amount <= 0) return null;
    final n = wholeOrDecimal(amount);
    final unit = inHours ? 'credit hour' : 'unit';
    return '$n $unit${amount == 1 ? '' : 's'}';
  }

  @override
  Widget build(BuildContext context) => DetailsPanel.frame(
    context,
    title: widget.code,
    accent: widget.accent,
    info: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Copy course code',
          icon: const Icon(Icons.copy_outlined, size: 18),
          onPressed: () => ToastService.copy(widget.code, 'Course code copied'),
        ),
        PageInfoHelper.infoButton(context, PageInfoHelper.course),
      ],
    ),
        onClose: widget.onClose,
    onBack: widget.onBack,
    body: _body(context),
  );

  Widget _body(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final wide = box.maxWidth >= 900;
      final now = _thisSemester(context);
      const gap = SizedBox(height: 16, width: 16);
      return SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1100),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _header(context),
                gap,
                ..._keyFacts(context),
                if (!_signedIn) ...[
                  now,
                  gap,
                  Text(
                    'Sign in with Google to see prerequisites, '
                    'past semesters and papers.',
                    style: _quiet(context),
                  ),
                ] else if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 6, child: now),
                      gap,
                      Expanded(
                        flex: 5,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            if (widget.showRequirements)
                              Focus(
                                autofocus: true,
                                child: Semantics(
                                  header: true,
                                  label: 'Prerequisites for ${widget.code}',
                                  child: _requirements(context),
                                ),
                              )
                            else
                              _requirements(context),
                            gap,
                            _pastSemesters(context),
                          ],
                        ),
                      ),
                    ],
                  )
                else ...[
                  DefaultTabController(
                    length: 3,
                    initialIndex: _tab,
                    child: AppTabBar(
            fitLabels: true,
                      padding: const EdgeInsets.only(bottom: 12),
                      onTap: (i) => setState(() => _tab = i),
                      tabs: const [
                        Tab(text: 'Classes'),
                        Tab(text: 'Prerequisites'),
                        Tab(text: 'Who teaches it'),
                      ],
                    ),
                  ),
                  switch (_tab) {
                    0 => now,
                    1 => _requirements(context),
                    _ => _pastSemesters(context),
                  },
                ],
              ],
            ),
          ),
        ),
      );
    },
  );

  TextStyle? _quiet(BuildContext context) => Theme.of(context)
      .textTheme
      .bodyMedium
      ?.copyWith(color: Theme.of(context).colorScheme.onSurfaceVariant);

  Widget _header(BuildContext context) {
    final theme = Theme.of(context);
    final running =
        _loading.contains(_Part.offered) || _failed.contains(_Part.offered)
        ? null
        : _offered != null;
    final papers = AppButton(
      label: 'Past papers & notes',
      icon: Icons.folder_open_rounded,
      onTap: () => Navigator.of(context).push(
        FadeSlidePageRoute<void>(
          page: AcadDrivesScreen(initialCourse: widget.code),
        ),
      ),
    );
    final details = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _title.isEmpty ? widget.code : _title,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (_credits case final credits?) _tag(context, credits),
            if (_pool case final pool?) _tag(context, pool),
            if (running != null)
              _tag(
                context,
                running ? 'Running this semester' : 'Not running now',
                color: running ? AppDesign.success(context) : null,
              ),
            CourseRecordBadge(record: _record, courseCode: widget.code),
          ],
        ),
      ],
    );
    return AccentPanel(
      accent: widget.accent,
      child: LayoutBuilder(
        builder: (context, box) {
          if (!_signedIn) return details;
          if (box.maxWidth >= MediaQuery.textScalerOf(context).scale(680)) {
            return Row(
              spacing: 16,
              children: [
                Expanded(child: details),
                papers,
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 16,
            children: [details, papers],
          );
        },
      ),
    );
  }

  Widget _tag(BuildContext context, String text, {Color? color}) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: AppDesign.chipBorderRadius(context),
        border: Border.all(color: color ?? scheme.outlineVariant),
      ),
      child: Text(
        text,
        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w600,
          color: color ?? scheme.onSurface,
        ),
      ),
    );
  }

  /// Who runs it and when its exams are, the first things people look for.
  List<Widget> _keyFacts(BuildContext context) {
    final course = _offered;
    if (course == null) return const [];
    final inCharge = CourseUtils.getInstructorInCharge(course);
    final facts = [
      if (inCharge.isNotEmpty)
        _keyFact(
          context,
          Icons.person_outline_rounded,
          'In charge',
          titleCaseName(inCharge),
          onTap: _signedIn ? () => _openPerson(inCharge) : null,
        ),
      for (final (label, exam) in [
        ('Midsem', course.midSemExam),
        ('Compre', course.endSemExam),
      ])
        if (exam != null)
          _keyFact(context, Icons.edit_note_rounded, label, _exam(exam)),
    ];
    if (facts.isEmpty) return const [];
    return [
      LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth < 640) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: facts,
            );
          }
          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [for (final f in facts) Expanded(child: f)],
            ),
          );
        },
      ),
      const SizedBox(height: 16),
    ];
  }

  Widget _keyFact(
    BuildContext context,
    IconData icon,
    String label,
    String value, {
    VoidCallback? onTap,
  }) => TabulrSurface(
    onTap: onTap,
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: Row(
      children: [
        Icon(icon, size: 22, color: _accent),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: _quiet(context)),
              Text(
                // An exam time may break after its dash, never inside "PM".
                value.replaceFirst('M-', 'M-\u200B'),
                style: Theme.of(
                  context,
                ).textTheme.bodyLarge?.copyWith(fontWeight: FontWeight.w600),
              ),
            ],
          ),
        ),
        CopyFactButton(label, value),
        if (onTap != null)
          HoverNudge(child: Icon(
            Icons.chevron_right_rounded,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          )),
      ],
    ),
  );

  void _openPerson(String name) {
    final open = widget.onOpenPerson;
    open == null ? PersonScreen.open(context, name) : open(name);
  }

  /// A titled card that can also say it is loading or offer a retry.
  Widget _card(
    BuildContext context,
    _Part part,
    String? title,
    List<Widget> Function() children,
  ) {
    return TabulrSurface(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            for (final child in [
            if (title != null) ...[
              SizedBox(
                width: double.infinity,
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              const SizedBox(height: 12),
            ],
            if (_loading.contains(part))
              const LinearProgressIndicator()
            else if (_failed.contains(part)) ...[
              Text('This could not be loaded.', style: _quiet(context)),
              const SizedBox(height: 8),
              AppButton(
                label: 'Try again',
                variant: AppButtonVariant.secondary,
                compact: true,
                onTap: () => _load(part),
              ),
            ] else
              ...children(),
            ])
              // A row to press keeps its own insets, so it lights up in full.
              child is AppTappable
                  ? child
                  : Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    child: child,
                  ),
          ],
        ),
      ),
    );
  }

  Widget _thisSemester(BuildContext context) =>
      _card(context, _Part.offered, 'This semester', () {
        final course = _offered;
        if (course == null) {
          return [Text('Not running this semester.', style: _quiet(context))];
        }
        if (course.sections.isEmpty) {
          return [Text('Runs without fixed sections.', style: _quiet(context))];
        }
        final byType = <SectionType, List<Section>>{};
        for (final s in course.sections) {
          (byType[s.type] ??= []).add(s);
        }
        return [
          for (final (i, MapEntry(key: type, value: sections))
              in byType.entries.indexed) ...[
            if (i > 0) const SizedBox(height: 20),
            Text(
              '${_kind(type)}  ·  ${sections.length}',
              style: Theme.of(context).textTheme.titleSmall,
            ),
            const SizedBox(height: 4),
            for (final (j, section)
                in (_expandedSections.contains(type)
                        ? sections
                        : sections.take(_sectionsShown))
                    .indexed) ...[
              if (j > 0) const Divider(height: 1),
              _section(context, section),
            ],
            if (sections.length > _sectionsShown &&
                !_expandedSections.contains(type))
              _showAll(
                _moreSections(type, sections.length - _sectionsShown),
                () => _expandedSections.add(type),
              ),
          ],
        ];
      });

  static String _moreSections(SectionType type, int count) {
    final name = _kind(type).toLowerCase();
    return 'Show $count more ${count == 1 ? name.substring(0, name.length - 1) : name}';
  }

  static String _kind(SectionType type) => switch (type) {
    SectionType.L => 'Lectures',
    SectionType.P => 'Practicals',
    SectionType.T => 'Tutorials',
  };

  Widget _showAll(String label, VoidCallback change) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: SizedBox(
      width: double.infinity,
      child: AppButton(
        label: label,
        variant: AppButtonVariant.secondary,
        compact: true,
        onTap: () => setState(change),
      ),
    ),
  );

  Widget _section(BuildContext context, Section section) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            constraints: const BoxConstraints(minWidth: 44),
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: _accent.withValues(alpha: 0.14),
              borderRadius: AppDesign.innerBorderRadius(context),
            ),
            child: Text(
              section.sectionId,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  section.schedule.isEmpty
                      ? 'No class times'
                      : TimeSlotInfo.compactSchedule(
                        section.schedule,
                        longDays: true,
                      )
                          // Never leaves AM on a line of its own.
                          .replaceAll(RegExp(' (?=[AP]M)'), '\u00a0'),
                  style: theme.textTheme.bodyLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                SectionFacts(section, style: _quiet(context)),
              ],
            ),
          ),
          SectionPinButton(widget.code, section.sectionId),
          if (section.schedule.isNotEmpty && MediaQuery.sizeOf(context).width >= 480) ...[
            const SizedBox(width: 12),
            WeekPrint(
              sections: [
                SelectedSection(
                  courseCode: widget.code,
                  sectionId: section.sectionId,
                  section: section,
                ),
              ],
              tile: const Size(11, 6),
              semanticLabel: '',
            ),
          ],
        ],
      ),
    );
  }

  static String _exam(ExamSchedule exam) {
    final day = DayConstants.weekDays[exam.date.weekday - 1];
    final time = TimeSlotInfo.getTimeSlotName(
      exam.timeSlot,
      campus: CampusService.campusId,
    );
    return '$day ${formatDayMonth(exam.date)}, $time';
  }

  Widget _pastSemesters(BuildContext context) =>
      _card(context, _Part.history, 'Who teaches it', () {
        final timeline =
            _history.courses.where((c) => _matches(c.courseCode)).firstOrNull;
        if (timeline == null) {
          return [
            Text(
              _history.isEmpty
                  ? 'No past semesters are recorded for this campus yet.'
                  : 'Not offered in the ${_history.terms.length} semesters on '
                      'record.',
              style: _quiet(context),
            ),
          ];
        }
        final people = teachersOf(timeline.offerings);
        final shown = _allPeople ? people : people.take(_peopleShown);
        final ran = {for (final o in timeline.offerings) o.term};
        return [
          if (people.isEmpty)
            Text('No instructors are recorded.', style: _quiet(context)),
          for (final (i, p) in shown.indexed) ...[
            if (i > 0) const Divider(height: 1),
            _teacher(context, p),
          ],
          if (shown.length < people.length)
            _showAll('Show all ${people.length} people', () => _allPeople = true),
          const SizedBox(height: 20),
          Text(
            'Ran in ${ran.length} of ${_history.terms.length} semesters',
            style: Theme.of(context).textTheme.titleSmall,
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final term in _history.terms)
                _term(context, term, ran: ran.contains(term)),
            ],
          ),
        ];
      });

  Widget _teacher(BuildContext context, CourseTeacher p) {
    final theme = Theme.of(context);
    final name = titleCaseName(p.name);
    final n = p.terms.length;
    return AppTappable(
      borderRadius: AppDesign.innerBorderRadius(context),
      onTap: () => _openPerson(p.name),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Row(
          children: [
            InitialAvatar(name),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: theme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    [
                      if (n > 1) '$n semesters, last in' else 'Taught in',
                      Terms.label(p.terms.last),
                    ].join(' '),
                    style: _quiet(context),
                  ),
                  if (p.timesInCharge > 0)
                    Text(
                      p.timesInCharge == n
                          ? 'In charge ${n == 1 ? 'that semester' : 'every time'}'
                          : 'In charge ${p.timesInCharge} of those times',
                      style: _quiet(context),
                    ),
                ],
              ),
            ),
            HoverNudge(child: Icon(
              Icons.chevron_right_rounded,
              color: theme.colorScheme.onSurfaceVariant,
            )),
          ],
        ),
      ),
    );
  }

  Widget _term(BuildContext context, String term, {required bool ran}) {
    final scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: '${Terms.label(term)}: ${ran ? 'ran' : 'did not run'}',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: ran ? _accent.withValues(alpha: 0.16) : null,
          borderRadius: AppDesign.innerBorderRadius(context),
          border: Border.all(
            color:
                ran ? _accent.withValues(alpha: 0.5) : scheme.outlineVariant,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 5,
          children: [
            // Not by colour alone.
            Icon(
              ran ? Icons.check_rounded : Icons.remove_rounded,
              size: 14,
              color: ran ? scheme.onSurface : scheme.onSurfaceVariant,
            ),
            Text(
              Terms.tickLabel(term),
              style: TextStyle(
                fontWeight: ran ? FontWeight.w600 : FontWeight.w400,
                color: ran ? scheme.onSurface : scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _requirements(BuildContext context) {
    final ready =
        !_loading.contains(_Part.requirements) &&
        !_failed.contains(_Part.requirements);
    return _card(
      context,
      _Part.requirements,
      // The loaded view brings its own headings.
      ready ? null : 'Prerequisites',
      () => [
        CourseRequirements(
          course:
              _prerequisites[_key] ??
              CoursePrerequisites(
                courseCode: widget.code,
                groups: const [],
                hasPrerequisites: false,
              ),
          byCode: _prerequisites,
          record: _record,
          onOpen:
              widget.onOpenCourse ??
              (code) => CourseScreen.open(context, code),
        ),
      ],
    );
  }
}
