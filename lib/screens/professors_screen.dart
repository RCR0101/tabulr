import '../widgets/common/hover_nudge.dart';
import '../services/core/plan_journal.dart';
import 'dart:async';

import '../widgets/common/accent_panel.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;

import '../models/course_history.dart';
import '../models/timetable_selection_link.dart';
import '../services/data/campus_service.dart';
import '../services/data/course_history_service.dart';
import '../services/data/courses_master_service.dart';
import '../services/data/professor_service.dart';
import '../services/ui/responsive_service.dart';
import '../services/ui/toast_service.dart';
import '../widgets/tutorial_service.dart';
import '../utils/debouncer.dart';
import '../utils/design_constants.dart';
import '../utils/name_utils.dart';
import '../utils/page_info_helper.dart';
import '../widgets/campus_selector_widget.dart';
import '../widgets/common/app_dropdown.dart';
import '../widgets/common/app_search_field.dart';
import '../widgets/common/empty_state_widget.dart';
import '../widgets/common/shimmer_loading.dart';
import '../widgets/common/tabulr_surface.dart';
import '../widgets/details_panel.dart';
import 'person_screen.dart';
import '../widgets/common/sideways_row.dart';

enum _Sort {
  name('Name A–Z'),
  nameDesc('Name Z–A'),
  chamber('Chamber');

  const _Sort(this.label);
  final String label;
}

/// Someone in the directory, on record as teaching here, or both.
class _Person {
  _Person(this.name, {this.listed, this.record, required String? currentTerm}) {
    final record = this.record;
    if (record == null) return;
    String nameOf(List<String> codes) =>
        courseTitleOf(codes.first) ?? CrossListing.label(codes);
    teaching = [
      for (final codes in CrossListing.group(
        record.coursesByTerm[currentTerm] ?? const [],
        courseTitleOf,
      ))
        nameOf(codes),
    ];
    _search =
        [
          for (final code in record.courses)
            '$code ${courseTitleOf(code) ?? ''}',
        ].join('\n').toLowerCase();
  }

  final String name;
  final Professor? listed;
  final InstructorTimeline? record;
  List<String> teaching = const [];
  String _search = '';

  String? get chamber =>
      listed == null || listed!.chamber == 'Unavailable'
          ? null
          : listed!.chamber;

  late final String sortName = name.toLowerCase().replaceFirst(
    RegExp(r'^(dr|prof|mr|ms|mrs)\b\.?\s*'),
    '',
  );

  bool matches(String query) =>
      name.toLowerCase().contains(query) ||
      (chamber?.toLowerCase().contains(query) ?? false) ||
      titleMatches(_search, query);
}

enum _Show {
  chamber('Has a chamber'),
  teaching('Teaching this semester'),
  everyone('Everyone');

  const _Show(this.label);
  final String label;

  bool includes(_Person p) => switch (this) {
    chamber => p.chamber != null,
    teaching => p.teaching.isNotEmpty,
    everyone => true,
  };
}

class ProfessorsScreen extends StatefulWidget {
  /// Set when opened from the editor, so a person's sections can be added.
  final TimetableSelectionLink? selectionLink;

  const ProfessorsScreen({super.key, this.selectionLink});

  @override
  State<ProfessorsScreen> createState() => _ProfessorsScreenState();
}

class _ProfessorsScreenState extends State<ProfessorsScreen> {
  final _directory = ProfessorService();
  final _history = CourseHistoryService();
  late final Listenable _data = Listenable.merge([_directory, _history]);
  final _searchController = TextEditingController();
  final _searchFocusNode = FocusNode();
  final _searchDebounce = Debouncer(
    duration: const Duration(milliseconds: 250),
  );

  List<_Person> _people = const [];
  final _favorites = <String>{};
  bool _onlyFavorites = false;

