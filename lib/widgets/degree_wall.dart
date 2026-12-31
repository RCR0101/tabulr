import 'package:flutter/material.dart';

import '../services/core/degree_auditor.dart';
import '../utils/course_code.dart';
import '../utils/design_constants.dart';
import 'common/app_tappable.dart';

/// Where one course on the wall stands.
enum WallState {
  finished('Finished'),
  now('On your timetable'),
  retake('To retake'),
  todo('Still to do');

  const WallState(this.label);

  final String label;
}

/// The core of a degree as tiles: a column for each semester, a tile for each
/// course, taller for more units. A tap shows what it needs and opens up.
class DegreeWall extends StatefulWidget {
  const DegreeWall({
    super.key,
    required this.audit,
    this.titles = const {},
    this.units = const {},
    this.needs = const {},
    this.current = const {},
    required this.onOpenCourse,
  });

  final DegreeAudit audit;

  /// These four are keyed by [normalizeCourseCode].
  final Map<String, String> titles;
  final Map<String, double> units;

  /// What each course asks for first: one of every list.
  final Map<String, List<List<String>>> needs;

  /// Courses on the student's timetable now.
  final Set<String> current;
  final ValueChanged<String> onOpenCourse;

  /// The courses in [among] that ask for [code] first.
  static Set<String> opens(
    String code,
    Map<String, List<List<String>>> needs,
    Iterable<String> among,
  ) {
    final key = normalizeCourseCode(code);
    return {
      for (final other in among)
        if (needs[normalizeCourseCode(other)]?.any(
              (group) => group.any((c) => normalizeCourseCode(c) == key),
            ) ??
            false)
          other,
    };
  }

  @override
  State<DegreeWall> createState() => _DegreeWallState();
}

class _DegreeWallState extends State<DegreeWall> {
  CoreRequirement? _picked;
  int _pair = 0;

  static String _codeOf(CoreRequirement r) =>
      r.clearedBy ?? r.slot.options.first;

  Iterable<String> get _codes => widget.audit.requirements.map(_codeOf);

  String _titleOf(String code) =>
      widget.titles[normalizeCourseCode(code)] ?? '';

  WallState _stateOf(CoreRequirement r) => switch (r.status) {
    CoreStatus.cleared => WallState.finished,
    _
        when r.slot.options.any(
          (o) => widget.current.contains(normalizeCourseCode(o)),
        ) =>
      WallState.now,
    CoreStatus.failed => WallState.retake,
    CoreStatus.pending => WallState.todo,
  };

  ({Color fill, Color ink, Color? line}) _look(WallState state) {
    final scheme = Theme.of(context).colorScheme;
    return switch (state) {
      WallState.finished => (
        fill: scheme.primary,
        ink: scheme.onPrimary,
        line: null,
      ),
      WallState.now => (
        fill: scheme.primary.withValues(alpha: 0.16),
        ink: scheme.onSurface,
        line: scheme.primary,
      ),
      WallState.retake => (
        fill: scheme.error.withValues(alpha: 0.12),
        ink: scheme.onSurface,
        line: scheme.error,
      ),
      WallState.todo => (
        fill: scheme.onSurface.withValues(alpha: 0.07),
        ink: scheme.onSurface,
        line: null,
      ),
    };
  }

  /// Courses joined to the picked one, which are outlined with it.
  Set<String> get _linked {
    final picked = _picked;
    if (picked == null) return const {};
    final code = _codeOf(picked);
    return {
      for (final group
          in widget.needs[normalizeCourseCode(code)] ?? const <List<String>>[])
        ...group.map(normalizeCourseCode),
      ...DegreeWall.opens(code, widget.needs, _codes).map(normalizeCourseCode),
    };
  }

