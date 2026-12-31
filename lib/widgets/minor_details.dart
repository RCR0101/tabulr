import 'common/hover_nudge.dart';
import 'package:flutter/material.dart';

import '../models/academic_record.dart';
import '../models/minor_programme.dart';
import '../models/minor_progress.dart';
import '../utils/area_accent.dart';
import '../utils/design_constants.dart';
import 'common/app_action_row.dart';
import 'requirement_status.dart';

/// "3 core, 2 of your choice"
String minorShape(MinorProgramme minor) {
  final needed = minor.minCourses ?? minor.courseCount;
  final choose = minor.electiveCourses;
  return choose == null
      ? '$needed courses'
      : [
        '${minor.mandatoryCourses} core',
        if (choose > 0) '$choose of your choice',
      ].join(', ');
}

/// What is left, by name where there are only a few: "Machine Learning, 1 of
/// your choice".
String minorLeft(MinorProgramme minor, MinorProgress progress) {
  final core = <String>[];
  var choices = progress.choicesLeft;
  for (final (i, group) in minor.groups.indexed) {
    final remaining = progress.groups[i].remaining;
    if (remaining == 0) continue;
    if (group.isMandatory) {
      core.addAll([
        for (final c in group.courses)
          if (!progress.cleared.contains(c)) c.title.isEmpty ? c.code : c.title,
      ]);
    } else {
      choices += remaining;
    }
  }
  return [
    if (core.length > 2) '${core.length} core courses' else ...core,
    if (choices > 0) '$choices of your choice',
    if (progress.coursesLeft == 0 && progress.unitsLeft > 0)
      '${progress.unitsLeft} more unit${progress.unitsLeft == 1 ? '' : 's'}',
  ].join(', ');
}

/// One minor in the list: its name, and what is left or what it asks for.
class MinorRow extends StatelessWidget {
  const MinorRow({
    super.key,
    required this.minor,
    required this.progress,
    required this.inDegree,
    required this.selected,
    required this.onTap,
  });

  final MinorProgramme minor;
  final MinorProgress progress;

