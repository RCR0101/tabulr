import 'common/section_actions.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollCacheExtent;
import '../screens/course_screen.dart';
import '../models/academic_record.dart';
import '../models/course.dart';
import '../models/timetable.dart';
import 'common/course_record_badge.dart';
import 'section_preview.dart';
import 'timetable/course_palette.dart';
import '../utils/course_utils.dart';
import '../utils/datetime_utils.dart';
import '../services/ui/responsive_service.dart';
import '../services/data/campus_service.dart';
import '../services/core/clash_detector.dart';
import '../utils/design_constants.dart';
import 'week_print.dart';

class CourseListWidget extends StatelessWidget {
  final List<Course> courses;
  final List<SelectedSection> selectedSections;
  final Function(String courseCode, String sectionId, bool isSelected)
  onSectionToggle;
  final bool showOnlySelected;
  /// Compact heading for the dedicated Add or replace browser.
  final bool compactRail;

  /// Used to resolve [selectedSections] for exam checks; defaults to [courses].
  /// Elective browsers pass the full catalogue.
  final List<Course>? catalog;

  /// Marks courses the student has already taken. Empty by default, in which
  /// case nothing extra is drawn.
  final AcademicRecord record;

  /// Whether sections can be added from here. False with no timetable open.
  final bool selectable;

  /// By course code: the topic a search found, for courses not named for it.
  final Map<String, String> covers;

  /// By course code: why it can't be taken, where these rows can't see that
  /// for themselves.
  final Map<String, String> blocked;

  /// Shortlisted course codes. The star only shows with [onShortlist].
  final Set<String> shortlist;
  final void Function(String courseCode)? onShortlist;

  /// The editor's "allow section clashes" bypass: a clash no longer disables
  /// Add, but its reason still shows.
  final bool allowSectionClash;

  /// Hours the student wants free, as 'M 3'. Only a warning: Add still works.
  final Set<String> avoid;

  /// What the host timetable counts in, which decides how a course offered both
  /// ways is shown. Null with no timetable open.
  final CreditBasis? creditBasis;

  CourseListWidget({
    super.key,
    required this.courses,
    required this.selectedSections,
    required this.onSectionToggle,
    this.showOnlySelected = false,
    this.compactRail = false,
    this.catalog,
    this.record = AcademicRecord.empty,
    this.selectable = true,
    this.covers = const {},
    this.blocked = const {},
    this.shortlist = const {},
    this.onShortlist,
    this.allowSectionClash = false,
    this.avoid = const {},
    this.creditBasis,
    this.whenEmpty,
    this.query = '',
  });

  /// What was searched for to get [courses].
  final String query;

  /// What to say when [courses] is empty, and a button that helps.
  final ({String title, String detail, String? action, VoidCallback? onAction})? whenEmpty;

  late final Set<String> _selectedKeys = {
    for (final s in selectedSections) '${s.courseCode}|${s.sectionId}',
  };

  /// The section already chosen for each course-and-component, keyed
  /// `"CS F111|SectionType.L"`. The id is what the row it blocks offers to
  /// switch out.
  late final Map<String, String> _selectedTypeKeys = {
    for (final s in selectedSections)
      '${s.courseCode}|${s.section.type}': s.sectionId,
  };

  // Built once per widget, because clash checks run for every visible row.
  late final Map<String, Course> _courseIndex = {
    for (final c in catalog ?? courses) c.courseCode: c,
  };

  late final List<Course> _selectedCourses =
      {
        for (final s in selectedSections) s.courseCode,
      }.map((code) => _courseIndex[code]).whereType<Course>().toList();

  late final Set<String> _selectedCodes = {
    for (final s in selectedSections) s.courseCode,
  };

  /// Selected sections indexed by `(DayOfWeek, hour)` so clash checks run in
  /// O(slots) per section instead of scanning [selectedSections] on every row.
  late final Map<DayOfWeek, Map<int, List<SelectedSection>>> _occupiedSlots =
      () {
    final map = <DayOfWeek, Map<int, List<SelectedSection>>>{};
    for (final s in selectedSections) {
      for (final entry in s.section.schedule) {
        for (final day in entry.days) {
          final hours = map[day] ??= <int, List<SelectedSection>>{};
          for (final hour in entry.hours) {
            (hours[hour] ??= <SelectedSection>[]).add(s);
          }
        }
      }
    }
    return map;
  }();