  Future<void> _loadFavorites() async {
    final store = StudentStore.current();
    final names = await store.list('faculty');
    if (mounted && store.scope == StudentStore.current().scope) {
      setState(() {
        _favorites
          ..clear()
          ..addAll(names);
        _onlyFavorites = false;
      });
    }
  }

  String _query = '';
  _Show _show = _Show.chamber;

  /// The choices that have anyone in them. Only Hyderabad lists chambers, and
  /// nobody is teaching before a semester's timetable is out.
  List<_Show> get _choices => [
    for (final s in _Show.values)
      if (s == _Show.everyone || _people.any(s.includes)) s,
  ];

  _Show get _showing => _choices.contains(_show) ? _show : _choices.first;
  _Sort _sort = _Sort.name;

  /// Who is open in the side panel.
  String? _open;

  StreamSubscription<Campus>? _campusSub;

  @override
  void initState() {
    super.initState();
    _loadFavorites();
    _people = _gather();
    _data.addListener(_onData);
    _load();
    // Any page can switch campus, not only the selector here.
    _campusSub = CampusService.campusChangeStream.listen((_) {
      _loadFavorites();
      setState(() => _open = null);
      _load();
    });
    _searchController.addListener(() {
      _searchDebounce.run(() {
        if (!mounted) return;
        setState(() => _query = _searchController.text.trim().toLowerCase());
      });
    });
  }

