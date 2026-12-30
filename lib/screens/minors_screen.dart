import '../widgets/common/app_dialog.dart';
import 'package:flutter/material.dart';
import '../models/academic_record.dart';
import '../models/course.dart';
import '../models/minor_progress.dart';
import '../models/minor_programme.dart';
import '../models/timetable_selection_link.dart';
import '../services/data/academic_record_service.dart';
import '../services/data/cgpa_service.dart';
import '../services/data/minor_service.dart';
import '../utils/course_utils.dart';
import '../utils/design_constants.dart';
import '../utils/page_transitions.dart';
import 'faq_screen.dart';
import '../utils/area_accent.dart';
import '../widgets/common/accent_panel.dart';
import '../widgets/common/app_search_field.dart';
import '../widgets/common/app_tappable.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/elective_course_list.dart';
import '../widgets/minor_card.dart';
import '../utils/page_info_helper.dart';
import 'course_screen.dart';

/// Browsable catalogue of minors, searchable by course. With a CGPA record it
/// also shows progress.
class MinorsScreen extends StatefulWidget {
  /// Set when opened from the editor, which gives courses running this semester
  /// an add button.
  final TimetableSelectionLink? selectionLink;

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
  final Set<String> _expanded = {};

  /// Loaded separately from the catalogue so a slow or failed CGPA fetch never
  /// holds up the minors list — progress just doesn't appear.
  AcademicRecord _record = AcademicRecord.empty;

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
    if (widget.initialMinorId case final id?) {
      _expanded.add(id);
      final minor = _service.cached.where((m) => m.id == id).firstOrNull;
      if (minor != null) _search.text = _query = minor.name;
    }
  }

  int? _recordRevision;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Runs when the tab is shown again: the grades may have changed meanwhile.
    if (TickerMode.valuesOf(context).enabled &&
        _recordRevision != CGPAService.revision) {
      _loadRecord();
    }
  }

  Future<void> _loadRecord() async {
    _recordRevision = CGPAService.revision;
    final record = await AcademicRecordService().load();
    if (mounted) setState(() => _record = record);
  }

  /// Sections for one course, in a sheet.
  void _openSections(Course course) {
    final link = widget.selectionLink!;
    AppDialog.sheet<void>(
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
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  /// Minors with a course already done come first, the furthest along on top.
  (List<MinorProgramme>, List<MinorProgramme>) _split(
    List<MinorProgramme> minors,
  ) {
    final along = {
      for (final m in minors)
        if (MinorProgress.of(m, _record) case final p when p.hasStarted)
          m: p.fraction,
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

  Widget _heading(BuildContext context, String text) => Padding(
    padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
    child: Text(text, style: Theme.of(context).textTheme.titleMedium),
  );

  Future<void> _refresh() async {
    // Block body, not an arrow: an arrow returns the assigned value, and
    // setState asserts its callback didn't hand back a Future.
    setState(() {
      _future = _service.getMinors(forceRefresh: true);
    });
    _loadRecord();
    try {
      await _future;
    } catch (_) {} // The page says so.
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
      body: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: FutureBuilder<List<MinorProgramme>>(
            future: _future,
            builder: (context, snapshot) {
              if (snapshot.connectionState == ConnectionState.waiting) {
                return const TimetableListSkeleton();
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
              final visible = [...begun, ...rest];

              return CustomScrollView(
                keyboardDismissBehavior:
                    ScrollViewKeyboardDismissBehavior.onDrag,
                slivers: [
                  SliverToBoxAdapter(child: _buildHeader(context)),
                  if (visible.isEmpty)
                    SliverFillRemaining(
                      hasScrollBody: false,
                      child: _noResults(context),
                    )
                  else
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(
                        AppDesign.spacingMd,
                        0,
                        AppDesign.spacingMd,
                        AppDesign.spacingXl,
                      ),
                      sliver: SliverList(
                        delegate: SliverChildBuilderDelegate(
                          (context, i) => Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              if (begun.isNotEmpty && i == 0)
                                _heading(context, 'You have courses in these'),
                              if (begun.isNotEmpty && i == begun.length)
                                _heading(context, 'All other minors'),
                              _minorCard(visible[i]),
                            ],
                          ),
                          childCount: visible.length,
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDesign.spacingMd,
        AppDesign.spacingMd,
        AppDesign.spacingMd,
        AppDesign.spacingMd,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          AppSearchField(
            controller: _search,
            hint: 'Search a minor, or a course code like CS F320…',
            onChanged: (v) => setState(() => _query = v.trim()),
          ),
          const SizedBox(height: 12),
          _rules(context),
        ],
      ),
    );
  }

  /// The rules in short. The rest are in the FAQ.
  Widget _rules(BuildContext context) {
    final theme = Theme.of(context);
    Widget fact(String figure, String words) => Expanded(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            figure,
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(words, style: theme.textTheme.bodySmall),
        ],
      ),
    );
    return AppTappable(
      borderRadius: AppDesign.cardBorderRadius(context),
      onTap:
          () => Navigator.of(context).push(
            FadeSlidePageRoute<void>(
              page: const FaqScreen(initialCategory: 'Minors'),
            ),
          ),
      child: AccentPanel(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                fact('5', 'courses at least'),
                fact('15', 'units at least'),
                fact('4.5', 'CGPA in them'),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              'You declare a minor at the end of your 2nd year. At most 2 of '
              'its courses can be ones your degree already makes compulsory.',
              style: theme.textTheme.bodyMedium,
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    'Fees, cut-offs and how to plan it',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AreaAccent.of(context),
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Icon(
                  Icons.chevron_right_rounded,
                  size: 20,
                  color: AreaAccent.of(context),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _minorCard(MinorProgramme minor) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: MinorCard(
      key: ValueKey(minor.id),
      minor: minor,
      progress: MinorProgress.of(minor, _record),
      record: _record,
      open: _expanded.contains(minor.id),
      onToggle:
          () => setState(() {
            if (!_expanded.remove(minor.id)) _expanded.add(minor.id);
          }),
      onOpenCourse: (code) => CourseScreen.open(context, code),
      addAction:
          widget.selectionLink == null
              ? null
              : (course) {
                final offered =
                    _offered[AcademicRecord.normalizeCode(course.code)];
                return offered == null ? null : () => _openSections(offered);
              },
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