  bool _isSectionSelected(String courseCode, String sectionId) {
    return _selectedKeys.contains('$courseCode|$sectionId');
  }

  String? _sectionTakenForType(String courseCode, SectionType type) {
    return _selectedTypeKeys['$courseCode|$type'];
  }

  /// Whether [section] overlaps any slot occupied by a section other than
  /// [courseCode]'s own components of the same type.
  bool _hasSectionConflict(Section section, String courseCode) {
    if (_occupiedSlots.isEmpty) return false;
    for (final entry in section.schedule) {
      for (final day in entry.days) {
        final daySlots = _occupiedSlots[day];
        if (daySlots == null) continue;
        for (final hour in entry.hours) {
          final hits = daySlots[hour];
          if (hits == null) continue;
          for (final s in hits) {
            if (s.courseCode != courseCode || s.section.type != section.type) {
              return true;
            }
          }
        }
      }
    }
    return false;
  }

  /// Returns a human-readable conflict description for this specific section,
  /// or null if no conflict.
  String? _getSectionConflict(Section section, String courseCode) {
    if (_occupiedSlots.isEmpty) return null;
    // A course's other components still count; only the one this row would
    // replace is left out.
    for (final entry in section.schedule) {
      for (final day in entry.days) {
        final daySlots = _occupiedSlots[day];
        if (daySlots == null) continue;
        for (final hour in entry.hours) {
          for (final s in daySlots[hour] ?? const <SelectedSection>[]) {
            if (s.courseCode != courseCode || s.section.type != section.type) {
              final shared = [
                for (final h in entry.hours)
                  if (daySlots[h]?.contains(s) ?? false) h,
              ];
              return 'Clashes with ${s.courseCode} ${s.sectionId} (${TimeSlotInfo.getHourRangeName(shared)})';
            }
          }
        }
      }
    }
    return null;
  }

  /// The first hour of [section] the student wanted free, or null.
  String? _preferenceClash(Section section) {
    if (avoid.isEmpty) return null;
    for (final entry in section.schedule) {
      for (final day in entry.days) {
        for (final hour in entry.hours) {
          if (avoid.contains('${day.name} $hour')) {
            return 'Clashes with your week preferences (${day.name} ${TimeSlotInfo.getHourSlotName(hour)})';
          }
        }
      }
    }
    return null;
  }

  String? _coursePreferenceClash(Course course) {
    if (avoid.isEmpty || _selectedCodes.contains(course.courseCode)) return null;
    final sections = course.addableSections;
    final hit = sections.where((s) => _preferenceClash(s) != null).toList();
    if (hit.isEmpty) return null;
    for (final type in SectionType.values) {
      final all = sections.where((s) => s.type == type);
      if (all.isNotEmpty && all.every(hit.contains)) {
        return 'Every ${ClashDetector.getSectionTypeName(type).toLowerCase()} section clashes with your week preferences. You can still add it.';
      }
    }
    return '${hit.length} of ${sections.length} sections ${hit.length == 1 ? 'clashes' : 'clash'} with your week preferences';
  }

  String _getSelectedSectionsText(String courseCode) {
    final courseSections =
        selectedSections.where((s) => s.courseCode == courseCode).toList();

    if (courseSections.isEmpty) return '';

    final Map<SectionType, String> typeToSection = {};
    for (final section in courseSections) {
      typeToSection[section.section.type] = section.sectionId;
    }

    final List<String> parts = [];
    for (final type in [SectionType.L, SectionType.T, SectionType.P]) {
      if (typeToSection.containsKey(type)) {
        parts.add('${typeToSection[type]}');
      }
    }

    return parts.join(' ');
  }

