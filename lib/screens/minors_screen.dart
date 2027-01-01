import '../widgets/common/app_dialog.dart';
import 'package:flutter/material.dart';
import '../models/academic_record.dart';
import '../models/course.dart';
import '../models/minor_progress.dart';
import '../models/minor_programme.dart';
import '../models/timetable_selection_link.dart';
import '../services/ui/secure_logger.dart';
import '../services/data/academic_record_service.dart';
import '../services/data/cgpa_service.dart';
import '../services/data/minor_service.dart';
import '../utils/course_utils.dart';
import '../utils/design_constants.dart';
import '../utils/page_transitions.dart';
import 'faq_screen.dart';
import '../utils/area_accent.dart';
import '../widgets/common/app_action_row.dart';
import '../widgets/common/app_search_field.dart';
import '../widgets/common/tabulr_surface.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/elective_course_list.dart';
import '../widgets/minor_details.dart';
import '../widgets/details_panel.dart';
import '../widgets/app_workspaces.dart';
import '../services/data/branch_structure_service.dart';
import '../services/data/course_data_service.dart';
import '../services/data/profile_service.dart';
import '../utils/page_info_helper.dart';
import 'course_screen.dart';

/// Every minor, searchable by course, with what is left of each once there is a
/// CGPA record. The one picked fills the side, or a page of its own on a phone.
class MinorsScreen extends StatefulWidget {
  /// Set when opened from the editor, which gives courses running this semester
  /// an add button.
  final TimetableSelectionLink? selectionLink;

  /// Sections for one course, in a sheet.
  static Future<void> openSections(
    BuildContext context,
    Course course,
    TimetableSelectionLink link,
  ) => AppDialog.sheet<void>(
    context: context,
    builder:
        (context) => SafeArea(
          child: SizedBox(
            height: MediaQuery.sizeOf(context).height * 0.6,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppDesign.spacingMd,
                    vertical: AppDesign.spacingSm,
                  ),
                  child: ElectiveTimetableBanner(selectionLink: link),
                ),
                Expanded(
                  child: ElectiveCourseList(
                    courses: [course],
                    catalog: link.availableCourses,
                    selectionLink: link,
                  ),
                ),
              ],
            ),
          ),
        ),
  );

  final String? initialMinorId;
  const MinorsScreen({super.key, this.selectionLink, this.initialMinorId});

  @override
  State<MinorsScreen> createState() => _MinorsScreenState();
}

class _MinorsScreenState extends State<MinorsScreen> {
  final MinorService _service = MinorService();
  final TextEditingController _search = TextEditingController();

  late Future<List<MinorProgramme>> _future;
  String _query = '';

  /// The minor the student picked, and a count that starts its panel afresh.
  late String? _picked = widget.initialMinorId;
  int _fresh = 0;

  /// These load after the list, so a slow or failed one never holds it up.
  AcademicRecord _record = AcademicRecord.empty;
  Set<String>? _degreeCodes;
  Set<String>? _running;

  /// Tells a minor's own page, which this one doesn't rebuild, that one landed.
  final ValueNotifier<int> _landed = ValueNotifier(0);

  void _land(VoidCallback change) {
    if (!mounted) return;
    setState(change);
    _landed.value++;
  }

  /// Codes the open timetable can offer, normalized for lookup. Comes free from
  /// the link's embedded catalogue — no extra fetch.
  late final Map<String, Course> _offered = {
    for (final course in CourseUtils.filterOutSectionless(
      widget.selectionLink?.availableCourses ?? const [],
    ))
      AcademicRecord.normalizeCode(course.courseCode): course,
  };

