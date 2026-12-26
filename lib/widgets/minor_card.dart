import 'package:flutter/material.dart';

import '../models/academic_record.dart';
import '../models/minor_programme.dart';
import '../models/minor_progress.dart';
import '../utils/area_accent.dart';
import '../utils/design_constants.dart';
import 'common/app_tappable.dart';
import 'common/tabulr_surface.dart';

/// The courses a minor needs, in runs: one for each group with its own
/// minimum, then whatever is left to choose freely.
List<({int need, int done})> minorSlots(
  MinorProgramme minor,
  MinorProgress progress,
) {
  final runs = <({int need, int done})>[];
  for (final (i, group) in minor.groups.indexed) {
    final need = group.required ?? 0;
    if (need <= 0) continue;
    final cleared = i < progress.groups.length ? progress.groups[i].cleared : 0;
    runs.add((need: need, done: cleared.clamp(0, need)));
  }
  final total = minor.minCourses ?? minor.courseCount;
  final left = total - runs.fold<int>(0, (sum, r) => sum + r.need);
  if (left > 0) {
    final used = runs.fold<int>(0, (sum, r) => sum + r.done);
    runs.add((need: left, done: (progress.clearedCount - used).clamp(0, left)));
  }
  return runs;
}

/// One minor: a tile for every course it needs, solid once done. Open, it
/// lists the courses themselves.
class MinorCard extends StatelessWidget {
  const MinorCard({
    super.key,
    required this.minor,
    required this.progress,
    required this.record,
    required this.open,
    required this.onToggle,
    required this.onOpenCourse,
    this.addAction,
  });

  final MinorProgramme minor;
  final MinorProgress progress;
  final AcademicRecord record;
  final bool open;
  final VoidCallback onToggle;
  final ValueChanged<String> onOpenCourse;

  /// Adds a course to the open timetable; null for one not running now.
  final VoidCallback? Function(MinorCourse course)? addAction;

  int get _needed => minor.minCourses ?? minor.courseCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // Enough courses with a core group still missing is not done.
    final done = progress.meetsCoursework;
    final still = MediaQuery.disableAnimationsOf(context);