  /// Check if a course clashes with already-selected courses (exam or schedule).
  List<String> _getCourseClashes(Course course) {
    if (selectedSections.isEmpty) return [];
    if (selectedSections.any((s) => s.courseCode == course.courseCode)) {
      return [];
    }

    final clashes = <String>[];

    if (course.midSemExam != null) {
      for (final selectedCourse in _selectedCourses) {
        if (selectedCourse.courseCode == course.courseCode) continue;
        if (selectedCourse.midSemExam != null &&
            ClashDetector.examDatesConflict(
              course.midSemExam!,
              selectedCourse.midSemExam!,
            )) {
          clashes.add('Midsem exam clashes with ${selectedCourse.courseCode}');
          break;
        }
      }
    }

    if (course.endSemExam != null) {
      for (final selectedCourse in _selectedCourses) {
        if (selectedCourse.courseCode == course.courseCode) continue;
        if (selectedCourse.endSemExam != null &&
            ClashDetector.examDatesConflict(
              course.endSemExam!,
              selectedCourse.endSemExam!,
            )) {
          clashes.add('Compre exam clashes with ${selectedCourse.courseCode}');
          break;
        }
      }
    }

    // Check each section type individually — are ALL sections of that type blocked?
    final sectionsByType = <SectionType, List<Section>>{};
    for (final section in course.sections) {
      sectionsByType.putIfAbsent(section.type, () => []).add(section);
    }

    for (final entry in sectionsByType.entries) {
      final type = entry.key;
      final sections = entry.value;
      final allBlocked = sections.every(
        (section) => _hasSectionConflict(section, course.courseCode),
      );
      if (allBlocked) {
        final typeName =
            type == SectionType.L
                ? 'lecture'
                : type == SectionType.P
                ? 'lab'
                : 'tutorial';
        clashes.add('Every $typeName section clashes with your timetable');
      }
    }

    return clashes;
  }

  List<_SectionState> _buildSectionStates(Course course) {
    return [
      for (final section in course.addableSections)
        () {
          final isSelected = _isSectionSelected(
            course.courseCode,
            section.sectionId,
          );
          return _SectionState(
            section: section,
            isSelected: isSelected,
            // Not a clash: this row replaces the section you already picked.
            switchesOut:
                isSelected
                    ? null
                    : _sectionTakenForType(course.courseCode, section.type),
            conflict:
                isSelected
                    ? null
                    : _getSectionConflict(section, course.courseCode),
            clashAllowed: allowSectionClash,
            preference: isSelected ? null : _preferenceClash(section),
          );
        }(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    List<Course> displayCourses;
    final palette = CoursePalette.forSections(context, selectedSections);

    if (showOnlySelected) {
      final selectedCodes = <String>{
        for (final s in selectedSections) s.courseCode,
      };
      displayCourses =
          courses
              .where((course) => selectedCodes.contains(course.courseCode))
              .toList();
    } else {
      displayCourses = courses;
    }

    if (displayCourses.isEmpty) {
      return Center(
        child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              showOnlySelected ? Icons.school_outlined : Icons.search_off,
              size: 64,
              color: AppDesign.muted(context),
            ),
            const SizedBox(height: 16),
            Text(
              showOnlySelected ? 'No courses selected' : whenEmpty?.title ?? 'No courses found',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 16, color: AppDesign.muted(context)),
            ),
            const SizedBox(height: 8),
            Text(
              showOnlySelected
                  ? 'Use Catalog to add courses'
                  : whenEmpty?.detail ?? 'Try adjusting your search criteria',
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 12, color: AppDesign.muted(context)),
            ),
            if (!showOnlySelected && whenEmpty?.onAction != null) ...[
              const SizedBox(height: 12),
              FilledButton.tonal(
                onPressed: whenEmpty!.onAction,
                child: Text(whenEmpty!.action!),
              ),
            ],
          ],
        ),
        ),
      );
    }

    return ListView.builder(
      // A new search starts at its first result.
      key: PageStorageKey(showOnlySelected ? 'plan-courses' : 'catalog-courses $query'),
      // Pre-build extra rows off-screen so fast wheel/trackpad scrolling
      // doesn't reveal blank gaps before items paint.
      scrollCacheExtent: ScrollCacheExtent.pixels(800),
      padding: ResponsiveService.getAdaptivePadding(
        context,
        EdgeInsets.fromLTRB(
          6,
          10,
          6,
          ResponsiveService.isMobile(context) ? 100 : 12,
        ),
      ),
      itemCount: displayCourses.length,
      itemBuilder: (context, index) {
        final course = displayCourses[index];
        final isSelectedCourse = _selectedCodes.contains(course.courseCode);
        var clashes = _getCourseClashes(course);
        if (clashes.isEmpty) {
          if (blocked[course.courseCode] case final reason?) clashes = [reason];
        }

        return _CourseCard(
          key: ValueKey('course-card-${course.courseCode}'),
          course: course,
          record: record,
          isSelectedCourse: isSelectedCourse,
          accent: isSelectedCourse ? palette.colorFor(course.courseCode) : null,
          rail: compactRail ? palette.previewColorFor(course.courseCode) : null,
          showOnlySelected: showOnlySelected,
          clashes: clashes,
          preference: clashes.isEmpty ? _coursePreferenceClash(course) : null,
          selectedSummary: _getSelectedSectionsText(course.courseCode),
          selectable: selectable,
          covers: covers[course.courseCode],
          shortlisted: shortlist.contains(course.courseCode),
          onShortlist:
              onShortlist == null
                  ? null
                  : () => onShortlist!(course.courseCode),
          selectedSections: selectedSections,
          buildSectionStates: () => _buildSectionStates(course),
          onToggle:
              (sectionId, isSelected) =>
                  onSectionToggle(course.courseCode, sectionId, isSelected),
          creditBasis: creditBasis,
          onPreview:
              (state) => _openPreview(context, course, state),
        );
      },
    );
  }

  /// The week with one section on it, for when no week is showing beside this.
  Future<void> _openPreview(
    BuildContext context,
    Course course,
    _SectionState state,
  ) async {
    final take = await showSectionPreview(
      context,
      preview: SectionPreview(course, state.section),
      selectedSections: selectedSections,
      courses: catalog ?? courses,
      status:
          state.conflict ??
          [
            'No class clashes',
            if (state.switchesOut case final out?) 'Replaces $out',
            if (state.preference case final why?) why,
          ].join('. '),
      clashes: state.conflict != null,
      action:
          '${state.switchesOut == null ? 'Add' : 'Switch to'} ${state.section.sectionId}',
      canTake: !state.blocked,
    );
    if (take) onSectionToggle(course.courseCode, state.section.sectionId, false);
  }
}