  /// How many of its courses the student's degree already has.
  final int inDegree;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = AreaAccent.of(context);
    final started = progress.cleared.isNotEmpty;
    final left = progress.coursesLeft;
    final done = started && progress.meetsCoursework;
    final radius = AppDesign.innerBorderRadius(context);
    return Material(
      color: selected ? accent.withValues(alpha: 0.13) : Colors.transparent,
      borderRadius: radius,
      child: AppActionRow(
        selected: selected,
        onTap: onTap,
        borderRadius: radius,
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 3,
          children: [
            Row(
              spacing: 12,
              children: [
                Expanded(
                  child: Text(
                    minor.name,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                if (started) MinorTiles(progress),
              ],
            ),
            Text(
              done
                  ? 'All courses done'
                  : started
                  ? '${left == 0 ? '' : '$left to go: '}${minorLeft(minor, progress)}'
                  : [
                    minorShape(minor),
                    if (inDegree > 0) '$inDegree in your degree',
                  ].join('  ·  '),
              style: theme.textTheme.bodySmall?.copyWith(
                color:
                    done ? AppDesign.success(context) : scheme.onSurfaceVariant,
                fontWeight: done ? FontWeight.w700 : null,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A tile per course the minor needs, solid once one counts. Silent: the words
/// beside it say the same.
class MinorTiles extends StatelessWidget {
  const MinorTiles(this.progress, {super.key});

  final MinorProgress progress;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 3,
      children: [
        for (var i = 0; i < progress.requiredCourses; i++)
          Container(
            width: 14,
            height: 8,
            decoration: BoxDecoration(
              color:
                  i < progress.countedCourses
                      ? AreaAccent.of(context)
                      : Theme.of(
                        context,
                      ).colorScheme.onSurface.withValues(alpha: 0.12),
              borderRadius: AppDesign.borderRadiusXs,
            ),
          ),
      ],
    ),
  );
}

/// One minor in full: what is still to take, what is done, and whether it will
/// count. Fills a page on a phone and the side panel elsewhere.
class MinorDetails extends StatefulWidget {
  const MinorDetails({
    super.key,
    required this.minor,
    required this.progress,
    required this.record,
    required this.degreeCodes,
    required this.onOpenCourse,
    this.running,
    this.addAction,
  });

  final MinorProgramme minor;
  final MinorProgress progress;
  final AcademicRecord record;

  /// The student's compulsory courses, normalized. Null when their branch isn't
  /// known, which leaves the limit on them unchecked.
  final Set<String>? degreeCodes;
  final ValueChanged<String> onOpenCourse;

  /// Courses running this semester, normalized. Null when that isn't known.
  final Set<String>? running;

  /// Adds a course to the open timetable; null for one not running now.
  final VoidCallback? Function(MinorCourse course)? addAction;

  @override
  State<MinorDetails> createState() => _MinorDetailsState();
}

class _MinorDetailsState extends State<MinorDetails> {
  /// Groups showing every course, by index.
  final Set<int> _whole = {};

  MinorProgramme get minor => widget.minor;
  MinorProgress get progress => widget.progress;

  bool _has(Set<String>? codes, MinorCourse course) =>
      codes != null &&
      course.codes.any((c) => codes.contains(AcademicRecord.normalizeCode(c)));

  /// Compulsory in the degree, and past what a minor may take from there.
  bool _wontCount(MinorCourse course) =>
      progress.uncounted.contains(course) ||
      !progress.cleared.contains(course) &&
          progress.compulsoryLimitReached &&
          _has(widget.degreeCodes, course);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.colorScheme.onSurfaceVariant;
    final started = progress.cleared.isNotEmpty;
    final left = progress.coursesLeft;
    final headline =
        progress.meetsCoursework
            ? 'All courses done'
            : left == 0
            ? '${progress.unitsLeft} units to go'
            : left == 1
            ? 'One course to go'
            : '$left courses to go';
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
      children: [
        if (started) ...[
          Text(minor.name, style: theme.textTheme.titleSmall),
          const SizedBox(height: 2),
        ],
        Text(
          started ? headline : minor.name,
          style: theme.textTheme.headlineSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          [
            minorShape(minor),
            if (minor.minUnits case final units?) '$units units',
          ].join(', '),
          style: theme.textTheme.bodyMedium?.copyWith(color: quiet),
        ),
        if (minor.description.isNotEmpty) ...[
          const SizedBox(height: 10),
          Text(minor.description, style: theme.textTheme.bodyMedium),
        ],
        if (progress.uncounted.isNotEmpty) ...[
          const SizedBox(height: 12),
          _limitNote(context),
        ],
        for (final (i, _) in minor.groups.indexed) ..._group(context, i),
        if (progress.cleared.isNotEmpty) ...[
          _heading(
            context,
            'Done',
            '${progress.countedCourses} of ${progress.requiredCourses} count',
          ),
          _rows(context, progress.cleared),
        ],
        if (progress.hasStarted) ..._checks(context),
        const SizedBox(height: 20),
        Text(
          'From the BITS Bulletin 2025-26. Check the current one before you '
          'plan around it.',
          style: theme.textTheme.bodySmall?.copyWith(color: quiet),
        ),
      ],
    );
  }

  Widget _limitNote(BuildContext context) {
    final ink = RequirementBadge.color(context, RequirementState.remaining);
    final names = progress.uncounted
        .map((c) => c.title.isEmpty ? c.code : c.title)
        .join(' and ');
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: ink.withValues(alpha: 0.1),
        borderRadius: AppDesign.innerBorderRadius(context),
      ),
      child: Text(
        'Only ${MinorProgress.maxCompulsoryCourses} of your degree\'s '
        'compulsory courses (${MinorProgress.maxCompulsoryUnits} units) can '
        'count, so $names ${progress.uncounted.length == 1 ? "doesn't" : "don't"}.',
        style: Theme.of(context).textTheme.bodyMedium,
      ),
    );
  }

  Widget _heading(BuildContext context, String title, String note) {
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.only(top: 22, bottom: 8),
      child: Wrap(
        spacing: 10,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            title,
            style: text.titleMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          Text(
            note,
            style: text.bodyMedium?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  /// What a group still asks for, then the courses that would do.
  List<Widget> _group(BuildContext context, int index) {
    final group = minor.groups[index];
    final started = progress.groups.isNotEmpty;
    final remaining =
        started ? progress.groups[index].remaining : group.required ?? 0;
    final open = [
      for (final c in group.courses)
        if (!progress.cleared.contains(c)) c,
    ];
    if (open.isEmpty) return const [];

    // Free choices can come from any group that isn't compulsory.
    final choices =
        started
            ? progress.choicesLeft
            : group.required == null
            ? minor.electiveCourses ?? 0
            : 0;
    final pools = minor.groups.where((g) => !g.isMandatory).length;
    final wanted = remaining > 0 || choices > 0;
    final note = switch (remaining) {
      > 0 when group.isMandatory =>
        remaining == group.courses.length ? 'Take all $remaining' : 'Take $remaining more',
      > 0 when choices > 0 && group.required != null && pools == 1 =>
        'Choose ${remaining + choices}',
      > 0 => 'Choose $remaining',
      _ when choices > 0 =>
        pools > 1 ? 'Choose $choices across the lists' : 'Choose $choices',
      _ => 'Nothing more needed',
    };

    int rank(MinorCourse c) =>
        progress.failed.contains(c)
            ? 0
            : _wontCount(c)
            ? 3
            : _has(widget.running, c)
            ? 1
            : 2;
    final sorted = [
      for (var r = 0; r < 4; r++)
        for (final c in open)
          if (rank(c) == r) c,
    ];
    final few = wanted ? (group.isMandatory ? sorted.length : 5) : 0;
    // Two more would take the room the button does.
    final all = _whole.contains(index) || sorted.length <= few + 1 && wanted;
    final hidden = sorted.length - few;
    return [
      _heading(context, group.name, note),
      if (all || few > 0) _rows(context, all ? sorted : sorted.take(few)),
      if (!all)
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton(
            onPressed: () => setState(() => _whole.add(index)),
            child: Text(
              few == 0
                  ? 'See the other $hidden'
                  : 'Show $hidden more',
            ),
          ),
        ),
    ];
  }

  Widget _rows(BuildContext context, Iterable<MinorCourse> courses) {
    final line = Theme.of(context).colorScheme.outlineVariant;
    return Material(
      color: AppDesign.cardColor(context),
      borderRadius: AppDesign.cardBorderRadius(context),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (i, course) in courses.indexed) ...[
            if (i > 0)
              Divider(
                height: 1,
                indent: 14,
                endIndent: 14,
                color: line.withValues(alpha: 0.6),
              ),
            _course(context, course),
          ],
        ],
      ),
    );
  }

  Widget _course(BuildContext context, MinorCourse course) {
    final theme = Theme.of(context);
    final quiet = theme.colorScheme.onSurfaceVariant;
    final done = progress.cleared.contains(course);
    final retake = progress.failed.contains(course);
    final grade = course.codes.map(widget.record.gradeFor).nonNulls.firstOrNull;
    final add = done ? null : widget.addAction?.call(course);
    final small = theme.textTheme.bodySmall?.copyWith(color: quiet);
    return AppActionRow(
      onTap: () => widget.onOpenCourse(course.code),
      borderRadius: BorderRadius.zero,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      child: Row(
        spacing: 10,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 2,
              children: [
                Text(
                  course.title.isEmpty ? course.code : course.title,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                Text(
                  [
                    if (course.title.isNotEmpty) course.code,
                    // Any one of them counts.
                    if (course.alternatives.isNotEmpty)
                      'or ${course.alternatives.join(' or ')}',
                    if (course.units case final units?)
                      '$units unit${units == 1 ? '' : 's'}',
                  ].join('  ·  '),
                  style: small,
                ),
                if (_has(widget.degreeCodes, course))
                  Text(
                    _wontCount(course)
                        ? 'In your degree, over the limit'
                        : 'In your degree',
                    style: small?.copyWith(fontWeight: FontWeight.w600),
                  ),
                if (!done && add == null && _has(widget.running, course))
                  Text(
                    'Running this semester',
                    style: small?.copyWith(
                      color: AppDesign.success(context),
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ),
          if (retake)
            const RequirementBadge(
              'Retake',
              state: RequirementState.remaining,
            ),
          if (done && grade != null)
            Text(
              grade,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          if (add != null)
            FilledButton(onPressed: add, child: const Text('Pick a section'))
          else if (!done)
            HoverNudge(child: Icon(Icons.chevron_right_rounded, size: 20, color: quiet)),
        ],
      ),
    );
  }

  /// The Bulletin's other conditions, against this student's record.
  List<Widget> _checks(BuildContext context) {
    final cgpa = progress.cgpaInMinor;
    final units = progress.requiredUnits;
    return [
      _heading(context, 'Will it count?', ''),
      if (widget.degreeCodes == null)
        const RequirementRow(
          'From your compulsory courses',
          Text('Set your branch in Profile'),
        )
      else
        RequirementRow(
          'From your compulsory courses',
          RequirementBadge(
            '${progress.compulsory.length}, limit '
            '${MinorProgress.maxCompulsoryCourses}',
            state:
                progress.uncounted.isEmpty
                    ? RequirementState.met
                    : RequirementState.remaining,
          ),
        ),
      if (cgpa != null)
        RequirementRow(
          'CGPA in these courses',
          RequirementBadge(
            '${cgpa.toStringAsFixed(2)}, needs '
            '${MinorProgress.minimumCgpa.toStringAsFixed(2)}',
            state:
                progress.meetsCgpa == true
                    ? RequirementState.met
                    : RequirementState.remaining,
          ),
        ),
      if (units != null && progress.clearedUnits > 0)
        RequirementRow(
          'Units',
          Text(
            '${progress.unitsAreComplete ? '' : 'At least '}'
            '${progress.clearedUnits} of $units',
          ),
        ),
    ];
  }
}