  @override
  void initState() {
    super.initState();
    _future = _service.getMinors();
    _loadRunning();
    if (_picked case final id?) {
      // On a phone the minor asked for is a page over the list.
      _future.then((all) {
        final minor = all.where((m) => m.id == id).firstOrNull;
        if (minor == null || !mounted) return;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final list = _list.currentContext;
          if (list != null && list.mounted && !DetailsPanel.fits(list)) {
            _openPage(minor);
          }
        });
      }, onError: (_) {});
    }
  }

  final GlobalKey _list = GlobalKey();

  int? _recordRevision;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Runs when the tab is shown again: the grades or the branch may have
    // changed meanwhile.
    if (!TickerMode.valuesOf(context).enabled) return;
    if (_recordRevision != CGPAService.revision) _loadRecord();
    _loadDegree();
  }

  Future<void> _loadRecord() async {
    _recordRevision = CGPAService.revision;
    final record = await AcademicRecordService().load();
    _land(() => _record = record);
  }

  Future<void> _loadDegree() async {
    Set<String>? codes;
    try {
      final profile = await ProfileService().load();
      final found = await BranchStructureService().compulsoryCodes([
        profile.primaryBranch,
        profile.secondaryBranch,
      ]);
      codes = found.isEmpty ? null : found;
    } catch (e) {
      // The page says the limit is unchecked.
      SecureLogger.warning('MINORS', 'Compulsory courses unavailable', {
        'error': e.toString(),
      });
    }
    _land(() => _degreeCodes = codes);
  }

  Future<void> _loadRunning() async {
    if (widget.selectionLink != null) {
      _running = _offered.keys.toSet();
      return;
    }
    try {
      final service = CourseDataService();
      final courses = await service.fetchCourses();
      if (service.isUnverified || courses.isEmpty) return;
      _land(
        () => _running = {
          for (final c in CourseUtils.filterOutSectionless(courses))
            AcademicRecord.normalizeCode(c.courseCode),
        },
      );
    } catch (e) {
      // Only a label on each course.
      SecureLogger.warning('MINORS', 'Running courses unavailable', {
        'error': e.toString(),
      });
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _landed.dispose();
    super.dispose();
  }

  MinorProgress _progress(MinorProgramme minor) => MinorProgress.of(
    minor,
    _record,
    degreeCodes: _degreeCodes ?? const {},
  );

  /// Minors with a course already done come first, the closest to done on top.
  (List<MinorProgramme>, List<MinorProgramme>) _split(
    List<MinorProgramme> minors,
  ) {
    final along = {
      for (final m in minors)
        if (_progress(m) case final p when p.hasStarted) m: p.fraction,
    };
    return (
      along.keys.toList()..sort((a, b) {
        final by = along[b]!.compareTo(along[a]!);
        return by != 0 ? by : a.name.compareTo(b.name);
      }),
      [
        for (final m in minors)
          if (!along.containsKey(m)) m,
      ],
    );
  }

  Future<void> _refresh() async {
    // Block body, not an arrow: an arrow returns the assigned value, and
    // setState asserts its callback didn't hand back a Future.
    setState(() {
      _future = _service.getMinors(forceRefresh: true);
    });
    _loadRecord();
    try {
      await _future;
    } catch (e) {
      // The page says so.
      SecureLogger.ignored('MINORS', 'Minors unavailable')(e);
    }
  }

  void _pick(BuildContext row, MinorProgramme minor) {
    if (DetailsPanel.fits(row)) {
      setState(() {
        _picked = minor.id;
        _fresh++;
      });
    } else {
      _openPage(minor);
    }
  }

  void _openPage(MinorProgramme minor) => Navigator.of(context).push(
    FadeSlidePageRoute<void>(
      page: AreaAccent(
        workspace: AppWorkspace.degree,
        child: Builder(
          builder:
              (context) => DetailsPanel.frame(
                context,
                title: 'Minor',
                body: ListenableBuilder(
                  listenable: _landed,
                  builder:
                      (context, _) => _details(
                        minor,
                        (code) => CourseScreen.open(context, code),
                      ),
                ),
              ),
        ),
      ),
    ),
  );

  Widget _details(MinorProgramme minor, ValueChanged<String> onOpenCourse) {
    final link = widget.selectionLink;
    return MinorDetails(
      minor: minor,
      progress: _progress(minor),
      record: _record,
      degreeCodes: _degreeCodes,
      running: _running,
      onOpenCourse: onOpenCourse,
      addAction:
          link == null
              ? null
              : (course) {
                final offered =
                    course.codes
                        .map((c) => _offered[AcademicRecord.normalizeCode(c)])
                        .nonNulls
                        .firstOrNull;
                return offered == null
                    ? null
                    : () => MinorsScreen.openSections(context, offered, link);
              },
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        titleWidget: AppDesign.iconTitle(
          context,
          icon: Icons.workspace_premium_outlined,
          title: 'Minor Programmes',
          subtitle: 'Add focus outside your major',
        ),
        centerTitle: false,
        actions: [
          PageInfoHelper.infoButton(context, PageInfoHelper.minors),
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: 'Refresh',
            onPressed: _refresh,
          ),
        ],
      ),
      body: FutureBuilder<List<MinorProgramme>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting) {
            return const GenericListSkeleton(count: 8);
          }
          if (snapshot.hasError) {
            return EmptyStateWidget(
              icon: Icons.cloud_off_outlined,
              title: "Couldn't load the minors",
              subtitle: 'Check your connection, then try again.',
              actionLabel: 'Try again',
              actionIcon: Icons.refresh_rounded,
              onAction: _refresh,
            );
          }
          final all = snapshot.data ?? const <MinorProgramme>[];
          if (all.isEmpty) {
            return const EmptyStateWidget(
              icon: Icons.workspace_premium_outlined,
              title: 'No minors listed yet',
              subtitle: 'The catalogue has not been published.',
            );
          }
          final (begun, rest) = _split([
            for (final m in all)
              if (m.matches(_query)) m,
          ]);
          final shown =
              all.where((m) => m.id == _picked).firstOrNull ??
              begun.firstOrNull ??
              rest.firstOrNull;
          return DetailsPanel.beside(
            _buildList(begun, rest, shown?.id),
            shown == null
                ? null
                : DetailsPanel.root(
                  (open) => Material(
                    color: Theme.of(context).scaffoldBackgroundColor,
                    child: _details(shown, open),
                  ),
                  key: ValueKey((shown.id, _fresh)),
                  onClose: () => setState(() => _fresh++),
                ),
          );
        },
      ),
    );
  }

  Widget _buildList(
    List<MinorProgramme> begun,
    List<MinorProgramme> rest,
    String? shown,
  ) => Center(
    key: _list,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 860),
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          AppSearchField(
            controller: _search,
            hint: 'A minor, or a course like CS F320',
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
          const SizedBox(height: 6),
          _rules(context),
          if (begun.isEmpty && rest.isEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 48),
              child: _noResults(context),
            ),
          if (begun.isNotEmpty)
            ..._section('You have courses in these', begun, shown),
          if (rest.isNotEmpty)
            ..._section(
              begun.isEmpty ? null : 'All other minors',
              rest,
              shown,
            ),
        ],
      ),
    ),
  );

  List<Widget> _section(
    String? title,
    List<MinorProgramme> minors,
    String? shown,
  ) => [
    if (title == null)
      const SizedBox(height: 10)
    else
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 18, 4, 8),
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      ),
    TabulrSurface(
      padding: const EdgeInsets.all(4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          for (final minor in minors)
            Builder(
              builder: (row) {
                MediaQuery.sizeOf(row); // The panel comes and goes with it.
                return MinorRow(
                  key: ValueKey(minor.id),
                  minor: minor,
                  progress: _progress(minor),
                  inDegree: _inDegree(minor),
                  // Only beside the panel that shows it.
                  selected: minor.id == shown && DetailsPanel.fits(row),
                  onTap: () => _pick(row, minor),
                );
              },
            ),
        ],
      ),
    ),
  ];

  int _inDegree(MinorProgramme minor) {
    final codes = _degreeCodes;
    if (codes == null) return 0;
    return minor.groups
        .expand((g) => g.courses)
        .where(
          (c) =>
              c.codes.any((x) => codes.contains(AcademicRecord.normalizeCode(x))),
        )
        .length;
  }

  /// The rules in a line. The rest are in the FAQ.
  Widget _rules(BuildContext context) => AppActionRow(
    onTap:
        () => Navigator.of(context).push(
          FadeSlidePageRoute<void>(
            page: const FaqScreen(initialCategory: 'Minors'),
          ),
        ),
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
    child: Text.rich(
      TextSpan(
        text:
            'At least 5 courses, 15 units and a 4.5 CGPA in them. Declare at '
            'the end of your 2nd year. ',
        children: [
          TextSpan(
            text: 'Fees and rules',
            style: TextStyle(
              color: AreaAccent.of(context),
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
  );

  Widget _noResults(BuildContext context) {
    return EmptyStateWidget(
      icon: Icons.search_off,
      title: 'No minor matches "$_query"',
      subtitle: 'Try a minor name or a course code.',
      actionLabel: 'Clear search',
      actionIcon: Icons.close,
      onAction:
          () => setState(() {
            _search.clear();
            _query = '';
          }),
    );
  }
}