/// One section's state, resolved once by [CourseListWidget] so the card stays
/// presentational.
class _SectionState {
  const _SectionState({
    required this.section,
    required this.isSelected,
    required this.switchesOut,
    required this.conflict,
    this.clashAllowed = false,
    this.preference,
  });

  final Section section;
  final bool isSelected;

  /// The section this row would replace, or null for a plain Add.
  final String? switchesOut;

  /// The editor's section-clash bypass: a conflict informs but no longer
  /// blocks.
  final bool clashAllowed;

  /// Human-readable schedule collision with the current timetable, or null.
  final String? conflict;

  /// The hour here that the student wanted free, or null. Never blocks.
  final String? preference;

  bool get blocked => conflict != null && !clashAllowed;
}

/// A course, its details and its sections, one line each.
class _CourseCard extends StatefulWidget {
  const _CourseCard({
    super.key,
    required this.course,
    required this.record,
    required this.isSelectedCourse,
    required this.showOnlySelected,
    required this.clashes,
    this.preference,
    required this.selectedSummary,
    required this.selectable,
    this.covers,
    this.shortlisted = false,
    this.onShortlist,
    required this.selectedSections,
    required this.buildSectionStates,
    required this.onToggle,
    required this.onPreview,
    this.creditBasis,
    this.accent,
    this.rail,
  });

  final Course course;

  /// The course's colour on the week, once it is on the timetable.
  final Color? accent;
  final Color? rail;
  final AcademicRecord record;
  final bool isSelectedCourse;
  final bool showOnlySelected;
  final List<String> clashes;
  final String? preference;
  final String selectedSummary;
  final bool selectable;
  final String? covers;
  final bool shortlisted;
  final VoidCallback? onShortlist;
  /// The week so far, drawn behind each section's own hours.
  final List<SelectedSection> selectedSections;
  final List<_SectionState> Function() buildSectionStates;
  final void Function(String sectionId, bool isSelected) onToggle;
  final void Function(_SectionState state) onPreview;
  final CreditBasis? creditBasis;

  @override
  State<_CourseCard> createState() => _CourseCardState();
}

class _CourseCardState extends State<_CourseCard> {
  final _expansion = PageStorageBucket();
  bool _builtSections = false;
  bool _expanded = false;

