import '../services/ui/toast_service.dart';
import 'dart:async';
import '../utils/course_search.dart';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../constants/app_constants.dart';
import '../models/academic_record.dart';
import '../models/course_history.dart';
import '../models/elective_pool.dart';
import '../services/data/academic_record_service.dart';
import '../services/data/cgpa_service.dart';
import '../services/data/branch_structure_service.dart';
import '../services/data/campus_service.dart';
import '../services/data/course_descriptions.dart';
import '../services/data/course_history_service.dart';
import '../services/data/courses_master_service.dart';
import '../services/data/profile_service.dart';
import '../services/ui/responsive_service.dart';
import '../services/ui/secure_logger.dart';
import '../utils/branch_constants.dart';
import '../utils/debouncer.dart';
import '../utils/design_constants.dart';
import '../utils/error_messages.dart';
import '../utils/page_info_helper.dart';
import '../widgets/campus_selector_widget.dart';
import '../widgets/common/app_dropdown.dart';
import '../widgets/common/app_search_field.dart';
import '../widgets/common/course_record_badge.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/common/short_page.dart';
import '../widgets/common/tabulr_surface.dart';
import '../widgets/details_panel.dart';
import 'course_screen.dart';
import '../widgets/common/sideways_row.dart';

enum _CatalogOfferingFilter {
  all('Running or not'),
  offeredNow('Offered now'),
  notOfferedNow('Not offered now'),
  fresh('New this sem'),
  neverRecorded('No past record');

  const _CatalogOfferingFilter(this.label);
  final String label;
}

enum _CatalogPoolFilter {
  all('All'),
  cdc('CDC'),
  del('DEL'),
  huel('HUEL'),
  opel('OPEL');

  const _CatalogPoolFilter(this.label);
  final String label;
}

enum _CatalogSort {
  code('Course code'),
  recent('Recently offered'),
  gap('Longest gap'),
  frequency('Most offered'),
  credits('Units');

  const _CatalogSort(this.label);
  final String label;
}

/// Full institutional course catalogue (~2,800+ courses) independent of the
/// current semester's live timetable, enriched with past offering history and
/// branch pool classifications.
class CourseCatalogScreen extends StatefulWidget {
  const CourseCatalogScreen({
    super.key,
    this.initialPool,
    this.initialBranch,
  });

  final ElectivePool? initialPool;
  final String? initialBranch;

  /// Test seam to supply branch elective/CDC pools without Firestore.
  @visibleForTesting
  static Future<ElectivePools> Function(String branch)? poolsForTest;

  /// Test seam to inject a prebuilt course history without Firestore.
  @visibleForTesting
  static CourseHistory? historyForTest;

  /// Test seam to inject an academic record without Firestore.
  @visibleForTesting
  static AcademicRecord? recordForTest;

  @override
  State<CourseCatalogScreen> createState() => _CourseCatalogScreenState();
}

class _CourseCatalogScreenState extends State<CourseCatalogScreen> {
  final CoursesMasterService _master = CoursesMasterService();
  final CourseHistoryService _historyService = CourseHistoryService();
  final TextEditingController _searchController = TextEditingController();
  final FocusNode _searchFocusNode = FocusNode();
  final Debouncer _debounce = Debouncer(
    duration: const Duration(milliseconds: 220),
  );

  List<CourseMasterEntry> _entries = const [];
  CourseHistory _history = CourseHistory.empty;
  Map<String, CourseTimeline> _historyByCode = const {};
  AcademicRecord _record = AcademicRecord.empty;
  CourseDescriptions _about = CourseDescriptions.empty;

  /// Courses found by what they cover rather than their name, and where.
  final Map<String, String> _mentions = {};

  String? _branch;
  ElectivePools _pools = ElectivePools.empty;
  bool _poolsFailed = false;
  bool _poolsLoading = false;
  int _poolSeq = 0;

  late _CatalogPoolFilter _poolFilter;
  _CatalogOfferingFilter _offeringFilter = _CatalogOfferingFilter.all;
  _CatalogSort _sort = _CatalogSort.code;
  String _query = '';