  @override
  void dispose() {
    _campusSub?.cancel();
    _data.removeListener(_onData);
    _searchDebounce.dispose();
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  void _onData() {
    if (mounted) setState(() => _people = _gather());
  }

  Future<void> _load() async {
    await Future.wait([
      _directory.loadProfessors(),
      _history.load(),
      // Course names; without them people are still listed, by code.
      CoursesMasterService().loadForCampus().catchError((_) {}),
    ]);
    _onData();
  }

  /// The directory only covers Hyderabad, and nobody who has left, so everyone
  /// on record as teaching here is added to it.
  List<_Person> _gather() {
    final history = _history.history;
    final taught = {for (final i in history.instructors) personKey(i.name): i};
    return [
      for (final p in _directory.cachedProfessors)
        _Person(
          p.name,
          listed: p,
          record: taught.remove(history.keyOf(p.name)),
          currentTerm: history.currentTerm,
        ),
      for (final i in taught.values)
        _Person(i.displayName, record: i, currentTerm: history.currentTerm),
    ];
  }

  List<_Person> get _visible {
    final showing = _showing;
    final list = [
      for (final p in _people)
        if ((_onlyFavorites
                ? _favorites.contains(p.name)
                : showing.includes(p)) &&
            (_query.isEmpty || p.matches(_query)))
          p,
    ];
    int byName(_Person a, _Person b) => a.sortName.compareTo(b.sortName);
    list.sort(switch (_sort) {
      _Sort.name => byName,
      _Sort.nameDesc => (a, b) => byName(b, a),
      // Nobody without a chamber comes first.
      _Sort.chamber => (a, b) {
        final c = (a.chamber ?? '~').toLowerCase().compareTo(
          (b.chamber ?? '~').toLowerCase(),
        );
        return c != 0 ? c : byName(a, b);
      },
    });
    return list;
  }

  void _openPerson(BuildContext card, _Person person) {
    if (DetailsPanel.fits(card)) {
      setState(() => _open = person.name);
    } else {
      PersonScreen.open(card, person.name, selectionLink: widget.selectionLink);
    }
  }

  void _clearSearch() {
    _searchController.clear();
    _searchFocusNode.unfocus();
    setState(() => _query = '');
  }

  @override
  Widget build(BuildContext context) {
    final open = _open;
    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        title: 'Faculty',
        actions: [
          PageInfoHelper.infoButton(
            context,
            PageInfoHelper.profChambers,
            key: TutorialKeys.infoProfChambers,
          ),
          // A phone has no room beside the title: the campus sits with the
          // filters there, and pulling down refreshes.
          if (!ResponsiveService.isMobile(context)) ...[
            _campusSelector(),
            const SizedBox(width: 4),
            if (kIsWeb)
              IconButton(
                onPressed:
                    () =>
                        Future.wait([_directory.refresh(), _history.refresh()]),
                icon: const Icon(Icons.refresh),
                tooltip: 'Refresh',
              ),
          ],
        ],
      ),
      body: DetailsPanel.beside(
        Center(
          child: ConstrainedBox(
            constraints: AppDesign.listBounds,
            child: _list(context),
          ),
        ),
        open == null
            ? null
            : DetailsPanel.person(
              open,
              key: ValueKey(open),
              selectionLink: widget.selectionLink,
              onClose: () => setState(() => _open = null),
            ),
      ),
    );
  }

  Widget _list(BuildContext context) {
    // Without the chambers, the list would open on the wrong choice and jump.
    final loading =
        _directory.cachedProfessors.isEmpty && _directory.isLoading ||
        _people.isEmpty && _history.isLoading;
    final people = _visible;
    final hidden =
        _query.isEmpty
            ? 0
            : _people.where((p) => p.matches(_query)).length - people.length;
    return RefreshIndicator(
      onRefresh: _load,
      child: CustomScrollView(
        scrollCacheExtent: ScrollCacheExtent.pixels(800),
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          SliverToBoxAdapter(child: _controls(context, people.length, hidden)),
          if (loading)
            const SliverToBoxAdapter(child: CourseListSkeleton(count: 5))
          else if (people.isEmpty)
            SliverFillRemaining(hasScrollBody: false, child: _empty())
          else
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              sliver: SliverList.separated(
                itemCount: people.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (context, i) => _card(context, people[i]),
              ),
            ),
        ],
      ),
    );
  }

  Widget _campusSelector() => CampusSelectorWidget(
    onCampusChanged: (campus) {
      ToastService.showInfo(
        'Switched to ${CampusService.getCampusDisplayName(campus)} campus',
      );
    },
  );

  /// [hidden] is how many more match the search, outside the choice made.
  Widget _controls(BuildContext context, int count, int hidden) {
    final mobile = ResponsiveService.isMobile(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          LayoutBuilder(
            builder: (context, box) {
              final narrow =
                  box.maxWidth <
                  460 * MediaQuery.textScalerOf(context).scale(14) / 14;
              final search = Semantics(
                label: 'Search faculty',
                textField: true,
                child: AppSearchField(
                  controller: _searchController,
                  focusNode: _searchFocusNode,
                  hint:
                      narrow
                          ? 'Name, code, room'
                          : 'Search by name, chamber, or a course they teach…',
                  onSubmitted: (_) => _searchFocusNode.unfocus(),
                  onClear: () {
                    _searchController.clear();
                    setState(() => _query = '');
                  },
                ),
              );
              final sort = AppDropdown<_Sort>(
                value: _sort,
                width: narrow ? box.maxWidth : 150,
                height: 44,
                isExpanded: true,
                items: [
                  for (final s in _Sort.values)
                    DropdownMenuItem(value: s, child: Text(s.label)),
                ],
                onChanged: (s) {
                  if (s != null) setState(() => _sort = s);
                },
              );
              return narrow
                  ? Column(spacing: 8, children: [search, sort])
                  : Row(spacing: 8, children: [Expanded(child: search), sort]);
            },
          ),
          const SizedBox(height: 10),
          SidewaysRow.of([
            // Everyone early: it is how to find someone the first choice leaves out.
            for (final s in const [
              _Show.chamber,
              _Show.everyone,
              _Show.teaching,
            ])
              if (_choices.contains(s))
                ChoiceChip(
                  label: Text(s.label),
                  selected: !_onlyFavorites && _showing == s,
                  showCheckmark: false,
                  onSelected:
                      (_) => setState(() {
                        _onlyFavorites = false;
                        _show = s;
                      }),
                ),
            FilterChip(
              selected: _onlyFavorites,
              label: const Text('Starred'),
              onSelected: (v) => setState(() => _onlyFavorites = v),
            ),
          ]),
          const SizedBox(height: 4),
          Wrap(
            spacing: 12,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (mobile) _campusSelector(),
              if (_directory.error == null || count > 0)
                Text(
                  '$count ${count == 1 ? 'person' : 'people'}',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              if (count > 0 && hidden > 0)
                TextButton(
                  onPressed: () => setState(() => _show = _Show.everyone),
                  child: Text('Show $hidden more'),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _empty() {
    final error = _directory.error;
    if (_people.isEmpty && error != null) {
      return EmptyStateWidget(
        icon: Icons.error_outline,
        title: 'Could not load Faculty',
        subtitle: error,
        actionLabel: 'Retry',
        actionIcon: Icons.refresh,
        onAction: _load,
      );
    }
    if (_people.isEmpty) {
      return EmptyStateWidget(
        icon: Icons.school_outlined,
        title: 'Nobody listed for ${CampusService.currentCampusDisplayName}',
        subtitle: 'Try another campus from the selector above.',
      );
    }
    return EmptyStateWidget(
      icon: Icons.search_off,
      title: 'Nobody matches',
      subtitle: 'Try a surname, a chamber, or a course code.',
      actionLabel:
          _showing == _Show.everyone ? 'Clear search' : 'Search everyone',
      onAction:
          _showing == _Show.everyone
              ? _clearSearch
              : () => setState(() => _show = _Show.everyone),
    );
  }

  Widget _card(BuildContext context, _Person person) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final listed = person.listed;
    final record = person.record;
    final teaching = person.teaching;
    final chamber = person.chamber;
    final line =
        teaching.isNotEmpty
            ? 'Teaching ${teaching.take(2).join(', ')}'
                '${teaching.length > 2 ? ' and ${teaching.length - 2} more' : ''}'
            : record != null
            ? 'Last taught in ${Terms.label(record.lastActiveTerm)}'
            : null;

    return TabulrSurface(
      borderColor: _open == person.name ? scheme.primary : null,
      onTap: () => _openPerson(context, person),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        child: LayoutBuilder(
          builder: (context, box) {
            final compact =
                box.maxWidth <
                480 * MediaQuery.textScalerOf(context).scale(14) / 14;
            final details = [
              if (chamber != null)
                Text(
                  chamber,
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              if (listed?.schedule.isNotEmpty ?? false)
                listed!.isCurrentlyOccupied()
                    ? Text('In class', style: TextStyle(color: scheme.error))
                    : Text(
                      'No class now',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
            ];
            return Row(
              crossAxisAlignment:
                  compact
                      ? CrossAxisAlignment.start
                      : CrossAxisAlignment.center,
              children: [
                IconButton(
                  tooltip:
                      _favorites.contains(person.name)
                          ? 'Unstar ${person.name}'
                          : 'Star ${person.name}',
                  icon: Icon(
                    _favorites.contains(person.name)
                        ? Icons.star
                        : Icons.star_outline,
                  ),
                  onPressed: () {
                    setState(() {
                      if (!_favorites.remove(person.name)) {
                        _favorites.add(person.name);
                      }
                    });
                    StudentStore.current().put('faculty', _favorites.toList());
                  },
                ),
                if (!compact) InitialAvatar(person.name),
                SizedBox(width: compact ? 4 : 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        person.name,
                        style: text.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (compact && details.isNotEmpty)
                        Wrap(spacing: 10, children: details),
                      if (line != null) ...[
                        const SizedBox(height: 4),
                        Text(
                          line,
                          style: text.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                if (!compact && details.isNotEmpty) ...[
                  const SizedBox(width: 12),
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: box.maxWidth * .35),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: details,
                    ),
                  ),
                ],
                const SizedBox(width: 8),
                HoverNudge(child: Icon(Icons.chevron_right, color: scheme.onSurfaceVariant)),
              ],
            );
          },
        ),
      ),
    );
  }
}