    return TabulrSurface(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(
            button: true,
            expanded: open,
            child: InkWell(
              onTap: onToggle,
              borderRadius: AppDesign.cardBorderRadius(context),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            minor.name,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        AnimatedRotation(
                          turns: open ? 0.5 : 0,
                          duration:
                              still ? Duration.zero : AppDesign.motionFast,
                          child: Icon(
                            Icons.expand_more_rounded,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _slots(context),
                    const SizedBox(height: 10),
                    Text.rich(
                      TextSpan(
                        children: [
                          if (progress.hasStarted)
                            TextSpan(
                              text:
                                  done
                                      ? 'All courses done  ·  '
                                      : '${progress.clearedCount} of $_needed '
                                          'done  ·  ',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color:
                                    done
                                        ? AppDesign.success(context)
                                        : scheme.onSurface,
                              ),
                            ),
                          TextSpan(text: _shape),
                        ],
                      ),
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                    if (minor.description.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text(
                        minor.description,
                        style: theme.textTheme.bodyMedium,
                      ),
                    ],
                    if (!open && _core.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Text.rich(
                        TextSpan(
                          children: [
                            const TextSpan(
                              text: 'Core  ',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            TextSpan(text: _core.join(', ')),
                          ],
                        ),
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),
          AnimatedSize(
            duration: still ? Duration.zero : AppDesign.motionFast,
            curve: Curves.easeOut,
            alignment: Alignment.topCenter,
            child:
                open
                    ? _details(context)
                    : const SizedBox(width: double.infinity),
          ),
        ],
      ),
    );
  }

  /// The compulsory courses by name.
  List<String> get _core => [
    for (final g in minor.groups)
      if (g.isMandatory)
        for (final c in g.courses) c.title.isEmpty ? c.code : c.title,
  ];

  /// "3 core, 2 of your choice, 15 units"
  String get _shape {
    final choose = minor.electiveCourses;
    return [
      if (choose == null)
        '$_needed courses'
      else ...[
        '${minor.mandatoryCourses} core',
        if (choose > 0) '$choose of your choice',
      ],
      if (minor.minUnits case final units?) '$units units',
    ].join(', ');
  }

  /// Silent: the line under it says the same.
  Widget _slots(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final runs = minorSlots(minor, progress);
    return ExcludeSemantics(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: _needed * 52),
        child: Row(
          children: [
            for (final (r, run) in runs.indexed) ...[
              if (r > 0) const SizedBox(width: 10),
              for (var i = 0; i < run.need; i++)
                Expanded(
                  child: Container(
                    height: 14,
                    margin: EdgeInsets.only(left: i > 0 ? 3 : 0),
                    decoration: BoxDecoration(
                      color:
                          i < run.done
                              ? AreaAccent.of(context)
                              : scheme.onSurface.withValues(alpha: 0.09),
                      borderRadius: AppDesign.borderRadiusXs,
                    ),
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _details(BuildContext context) {
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ..._standing(context, quiet),
          for (final (i, group) in minor.groups.indexed) ...[
            const SizedBox(height: 20),
            _groupHeader(
              context,
              group,
              i < progress.groups.length ? progress.groups[i] : null,
            ),
            const SizedBox(height: 10),
            _courses(context, group.courses),
          ],
          const SizedBox(height: 16),
          Text(
            'From the BITS Bulletin. Check the current one before you plan '
            'around it.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  /// What the tiles can't say: units, the CGPA it needs, anything in the way.
  List<Widget> _standing(BuildContext context, TextStyle? quiet) {
    if (!progress.hasStarted) return const [];
    final bad = quiet?.copyWith(color: Theme.of(context).colorScheme.error);
    final cgpa = progress.cgpaInMinor;
    final floor = MinorProgress.minimumCgpa.toStringAsFixed(2);
    return [
      if (progress.clearedUnits > 0)
        Text(
          '${progress.unitsAreComplete ? '' : 'At least '}'
          '${progress.clearedUnits} units done',
          style: quiet,
        ),
      if (progress.failed.isNotEmpty)
        Text(
          '${progress.failed.length} course'
          '${progress.failed.length == 1 ? '' : 's'} to repeat',
          style: bad,
        ),
      if (progress.meetsCourseCount && !progress.meetsGroups)
        Text('Enough courses, but one group below is still short', style: bad),
      if (cgpa != null)
        Text(
          'CGPA ${cgpa.toStringAsFixed(2)} in these courses, '
          '${progress.meetsCgpa == true ? 'above' : 'below'} the $floor '
          'a minor needs',
          style: progress.meetsCgpa == true ? quiet : bad,
        ),
    ];
  }

  /// A group's name and what it asks for.
  Widget _groupHeader(
    BuildContext context,
    MinorCourseGroup group,
    MinorGroupProgress? done,
  ) {
    final theme = Theme.of(context);
    final need = group.required;
    final met = done?.isSatisfied == true;
    final loose = minor.groups.where((g) => g.required == null).length;
    // Never blank: a missing minimum would look like one already met.
    final demand = switch (need) {
      // The only group without a number takes whatever the core leaves.
      null when loose == 1 && (minor.electiveCourses ?? 0) > 0 =>
        'Choose ${minor.electiveCourses} of ${group.courses.length}',
      null => 'The Bulletin gives no number for this group',
      _ when group.isMandatory => 'Take all $need',
      _ => 'Choose $need of ${group.courses.length}',
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(group.name, style: theme.textTheme.titleSmall),
        Text(
          [
            demand,
            if (record.isNotEmpty && done != null)
              met ? 'done' : '${done.cleared} done',
          ].join('  ·  '),
          style: theme.textTheme.bodyMedium?.copyWith(
            color:
                met
                    ? AppDesign.success(context)
                    : theme.colorScheme.onSurfaceVariant,
            fontWeight: met ? FontWeight.w600 : null,
          ),
        ),
      ],
    );
  }

  Widget _courses(BuildContext context, List<MinorCourse> courses) =>
      LayoutBuilder(
        builder: (context, box) {
          final text = MediaQuery.textScalerOf(context).scale(1);
          final columns = (box.maxWidth / (150 * text)).floor().clamp(1, 4);
          return Column(
            spacing: 6,
            children: [
              for (var i = 0; i < courses.length; i += columns)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 6,
                    children: [
                      for (var j = i; j < i + columns; j++)
                        Expanded(
                          child:
                              j < courses.length
                                  ? _course(context, courses[j])
                                  : const SizedBox(),
                        ),
                    ],
                  ),
                ),
            ],
          );
        },
      );

  Widget _course(BuildContext context, MinorCourse course) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final accent = AreaAccent.of(context);
    final done = progress.cleared.contains(course);
    final repeat = progress.failed.contains(course);
    final ink = done ? scheme.surface : scheme.onSurface;
    final quiet = done ? scheme.surface : scheme.onSurfaceVariant;
    final radius = AppDesign.innerBorderRadius(context);
    final add = done ? null : addAction?.call(course);
    final grade = course.codes.map(record.gradeFor).nonNulls.firstOrNull;
    final small = theme.textTheme.bodySmall?.copyWith(color: quiet);

    return AppTappable(
      onTap: () => onOpenCourse(course.code),
      borderRadius: radius,
      child: Container(
        padding: const EdgeInsets.fromLTRB(12, 10, 8, 10),
        decoration: BoxDecoration(
          color:
              done
                  ? accent
                  : repeat
                  ? scheme.error.withValues(alpha: 0.12)
                  : scheme.onSurface.withValues(alpha: 0.05),
          borderRadius: radius,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              course.code,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: ink,
                fontWeight: FontWeight.w700,
              ),
            ),
            if (course.title.isNotEmpty) Text(course.title, style: small),
            // Any one of them counts.
            if (course.alternatives.isNotEmpty)
              Text('or ${course.alternatives.join(' or ')}', style: small),
            const Spacer(),
            const SizedBox(height: 6),
            Text(
              [
                if (done) 'Done${grade == null ? '' : ', $grade'}',
                if (repeat) 'To repeat',
                if (course.units case final units?)
                  '$units unit${units == 1 ? '' : 's'}',
              ].join('  ·  '),
              style: small?.copyWith(
                fontWeight: done || repeat ? FontWeight.w700 : null,
                color: repeat ? scheme.error : null,
              ),
            ),
            if (add != null)
              TextButton.icon(
                onPressed: add,
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.only(right: 8),
                  alignment: AlignmentDirectional.centerStart,
                ),
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Pick a section'),
              ),
          ],
        ),
      ),
    );
  }
}