  bool _loading = true;
  String? _error;
  StreamSubscription<Campus>? _campusSub;
  int _loadSeq = 0;

  /// The course open in the side panel.
  String? _panel;

  void _open(BuildContext card, String code) {
    if (DetailsPanel.fits(card)) {
      setState(() => _panel = code);
    } else {
      CourseScreen.open(card, code);
    }
  }

  @override
  void initState() {
    super.initState();
    _poolFilter = switch (widget.initialPool) {
      ElectivePool.discipline => _CatalogPoolFilter.del,
      ElectivePool.humanities => _CatalogPoolFilter.huel,
      ElectivePool.open => _CatalogPoolFilter.opel,
      null => _CatalogPoolFilter.all,
    };
    _branch = widget.initialBranch ?? _profileBranch();
    _searchController.addListener(() {
      _debounce.run(() {
        if (!mounted) return;
        setState(() => _query = _searchController.text.trim().toLowerCase());
      });
    });
    ProfileService().addListener(_followProfile);
    _loadAll();
    CourseDescriptions.load().then((d) {
      if (mounted) setState(() => _about = d);
    });
    _campusSub = CampusService.campusChangeStream.listen((_) => _loadAll());
  }

  static String? _profileBranch() {
    try {
      final code = ProfileService().cached.primaryBranch;
      return branchCodeToName.containsKey(code) ? code : null;
    } catch (_) {
      return null;
    }
  }

  /// The other half of the student's own dual degree, which counts too.
  static String? _secondOf(String? branch) {
    if (branch == null || branch != _profileBranch()) return null;
    final second = ProfileService().cached.secondaryBranch;
    return branchCodeToName.containsKey(second) ? second : null;
  }