  Course get course => widget.course;
  AcademicRecord get record => widget.record;
  bool get isSelectedCourse => widget.isSelectedCourse;
  bool get showOnlySelected => widget.showOnlySelected;
  List<String> get clashes => widget.clashes;
  String get selectedSummary => widget.selectedSummary;
  bool get selectable => widget.selectable;
  void Function(String sectionId, bool isSelected) get onToggle =>
      widget.onToggle;
  CreditBasis? get creditBasis => widget.creditBasis;

  /// The variant in force for this card: the one matching the timetable's
  /// basis, or the course's own when there is no timetable to answer to.
  CourseVariant get _variant =>
      (creditBasis == null ? null : course.variantOn(creditBasis!)) ??
      course.variants.first;

  /// Whether to show the com cod: only when the course is printed more than one
  /// way.
  bool get _showsComCode => course.hasVariantChoice && _variant.comCode > 0;

  bool get _hasClashes => clashes.isNotEmpty;
  bool get _highlight => isSelectedCourse && !showOnlySelected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final accent = widget.accent ?? scheme.primary;

    // A tonal surface, so ink splashes show.
    final Color surface;
    final Color? outline;
    if (_hasClashes) {
      // Tinted with the error colour, since a duller grey is hard to tell apart
      // on some themes.
      surface = scheme.errorContainer.withValues(alpha: 0.22);
      outline = scheme.error.withValues(alpha: 0.5);
    } else if (_highlight) {
      surface = Color.alphaBlend(
        accent.withValues(alpha: 0.07),
        scheme.surfaceContainerLow,
      );
      outline = accent.withValues(alpha: 0.45);
    } else {
      surface = scheme.surfaceContainerLow;
      outline = scheme.outlineVariant.withValues(alpha: 0.5);
    }

    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    final sectionStates =
        _builtSections ? widget.buildSectionStates() : const <_SectionState>[];

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 10),
      child: Material(
        animationDuration: reduceMotion ? Duration.zero : AppDesign.motionFast,
        elevation: 0,
        color: surface,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: AppDesign.cardBorderRadius(context),
          side: BorderSide(color: outline),
        ),
        child: Theme(
          // The divider the ExpansionTile draws fights the card outline.
          data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
          // Outside the ExpansionTile, so it shows while collapsed.
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              PageStorage(bucket: _expansion, child: ExpansionTile(
                expansionAnimationStyle: AnimationStyle(
                  duration:
                      reduceMotion ? Duration.zero : AppDesign.motionStandard,
                  curve: AppDesign.curveStandard,
                  reverseDuration:
                      reduceMotion ? Duration.zero : AppDesign.motionFast,
                  reverseCurve: Curves.easeInCubic,
                ),
                onExpansionChanged: (expanded) {
                  setState(() {
                    _expanded = expanded;
                    if (expanded) _builtSections = true;
                  });
                },
                showTrailingIcon: false,
                tilePadding: widget.rail == null
                    ? const EdgeInsets.fromLTRB(16,10,5,10)
                    : const EdgeInsets.fromLTRB(10,3,5,3),
                childrenPadding: const EdgeInsets.only(bottom: 10),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                title: widget.rail == null ? _header(context) : Container(
                  padding: const EdgeInsets.only(left: 8),
                  decoration: BoxDecoration(border: Border(left: BorderSide(color: widget.rail!, width: 3))),
                  child: _header(context),
                ),
                subtitle: Padding(
                  padding: EdgeInsets.only(top: widget.rail == null ? 9 : 4, bottom: 4),
                  // The arrow sits under the info button, in one column.
                  child: Row(
                    children: [
                      Expanded(child: _metadata(context)),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: AnimatedRotation(
                          turns: _expanded ? 0.5 : 0,
                          duration: reduceMotion
                              ? Duration.zero
                              : AppDesign.motionStandard,
                          child: Icon(
                            Icons.expand_more_rounded,
                            color: Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                children: [
                  // Pointing needs no telling; a tap does.
                  if (selectable &&
                      SectionPreviewScope.maybeOf(context) == null &&
                      sectionStates.any(_canPreview))
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                      child: Text(
                        'Tap a section to see it on your week',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppDesign.muted(context),
                        ),
                      ),
                    ),
                  if (sectionStates.isNotEmpty)
                    ValueListenableBuilder(
                      valueListenable: SectionPins.current,
                      builder: (_, pins, _) => Column(children: [
                        for (final pinned in [true, false])
                          for (final state in sectionStates)
                            if (pins.contains('${course.courseCode} ${state.section.sectionId}') == pinned)
                    SectionPreviewTarget(
                      key: ValueKey('section-${state.section.sectionId}'),
                      preview:
                          _canPreview(state)
                              ? SectionPreview(course, state.section)
                              : null,
                      onOpen: selectable ? () => widget.onPreview(state) : null,
                      child: _sectionRow(context, state),
                    ),
                      ]),
                    ),
                ],
              )),
              if (_hasClashes)
                _clashFooter(context, clashes.join(' · '), scheme.error,
                    scheme.errorContainer.withValues(alpha: 0.3))
              else if (widget.preference case final why?)
                _clashFooter(context, why, scheme.onSurface,
                    AppDesign.warning(context).withValues(alpha: 0.14),
                    icon: AppDesign.warning(context)),
            ],
          ),
        ),
      ),
    );
  }

  static bool _canPreview(_SectionState state) =>
      !state.isSelected && !state.section.isUnscheduled;

  Widget _header(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      course.courseCode,
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.1,
                        color:
                            _hasClashes
                                ? scheme.onSurfaceVariant
                                : widget.accent ?? scheme.onSurface,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  if (_hasClashes) ...[
                    const SizedBox(width: 8),
                    // A word as well as a colour, for colour-blind users.
                    _pill(context, "Can't take", scheme.error, filled: true),
                  ],
                  if (_highlight && selectedSummary.isEmpty) ...[
                    const SizedBox(width: 8),
                    _pill(context, 'Added', scheme.primary, filled: true),
                  ],
                ],
              ),
              if (course.courseTitle.isNotEmpty &&
                  course.courseTitle != course.courseCode)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    course.courseTitle,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.35,
                      color: scheme.onSurface.withValues(alpha: 0.75),
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              if (widget.covers case final covers?)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Covers: $covers',
                    style: TextStyle(
                      fontSize: 12.5,
                      color: scheme.onSurfaceVariant,
                    ),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        CourseRecordBadge(record: record, courseCode: course.courseCode),
        if (widget.onShortlist case final toggle?)
          IconButton(
            onPressed: toggle,
            icon: Icon(
              widget.shortlisted
                  ? Icons.star_rounded
                  : Icons.star_outline_rounded,
              size: 20,
            ),
            tooltip:
                widget.shortlisted ? 'Remove from shortlist' : 'Shortlist',
            visualDensity: VisualDensity.compact,
            color:
                widget.shortlisted ? scheme.primary : scheme.onSurfaceVariant,
          ),
        IconButton(
          onPressed: () => CourseScreen.open(
            context,
            course.courseCode,
            accent: widget.accent,
          ),
          icon: const Icon(Icons.info_outline_rounded, size: 18),
          tooltip: 'About ${course.courseCode}',
          style: IconButton.styleFrom(
            minimumSize: const Size(40, 32),
            padding: EdgeInsets.zero,
            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          ),
          color: scheme.onSurfaceVariant,
        ),
      ],
    );
  }

  /// One wrapped row of facts, replacing five labelled sentences.
  Widget _metadata(BuildContext context) {
    final ic = CourseUtils.getInstructorInCharge(course);

    // The start time, since "MS2" and "FN" mean nothing to a first-year.
    String examLabel(ExamSchedule e) {
      final slot = TimeSlotInfo.getTimeSlotName(
        e.timeSlot,
        campus: CampusService.campusId,
      );
      // Booklet slots come through as "9:30AM-11:00AM"; give the meridiem the
      // space it should have had.
      final start = slot
          .split('-')
          .first
          .trim()
          .replaceAllMapped(RegExp(r'(\d)(AM|PM)'), (m) => '${m[1]} ${m[2]}');
      final when = formatDayMonth(e.date);
      return start.isEmpty ? when : '$when, $start';
    }

    return Wrap(
      spacing: 16,
      runSpacing: 7,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        _fact(
          context,
          Icons.workspace_premium_outlined,
          _showsComCode
              ? '${_creditLabel(course, _variant)}  ·  com ${_variant.comCode}'
              : _creditLabel(course, _variant),
        ),
        if (course.midSemExam != null)
          _fact(
            context,
            Icons.event_outlined,
            'Midsem ${examLabel(course.midSemExam!)}',
          ),
        if (course.endSemExam != null)
          _fact(
            context,
            Icons.event_available_outlined,
            'Compre ${examLabel(course.endSemExam!)}',
          ),
        // Projects never have any.
        if (course.sections.isEmpty && !course.isProject)
          _fact(context, Icons.event_busy_outlined, 'No sections listed'),
        // Last because it is the widest.
        if (ic.isNotEmpty)
          _fact(context, Icons.person_outline, 'In-Charge: $ic', wide: true),
        if (selectedSummary.isNotEmpty)
          _fact(
            context,
            Icons.check_circle_outline,
            'Selected: $selectedSummary',
            wide: true,
            color: Theme.of(context).colorScheme.primary,
          ),
      ],
    );
  }

  /// "4U · 3L 1P": units first, then the parts that aren't zero. Courses stated
  /// only in contact hours show those.
  static String _creditLabel(Course course, CourseVariant variant) {
    if (variant.isInHours) return '${wholeOrDecimal(variant.creditHours)} credit hours';
    final parts = <String>[
      if (course.lectureCredits > 0) '${wholeOrDecimal(course.lectureCredits)}L',
      if (course.practicalCredits > 0) '${wholeOrDecimal(course.practicalCredits)}P',
    ];
    final units = '${wholeOrDecimal(variant.credits)}U';
    return parts.isEmpty ? units : '$units · ${parts.join(' ')}';
  }

  Widget _fact(
    BuildContext context,
    IconData icon,
    String text, {
    bool wide = false,
    Color? color,
  }) {
    final tint =
        color ??
        Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.68);
    return ConstrainedBox(
      // A wide fact takes the whole row, so names wrap instead of being cut
      // off.
      constraints: BoxConstraints(maxWidth: wide ? double.infinity : 240),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 1),
            child: Icon(icon, size: 14, color: tint),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 12,
                height: 1.35,
                color: tint,
                fontWeight: color == null ? FontWeight.w400 : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _pill(
    BuildContext context,
    String text,
    Color color, {
    bool filled = false,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: filled ? 0.16 : 0.09),
        borderRadius: AppDesign.innerBorderRadius(context),
        border: Border.all(color: color.withValues(alpha: 0.35)),
      ),
      child: Text(
        text,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  /// Keep the time range intact when the thumbnail and action cannot fit.
  Widget _sectionRow(BuildContext context, _SectionState state) {
    final scheme = Theme.of(context).colorScheme;
    final section = state.section;
    final dimmed = state.blocked && !state.isSelected;

    // Every row keeps a filled surface, so an unavailable one looks deliberate.
    final Color rowColor;
    final Color rowBorder;
    if (state.isSelected) {
      rowColor = scheme.primary.withValues(alpha: 0.13);
      rowBorder = scheme.primary.withValues(alpha: 0.45);
    } else if (state.conflict != null) {
      rowColor = scheme.errorContainer.withValues(alpha: 0.28);
      rowBorder = scheme.error.withValues(alpha: 0.28);
    } else if (state.switchesOut != null) {
      rowColor = scheme.surfaceContainerHighest.withValues(alpha: 0.55);
      rowBorder = scheme.outlineVariant.withValues(alpha: 0.5);
    } else {
      rowColor = scheme.surfaceContainerLowest.withValues(alpha: 0.7);
      rowBorder = scheme.outlineVariant.withValues(alpha: 0.45);
    }

    // Text stays legible even when the row is unavailable.
    final textColor =
        dimmed ? scheme.onSurface.withValues(alpha: 0.7) : scheme.onSurface;

    final reduceMotion = MediaQuery.disableAnimationsOf(context);

    return AnimatedContainer(
      duration: reduceMotion ? Duration.zero : AppDesign.motionFast,
      curve: AppDesign.curveStandard,
      margin: const EdgeInsets.fromLTRB(12, 4, 12, 4),
      padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
      constraints: BoxConstraints(
        minHeight: ResponsiveService.getTouchTargetSize(context),
      ),
      decoration: BoxDecoration(
        color: rowColor,
        borderRadius: AppDesign.cardBorderRadius(context),
        border: Border.all(color: rowBorder),
      ),
      child: LayoutBuilder(builder: (context, constraints) {
        final compact = constraints.maxWidth < 335 * MediaQuery.textScalerOf(context).scale(12) / 12;
        final time = Text(
          section.isUnscheduled
              ? 'No class times listed, so clashes can’t be checked'
              : TimeSlotInfo.compactSchedule(section.schedule),
          style: TextStyle(fontSize: 12, color: textColor.withValues(alpha: .85)),
        );
        final details = Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  section.sectionId,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: textColor,
                  ),
                ),
                if (compact) const Spacer() else ...[
                  const SizedBox(width: 8),
                  Expanded(child: time),
                ],
                SectionPinButton(course.courseCode, section.sectionId),
                if (compact && selectable) _action(context, state),
              ],
            ),
            if (compact) time,
            SectionFacts(section, style: TextStyle(
              fontSize: 11.5, height: 1.4, color: textColor.withValues(alpha: .75),
            )),
            // A clash and "you already chose" read differently.
            if (state.conflict != null)
              _reason(
                context,
                Icons.error_outline,
                state.conflict!,
                scheme.error,
              )
            else if (state.switchesOut != null)
              _reason(
                context,
                Icons.swap_horiz,
                'Replaces ${state.switchesOut} on your timetable',
                scheme.onSurface.withValues(alpha: 0.55),
              ),
            if (state.conflict == null && state.preference != null)
              _reason(
                context,
                Icons.warning_amber_rounded,
                state.preference!,
                scheme.onSurface,
                iconColor: AppDesign.warning(context),
              ),
          ],
        );
        if (compact) return details;
        return Row(
          children: [
            if (!section.isUnscheduled) ...[
              // The words beside it say the same, so it is silent.
              WeekPrint(
                sections: widget.selectedSections,
                candidates: [
                  SelectedSection(
                    courseCode: course.courseCode,
                    sectionId: section.sectionId,
                    section: section,
                  ),
                ],
                tile: const Size(8, 5),
                semanticLabel: '',
              ),
              const SizedBox(width: 12),
            ],
            Expanded(child: details),
            if (selectable) ...[
              const SizedBox(width: 8),
              _action(context, state),
            ],
          ],
        );
      }),
    );
  }

  Widget _reason(
    BuildContext context,
    IconData icon,
    String text,
    Color color, {
    Color? iconColor,
  }) {
    return Padding(
      padding: const EdgeInsets.only(top: 5),
      child: Row(
        children: [
          Icon(icon, size: 12, color: iconColor ?? color),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              text,
              style: TextStyle(fontSize: 11, height: 1.3, color: color),
            ),
          ),
        ],
      ),
    );
  }

  Widget _action(BuildContext context, _SectionState state) {
    final scheme = Theme.of(context).colorScheme;
    final enabled = !state.blocked || state.isSelected;
    final color = state.isSelected ? scheme.error : scheme.primary;

    // Looks the same everywhere; a finger gets the full height to aim at.
    final touch = ResponsiveService.isMobile(context);
    return SizedBox(
      height: touch ? null : 30,
      child: TextButton(
        onPressed:
            enabled
                ? () => onToggle(state.section.sectionId, state.isSelected)
                : null,
        style: TextButton.styleFrom(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          minimumSize: touch ? const Size(0, 34) : Size.zero,
          tapTargetSize: touch ? MaterialTapTargetSize.padded : MaterialTapTargetSize.shrinkWrap,
          backgroundColor:
              enabled ? color.withValues(alpha: 0.11) : Colors.transparent,
          shape: RoundedRectangleBorder(borderRadius: AppDesign.buttonBorderRadius(context)),
        ),
        child: Text(
          state.isSelected
              ? 'Remove'
              : state.switchesOut != null
              ? 'Switch'
              : 'Add',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: enabled ? color : AppDesign.muted(context),
          ),
        ),
      ),
    );
  }

  Widget _clashFooter(BuildContext context, String text, Color color, Color fill, {Color? icon}) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(12, 2, 12, 10),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: AppDesign.cardBorderRadius(context),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.warning_amber_rounded, size: 14, color: icon ?? color),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              text,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.35,
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