  @override
  Widget build(BuildContext context) {
    final linked = _linked;
    final present = widget.audit.requirements.map(_stateOf).toSet();
    return LayoutBuilder(
      builder: (context, box) {
        final semesters = widget.audit.bySemester;
        // A code needs this much on one line; under it, "MATH" sits over "F111".
        final width = MediaQuery.textScalerOf(context).scale(92);
        final paged =
            semesters.length > 2 && box.maxWidth < semesters.length * width;
        final last = (semesters.length - 1) ~/ 2;
        final page = _pair.clamp(0, last);
        final shown = paged
            ? semesters.entries.skip(2 * page).take(2)
            : semesters.entries;
        final stacked = box.maxWidth < shown.length * width;
        void go(int index) => setState(() {
          _pair = index;
          _picked = null;
        });
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 16,
              runSpacing: 6,
              children: [
                for (final state in WallState.values)
                  if (present.contains(state)) _key(state),
              ],
            ),
            const SizedBox(height: 12),
            if (paged)
              Row(
                children: [
                  IconButton(
                    tooltip: 'Previous semesters',
                    onPressed: page > 0 ? () => go(page - 1) : null,
                    icon: const Icon(Icons.chevron_left),
                  ),
                  Expanded(
                    child: Text(
                      'Semesters ${2 * page + 1}–${2 * page + shown.length} of ${semesters.length}',
                      textAlign: TextAlign.center,
                    ),
                  ),
                  IconButton(
                    tooltip: 'Next semesters',
                    onPressed: page < last ? () => go(page + 1) : null,
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final MapEntry(key: semester, value: courses) in shown)
                  Expanded(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 160),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Semantics(
                            label: 'Semester $semester',
                            excludeSemantics: true,
                            child: Padding(
                              padding: const EdgeInsets.only(
                                left: 3,
                                bottom: 4,
                              ),
                              child: Text(
                                semester,
                                maxLines: 1,
                                style: Theme.of(context).textTheme.labelMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ),
                          for (final r in courses)
                            _tile(r, linked: linked, stacked: stacked),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
            if (_picked case final picked?) _details(picked),
          ],
        );
      },
    );
  }

  Widget _key(WallState state) {
    final look = _look(state);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 14,
          height: 14,
          decoration: BoxDecoration(
            color: look.fill,
            borderRadius: AppDesign.borderRadiusXs,
            border: look.line == null ? null : Border.all(color: look.line!),
          ),
        ),
        const SizedBox(width: 6),
        Text(state.label, style: Theme.of(context).textTheme.bodySmall),
      ],
    );
  }

  Widget _tile(
    CoreRequirement r, {
    required Set<String> linked,
    required bool stacked,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final code = _codeOf(r);
    final state = _stateOf(r);
    final look = _look(state);
    final picked = identical(r, _picked);
    final joined = r.slot.options.any(
      (o) => linked.contains(normalizeCourseCode(o)),
    );
    final units = widget.units[normalizeCourseCode(code)] ?? 3;
    final text = MediaQuery.textScalerOf(context);
    final radius = BorderRadius.circular(
      AppDesign.cardBorderRadius(context).topLeft.x.clamp(0, 9),
    );
    final outline =
        picked || joined
            ? Border.all(color: scheme.onSurface, width: 1.6)
            : look.line == null
            ? null
            : Border.all(color: look.line!);
    return Semantics(
      button: true,
      selected: picked,
      excludeSemantics: true,
      label: [
        r.slot.options.length > 1 && r.clearedBy == null
            ? r.slot.options.join(' or ')
            : code,
        if (_titleOf(code) case final title when title.isNotEmpty) title,
        state.label,
      ].join(', '),
      onTap: () => _pick(r),
      child: Padding(
        padding: const EdgeInsets.all(1.5),
        child: AppTappable(
          onTap: () => _pick(r),
          borderRadius: radius,
          child: Container(
            height: text
                .scale(20 + units.clamp(1, 6) * 6)
                .clamp(44.0, double.infinity),
            alignment: stacked
                ? Alignment.center
                : AlignmentDirectional.centerStart,
            padding: EdgeInsets.symmetric(horizontal: stacked ? 2 : 10),
            decoration: BoxDecoration(
              color: look.fill,
              borderRadius: radius,
              border: outline,
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                stacked ? code.replaceFirst(' ', '\n') : code,
                textAlign: stacked ? TextAlign.center : TextAlign.start,
                style: TextStyle(
                  fontSize: stacked ? 10.5 : 12.5,
                  height: 1.15,
                  fontWeight: FontWeight.w600,
                  color: look.ink,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _pick(CoreRequirement r) =>
      setState(() => _picked = identical(r, _picked) ? null : r);

  Widget _details(CoreRequirement r) {
    final theme = Theme.of(context);
    final needs =
        widget.needs[normalizeCourseCode(_codeOf(r))] ?? const <List<String>>[];
    final opens = DegreeWall.opens(_codeOf(r), widget.needs, _codes);
    // A cleared choice is the course taken; an open one is still all of them.
    final codes = r.clearedBy != null ? [r.clearedBy!] : r.slot.options;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 8, 6),
      decoration: BoxDecoration(
        color: theme.colorScheme.onSurface.withValues(alpha: 0.05),
        borderRadius: AppDesign.innerBorderRadius(context),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final (i, code) in codes.indexed)
            Text(
              [
                '${i > 0 ? 'or ' : ''}$code',
                if (_titleOf(code) case final title when title.isNotEmpty)
                  title,
              ].join(' · '),
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          const SizedBox(height: 3),
          Text(
            [
              _stateOf(r).label,
              needs.isEmpty
                  ? 'Needs nothing first'
                  : 'Needs ${needs.map((g) => g.join(' or ')).join(', and ')}',
              opens.isEmpty
                  ? 'No later core course needs it'
                  : 'Opens up ${opens.join(', ')}',
            ].join('. '),
            style: theme.textTheme.bodyMedium,
          ),
          Wrap(
            children: [
              for (final code in codes)
                TextButton(
                  onPressed: () => widget.onOpenCourse(code),
                  child: Text(
                    codes.length == 1 ? 'Course details' : '$code details',
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}
