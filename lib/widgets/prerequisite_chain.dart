import 'common/app_action_row.dart';
import 'package:flutter/material.dart';

import '../models/academic_record.dart';
import '../models/prerequisite.dart';
import '../services/data/courses_master_service.dart';
import '../utils/course_code.dart';
import '../utils/design_constants.dart';
import 'common/course_record_badge.dart';

/// One course's requirements as a branching line: every branch is needed, and a
/// course that has requirements of its own opens into its own branches.
class PrerequisiteChain extends StatelessWidget {
  const PrerequisiteChain({
    super.key,
    required this.course,
    required this.lookup,
    required this.record,
    required this.onOpen,
    this.path = const {},
  });

  final CoursePrerequisites course;

  /// A course's own requirements, or null when it has none on record.
  final CoursePrerequisites? Function(String courseCode) lookup;
  final AcademicRecord record;
  final ValueChanged<String> onOpen;

  /// Courses already on the way down here. Two courses listing each other as
  /// corequisites would otherwise open into one another forever.
  final Set<String> path;

  @override
  Widget build(BuildContext context) {
    final groups = [
      for (final g in course.groups)
        if (g.isNotEmpty) g,
    ];
    final here = {...path, normalizeCourseCode(course.courseCode)};
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final (i, group) in groups.indexed)
          CustomPaint(
            painter: _BranchPainter(
              color: Theme.of(context).colorScheme.outline,
              isLast: i == groups.length - 1,
            ),
            child: Padding(
              padding: const EdgeInsets.only(left: 28, bottom: 8),
              child: _Requirement(group: group, chain: this, path: here),
            ),
          ),
      ],
    );
  }
}

class _Requirement extends StatelessWidget {
  const _Requirement({
    required this.group,
    required this.chain,
    required this.path,
  });

  final PrerequisiteGroup group;
  final PrerequisiteChain chain;
  final Set<String> path;

  @override
  Widget build(BuildContext context) {
    final options = [
      for (final o in group.options)
        _CourseNode(
          key: ValueKey(o.courseCode),
          option: o,
          chain: chain,
          path: path,
        ),
    ];
    if (options.length == 1) return options.single;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          height: _BranchPainter.elbow * 2,
          child: Align(
            alignment: Alignment.centerLeft,
            child: Text('Any one of these', style: theme.textTheme.labelLarge),
          ),
        ),
        ...options,
      ],
    );
  }
}

class _CourseNode extends StatefulWidget {
  const _CourseNode({
    super.key,
    required this.option,
    required this.chain,
    required this.path,
  });

  final Prerequisite option;
  final PrerequisiteChain chain;
  final Set<String> path;

  @override
  State<_CourseNode> createState() => _CourseNodeState();
}

class _CourseNodeState extends State<_CourseNode> {
  bool _open = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final chain = widget.chain;
    final code = widget.option.courseCode;
    final title = CoursesMasterService().getTitle(code);
    final passed = chain.record.hasPassed(code);

    final own = chain.lookup(code);
    final needs =
        own == null || widget.path.contains(normalizeCourseCode(code))
            ? 0
            : own.groups.where((g) => g.isNotEmpty).length;

    final (note, noteColor) = switch (widget.option.type) {
      _ when passed => ('Done', AppDesign.success(context)),
      'pre' => ('Finish it first', scheme.onSurfaceVariant),
      'co/pre' => ('Before or alongside', scheme.onSurfaceVariant),
      _ => ('Timing not recorded: check ERP', AppDesign.warning(context)),
    };

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color:
              passed
                  ? AppDesign.success(context).withValues(alpha: 0.08)
                  : scheme.surfaceContainerLow,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: AppDesign.innerBorderRadius(context),
            side: BorderSide(
              color:
                  passed
                      ? AppDesign.success(context).withValues(alpha: 0.5)
                      : scheme.outlineVariant,
            ),
          ),
          child: LayoutBuilder(
            builder: (context, box) {
              // The whole card opens the course; the toggle sits on top of it.
              Widget card(Widget child) => AppActionRow(
                onTap: () => chain.onOpen(code),
                padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                child: child,
              );
              final item = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text(code, style: theme.textTheme.titleSmall),
                        CourseRecordBadge(
                          record: chain.record,
                          courseCode: code,
                        ),
                      ],
                    ),
                    if (title.isNotEmpty && title != code)
                      Text(title, style: theme.textTheme.bodyMedium),
                    Text(
                      note,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: noteColor,
                      ),
                    ),
                  ],
              );
              if (needs == 0) {
                return card(SizedBox(width: double.infinity, child: item));
              }
              final toggle = TextButton.icon(
                onPressed: () => setState(() => _open = !_open),
                iconAlignment: IconAlignment.end,
                icon: Icon(_open ? Icons.expand_less : Icons.expand_more),
                label: Text(_open ? 'Hide' : 'Needs $needs'),
              );
              if (box.maxWidth <
                  MediaQuery.textScalerOf(context).scale(14) * 18) {
                return card(Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    item,
                    Align(alignment: Alignment.centerLeft, child: toggle),
                  ],
                ));
              }
              return card(Row(
                children: [Expanded(child: item), toggle],
              ));
            },
          ),
        ),
        const SizedBox(height: 8),
        if (_open)
          PrerequisiteChain(
            course: own!,
            lookup: chain.lookup,
            record: chain.record,
            onOpen: chain.onOpen,
            path: widget.path,
          ),
      ],
    );
  }
}

/// The line down the left and the elbow into each requirement.
class _BranchPainter extends CustomPainter {
  const _BranchPainter({required this.color, required this.isLast});

  final Color color;
  final bool isLast;

  static const double elbow = 20;

  @override
  void paint(Canvas canvas, Size size) {
    const x = 10.0, radius = 8.0;
    final paint =
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.5;
    if (!isLast) {
      canvas.drawLine(const Offset(x, 0), Offset(x, size.height), paint);
    }
    canvas.drawPath(
      Path()
        ..moveTo(x, 0)
        ..lineTo(x, elbow - radius)
        ..quadraticBezierTo(x, elbow, x + radius, elbow)
        ..lineTo(26, elbow),
      paint,
    );
  }

  @override
  bool shouldRepaint(_BranchPainter old) =>
      old.color != color || old.isLast != isLast;
}