  int? _recordRevision;
  late String? _branchSeen = _profileBranch();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Runs when the tab is shown again: Profile or the grades may have changed.
    if (TickerMode.valuesOf(context).enabled && widget.initialBranch == null) {
      _followProfile();
    }
    if (TickerMode.valuesOf(context).enabled &&
        _recordRevision != null &&
        _recordRevision != CGPAService.revision) {
      _reloadRecord();
    }
  }

  /// Also when the profile arrives after the page, as on a slow first visit.
  void _followProfile() {
    final branch = _profileBranch();
    if (widget.initialBranch != null || branch == _branchSeen) return;
    _branchSeen = _branch = branch;
    _pools = ElectivePools.empty;
    if (branch == null) _poolFilter = _CatalogPoolFilter.all;
    // Not here: this can run during a build.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _loadPools();
    });
  }

  Future<void> _reloadRecord() async {
    _recordRevision = CGPAService.revision;
    final record = await AcademicRecordService().load();
    if (mounted) setState(() => _record = record);
  }

  Future<void> _loadAll() async {
    _recordRevision = CGPAService.revision;
    final seq = ++_loadSeq;
    setState(() {
      _loading = true;
      _error = null;
    });

    try {
      final masterFuture = _master.loadForCampus();
      final historyFuture =
          CourseCatalogScreen.historyForTest != null
              ? Future.value()
              : _historyService.load();
      final recordFuture =
          CourseCatalogScreen.recordForTest != null
              ? Future.value(CourseCatalogScreen.recordForTest!)
              : AcademicRecordService().load().catchError(
                (_) => AcademicRecord.empty,
              );

      await Future.wait([masterFuture, historyFuture]);
      final record = await recordFuture;
      if (!mounted || seq != _loadSeq) return;

      final history =
          CourseCatalogScreen.historyForTest ?? _historyService.history;
      final byCode = <String, CourseTimeline>{
        for (final c in history.courses) c.courseCode: c,
      };
      final entries = _master.allCourses;

      setState(() {
        _entries = entries;
        _history = history;
        _historyByCode = byCode;
        _record = record;
        _loading = false;
      });
      _loadPools();
    } catch (e) {
      SecureLogger.error('CATALOG', 'Failed to load course catalogue', e);
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _error = getUserFriendlyError('Failed to load course catalog: $e');
        _loading = false;
      });
    }
  }

  Future<void> _loadPools() async {
    final seq = ++_poolSeq;
    final branch = _branch;
    var pools = ElectivePools.empty;
    var failed = false;
    if (branch != null) {
      setState(() {
        _poolsLoading = true;
        _poolsFailed = false;
      });
      try {
        pools = await (CourseCatalogScreen.poolsForTest?.call(branch) ??
                BranchStructureService().electivePoolsFor([branch, _secondOf(branch)]))
            .timeout(AppDurations.shortNetworkTimeout);
      } catch (e) {
        SecureLogger.warning('CATALOG', 'Failed to load pools', {
          'branch': branch,
          'error': e.toString(),
        });
        failed = true;
      }
    }
    if (!mounted || seq != _poolSeq) return;
    setState(() {
      _pools = pools;
      _poolsFailed = failed;
      _poolsLoading = false;
    });
  }

  @override
  void dispose() {
    ProfileService().removeListener(_followProfile);
    _campusSub?.cancel();
    _debounce.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  String? _poolLabelFor(String courseCode) {
    if (_branch == null || _pools.isEmpty) return null;
    if (_pools.cdcs.contains(courseCode)) return 'CDC';
    if (_pools.dels.contains(courseCode)) return 'DEL';
    if (_pools.huels.contains(courseCode)) return 'HUEL';
    return 'OPEL';
  }

  bool _matchesPool(String courseCode) {
    if (_poolFilter == _CatalogPoolFilter.all || _branch == null) return true;
    if (_pools.isEmpty) return false;
    return switch (_poolFilter) {
      _CatalogPoolFilter.all => true,
      _CatalogPoolFilter.cdc => _pools.cdcs.contains(courseCode),
      _CatalogPoolFilter.del => _pools.contains(
        ElectivePool.discipline,
        courseCode,
      ),
      _CatalogPoolFilter.huel => _pools.contains(
        ElectivePool.humanities,
        courseCode,
      ),
      _CatalogPoolFilter.opel => _pools.contains(
        ElectivePool.open,
        courseCode,
      ),
    };
  }

  List<CourseMasterEntry> _visibleEntries() {
    final currentTerm = _history.currentTerm;
    _mentions.clear();
    final list =
        _entries.where((entry) {
          if (_query.isNotEmpty &&
              !courseMatches(entry.courseCode, entry.title, _query)) {
            final mention = _about.mention(entry.courseCode, _query);
            if (mention == null) return false;
            _mentions[entry.courseCode] = mention;
          }
          if (!_matchesPool(entry.courseCode)) return false;
          final timeline = _historyByCode[entry.courseCode];
          return switch (_offeringFilter) {
            _CatalogOfferingFilter.all => true,
            _CatalogOfferingFilter.offeredNow =>
              currentTerm != null && timeline?.lastOfferedTerm == currentTerm,
            _CatalogOfferingFilter.notOfferedNow =>
              currentTerm == null || timeline?.lastOfferedTerm != currentTerm,
            _CatalogOfferingFilter.fresh =>
              timeline?.isNewIn(_history.terms) ?? false,
            _CatalogOfferingFilter.neverRecorded => timeline == null,
          };
        }).toList();

    list.sort(switch (_sort) {
      _CatalogSort.code => (a, b) => a.courseCode.compareTo(b.courseCode),
      _CatalogSort.recent => (a, b) {
        final ta = _historyByCode[a.courseCode]?.lastOfferedTerm ?? '';
        final tb = _historyByCode[b.courseCode]?.lastOfferedTerm ?? '';
        final byTerm = tb.compareTo(ta);
        return byTerm != 0 ? byTerm : a.courseCode.compareTo(b.courseCode);
      },
      // Never recorded goes last: there is no gap to measure.
      _CatalogSort.gap => (a, b) {
        final ta = _historyByCode[a.courseCode]?.lastOfferedTerm ?? '~';
        final tb = _historyByCode[b.courseCode]?.lastOfferedTerm ?? '~';
        final byTerm = ta.compareTo(tb);
        return byTerm != 0 ? byTerm : a.courseCode.compareTo(b.courseCode);
      },
      _CatalogSort.frequency => (a, b) {
        final ca = _historyByCode[a.courseCode]?.timesOffered ?? 0;
        final cb = _historyByCode[b.courseCode]?.timesOffered ?? 0;
        final byCount = cb.compareTo(ca);
        return byCount != 0 ? byCount : a.courseCode.compareTo(b.courseCode);
      },
      _CatalogSort.credits => (a, b) {
        final byCr = b.effectiveCredits.compareTo(a.effectiveCredits);
        return byCr != 0 ? byCr : a.courseCode.compareTo(b.courseCode);
      },
    });
    // Named for it first, then the ones that only cover it.
    return [
      ...list.where((e) => !_mentions.containsKey(e.courseCode)),
      ...list.where((e) => _mentions.containsKey(e.courseCode)),
    ];
  }

  static String _creditsLabel(CourseMasterEntry entry) {
    final val = entry.effectiveCredits;
    if (val <= 0) return '—';
    final numStr = val % 1 == 0 ? val.toInt().toString() : val.toString();
    return '$numStr${entry.isInCreditHours ? 'CH' : 'U'}';
  }

  Widget _pill(BuildContext context, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: AppDesign.chipBorderRadius(context),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 11.5,
          fontWeight: FontWeight.w600,
          color: color,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        titleWidget: AppDesign.iconTitle(
          context,
          icon: Icons.library_books_outlined,
          title: 'Course Catalog',
          subtitle: 'Every course, and when it last ran',
        ),
        actions: [
          if (_query.isNotEmpty || _poolFilter != _CatalogPoolFilter.all ||
              _offeringFilter != _CatalogOfferingFilter.all)
            IconButton(tooltip: 'Reset filters', icon: const Icon(Icons.filter_alt_off_outlined),
              onPressed: _resetFilters),
          PageInfoHelper.infoButton(context, PageInfoHelper.courseCatalog),
        ],
      ),
      body: DetailsPanel.beside(
        Center(
          child: ConstrainedBox(
            constraints: AppDesign.listBounds,
            child:
                _loading
                    ? const GenericListSkeleton(count: 6)
                    : _error != null && _entries.isEmpty
                    ? EmptyStateWidget(
                      icon: Icons.wifi_off_rounded,
                      title: 'Could not load course catalog',
                      subtitle: _error!,
                      actionLabel: 'Retry',
                      actionIcon: Icons.refresh_rounded,
                      onAction: _loadAll,
                    )
                    : ShortPage(
                      minHeight: 420,
                      child: LayoutBuilder(
                        // Beside a course's details the list is as narrow as
                        // on a phone.
                        builder: (context, box) =>
                            _buildLoadedBody(context, box.maxWidth < 600),
                      ),
                    ),
          ),
        ),
        _panel == null
            ? null
            : DetailsPanel.course(
              _panel!,
              key: ValueKey(_panel),
              onClose: () => setState(() => _panel = null),
            ),
      ),
    );
  }

  void _resetFilters() {
    final query = _searchController.text;
    final pool = _poolFilter;
    final offering = _offeringFilter;
    _searchController.clear();
    setState(() {
      _query = '';
      _poolFilter = _CatalogPoolFilter.all;
      _offeringFilter = _CatalogOfferingFilter.all;
    });
    ToastService.showInfo('Filters cleared', actionLabel: 'Undo', onAction: () {
      if (!mounted || _searchController.text.isNotEmpty ||
          _poolFilter != _CatalogPoolFilter.all || _offeringFilter != _CatalogOfferingFilter.all) { return; }
      _searchController.text = query;
      setState(() {
        _query = query.trim().toLowerCase();
        _poolFilter = pool;
        _offeringFilter = offering;
      });
    });
  }

  Widget _buildLoadedBody(BuildContext context, bool narrow) {
    final visible = _visibleEntries();
    final isMobile = narrow || ResponsiveService.isMobile(context);
    final noPools = _branch != null && _pools.isEmpty &&
        _poolFilter != _CatalogPoolFilter.all;

    final filters = _filters(context, visible.length, isMobile);
    final Widget? instead =
              noPools && _poolsLoading
                  ? const GenericListSkeleton(count: 6)
                  : noPools
                  ? EmptyStateWidget(
                    icon: Icons.wifi_off_rounded,
                    title: "Can't sort ${branchLabel(_branch!)}'s courses",
                    subtitle: _poolsFailed
                        ? 'The branch\'s course list did not load.'
                        : 'Tabulr has no course list for this branch yet.',
                    actionLabel: 'Retry',
                    actionIcon: Icons.refresh_rounded,
                    onAction: _loadPools,
                  )
                  : visible.isEmpty
                  ? EmptyStateWidget(
                    icon: Icons.search_off_rounded,
                    title: 'No matching courses',
                    subtitle:
                        _query.isNotEmpty
                            ? _poolFilter == _CatalogPoolFilter.all &&
                                    _offeringFilter == _CatalogOfferingFilter.all
                                ? 'No course matches "$_query". Try its code, or fewer words.'
                                : 'Nothing matches "$_query" with the active filters.'
                            : 'Try clearing the pool or offering filter.',
                    actionLabel: 'Reset filters',
                    onAction: _resetFilters,
                  )
                  : null;

    return Column(
      children: [
        _searchRow(isMobile),
        // On a phone they would leave room for two courses, so they scroll away.
        if (!isMobile) ...[filters, const Divider(height: 1)],
        Expanded(
          child: CustomScrollView(
            key: PageStorageKey('catalog-${CampusService.campusId}'),
            scrollCacheExtent: ScrollCacheExtent.pixels(600),
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            slivers: [
              if (isMobile) SliverToBoxAdapter(child: filters),
              if (instead != null)
                SliverFillRemaining(hasScrollBody: _poolsLoading && noPools, child: instead)
              else
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(
                    AppDesign.spacingMd,
                    AppDesign.spacingSm,
                    AppDesign.spacingMd,
                    AppDesign.spacingLg,
                  ),
                  sliver: SliverList.builder(
                    itemCount: visible.length,
                    itemBuilder: (context, i) => _courseCard(context, visible[i]),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _searchRow(bool isMobile) {
    final search = AppSearchField(
      controller: _searchController,
      focusNode: _searchFocusNode,
      hint:
          isMobile
              ? 'Name, code or topic'
              : 'Search ${_entries.length} courses by name, code or topic…',
      onSubmitted: (_) => _searchFocusNode.unfocus(),
      onClear: () {
        _searchController.clear();
        setState(() => _query = '');
      },
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDesign.spacingMd,
        AppDesign.spacingSm + 4,
        AppDesign.spacingMd,
        AppDesign.spacingSm + 2,
      ),
      child: isMobile
          ? search
          : Row(
            children: [
              Expanded(child: search),
              const SizedBox(width: AppDesign.spacingSm),
              _sortPicker(width: 176, height: 46),
            ],
          ),
    );
  }

  Widget _sortPicker({required double width, required double height}) =>
    AppDropdown<_CatalogSort>(
      value: _sort,
      width: width,
      height: height,
      isExpanded: true,
      icon: const Icon(Icons.sort, size: AppDesign.iconSizeSm),
      items: [
        for (final s in _CatalogSort.values)
          DropdownMenuItem(
            value: s,
            child: Text(
              s.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (v) {
        if (v != null) setState(() => _sort = v);
      },
    );

  Widget _filters(BuildContext context, int count, bool isMobile) {
    final scheme = Theme.of(context).colorScheme;
    final branches = branchCodeToName.keys.toList()..sort();
    final branch = AppDropdown<String?>(
      value: _branch,
      width: isMobile ? double.infinity : 250,
      height: 40,
      isExpanded: true,
      hint: const Text(
        'All branches',
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      items: [
        const DropdownMenuItem<String?>(
          value: null,
          child: Text(
            'All branches',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        for (final code in branches)
          DropdownMenuItem<String?>(
            value: code,
            child: Text(
              [branchLabel(code), if (_secondOf(code) case final second?) second].join(' + '),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
      ],
      onChanged: (code) {
        setState(() {
          _branch = code;
          _pools = ElectivePools.empty;
          if (code == null) _poolFilter = _CatalogPoolFilter.all;
        });
        _loadPools();
      },
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(
        AppDesign.spacingMd,
        0,
        AppDesign.spacingMd,
        AppDesign.spacingSm + 2,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: AppDesign.spacingSm,
            runSpacing: AppDesign.spacingSm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (isMobile)
                Row(
                  children: [
                    Expanded(child: branch),
                    const SizedBox(width: AppDesign.spacingSm),
                    _sortPicker(width: 140, height: 40),
                  ],
                )
              else
                branch,
              if (_branch != null)
                SidewaysRow.of([
                  for (final pool in _CatalogPoolFilter.values)
                    ChoiceChip(
                      label: Text(pool.label),
                      selected: _poolFilter == pool,
                      showCheckmark: false,
                      onSelected: (_) => setState(() => _poolFilter = pool),
                    ),
                ]),
            ],
          ),
          if (_poolsFailed && _branch != null && _poolFilter == _CatalogPoolFilter.all)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                "Couldn't load elective pools for ${branchLabel(_branch!)}.",
                style: TextStyle(fontSize: 12, color: scheme.error),
              ),
            ),
          const SizedBox(height: AppDesign.spacingSm),
          SidewaysRow.of([
            for (final f in _CatalogOfferingFilter.values)
              FilterChip(
                label: Text(f.label),
                selected: _offeringFilter == f,
                showCheckmark: false,
                onSelected: (_) => setState(() => _offeringFilter = f),
              ),
          ]),
          const SizedBox(height: 8),
          Row(
            children: [
              Expanded(
                child: Text(
                  '$count course${count == 1 ? '' : 's'}${_offeringFilter == _CatalogOfferingFilter.all ? ', running or not' : ''}',
                  style: TextStyle(
                    fontSize: 12,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
              const CampusSelectorWidget(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _courseCard(BuildContext context, CourseMasterEntry entry) {
    final scheme = Theme.of(context).colorScheme;
    final timeline = _historyByCode[entry.courseCode];
    final poolLabel = _poolLabelFor(entry.courseCode);
    final credits = _creditsLabel(entry);

    final Widget offeringBadge;
    if (timeline == null) {
      offeringBadge = Text(
        _history.isEmpty
            ? 'Offering history unavailable'
            : 'No record in the ${_history.terms.length} semesters we have',
        style: TextStyle(fontSize: 12, color: AppDesign.muted(context)),
      );
    } else {
      final ago = timeline.termsSinceOffered(_history.terms);
      final termLabel = Terms.label(timeline.lastOfferedTerm);
      final color = ago == 0 ? scheme.primary : scheme.tertiary;
      final text =
          ago == 0
              ? 'Offered this sem · $termLabel'
              : 'Last offered: ${Terms.relative(ago)} ($termLabel) · Ran ${timeline.timesOffered}×';
      offeringBadge = Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.1),
          borderRadius: AppDesign.chipBorderRadius(context),
        ),
        child: Text(
          text,
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: TabulrSurface(
        clipBehavior: Clip.antiAlias,
        borderColor:
            _panel == entry.courseCode ? scheme.primary : null,
        onTap: () => _open(context, entry.courseCode),
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  entry.courseCode,
                  style: TextStyle(
                    fontSize: 14.5,
                    fontWeight: FontWeight.w700,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(width: 8),
                CourseRecordBadge(
                  record: _record,
                  courseCode: entry.courseCode,
                ),
                const Spacer(),
                if (poolLabel != null) ...[
                  _pill(context, poolLabel, scheme.secondary),
                  const SizedBox(width: 6),
                ],
                _pill(context, credits, scheme.primary),
              ],
            ),
            if (entry.title.isNotEmpty) ...[
              const SizedBox(height: 5),
              Text(
                entry.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13.5,
                  color: scheme.onSurface.withValues(alpha: 0.85),
                ),
              ),
            ],
            if (_mentions[entry.courseCode] case final mention?) ...[
              const SizedBox(height: 5),
              Text(
                'Covers: $mention',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 8),
            offeringBadge,
          ],
        ),
      ),
    );
  }
}
