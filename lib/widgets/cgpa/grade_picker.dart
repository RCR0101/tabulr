import 'package:flutter/material.dart';

import '../../constants/app_constants.dart';
import '../../utils/design_constants.dart';

/// Picks a grade from a grid that shows them all at once. Every grade gets the
/// same colour: the picker doesn't judge.
class GradePicker extends StatefulWidget {
  const GradePicker({
    super.key,
    required this.value,
    required this.grades,
    required this.onChanged,
    this.compact = false,
  });

  final String? value;
  final List<String> grades;
  /// Null clears the grade.
  final ValueChanged<String?> onChanged;

  /// On a phone the grade alone, so the course's name keeps its room.
  final bool compact;

  static String _points(String grade) =>
      '${GradeConstants.pointsFor(grade).toInt()} points';

  @override
  State<GradePicker> createState() => _GradePickerState();
}

class _GradePickerState extends State<GradePicker> {
  final _menu = MenuController();

  void _pick(String? grade) {
    _menu.close();
    widget.onChanged(grade);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final value = widget.value;
    final letters = widget.grades.where(GradeConstants.isLetterGrade).toList();
    final reports =
        widget.grades.where((g) => !GradeConstants.isLetterGrade(g)).toList();

    return MenuAnchor(
      consumeOutsideTap: true,
      controller: _menu,
      alignmentOffset: const Offset(0, 6),
      style: MenuStyle(
        backgroundColor: WidgetStatePropertyAll(scheme.surface),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            borderRadius: AppDesign.cardBorderRadius(context),
            side: BorderSide(color: scheme.outlineVariant),
          ),
        ),
        padding: const WidgetStatePropertyAll(EdgeInsets.all(12)),
      ),
      menuChildren: [
        SizedBox(
          width: 264,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (letters.isNotEmpty)
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final g in letters)
                      _tile(g, GradePicker._points(g), width: 84),
                  ],
                ),
              if (letters.isNotEmpty && reports.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 14, bottom: 8),
                  child: Text(
                    'Not counted in your CGPA',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final g in reports)
                    _tile(g, GradeConstants.descriptionFor(g), width: 129),
                ],
              ),
              if (value != null)
                // A tile as wide as the grid, set apart as it isn't a grade.
                Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: TextButton(
                      onPressed: () => _pick(null),
                      style: TextButton.styleFrom(
                        foregroundColor: scheme.onSurface,
                        backgroundColor: scheme.surfaceContainerHigh,
                        shape: RoundedRectangleBorder(
                          borderRadius: AppDesign.innerBorderRadius(context),
                        ),
                      ),
                      child: const Text('Clear grade'),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
      builder: (context, menu, _) => Material(
        color: value == null
            ? Colors.transparent
            : scheme.primary.withValues(alpha: 0.1),
        shape: RoundedRectangleBorder(
          borderRadius: AppDesign.inputBorderRadius(context),
          side: BorderSide(
            color: value == null
                ? scheme.outlineVariant
                : scheme.primary.withValues(alpha: 0.3),
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: () => menu.isOpen ? menu.close() : menu.open(),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
            child: Row(
              children: [
                Expanded(
                  child: value == null
                      ? Text(
                          widget.compact ? 'Grade' : 'Add grade',
                          semanticsLabel: 'Add grade',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        )
                      : Text.rich(
                          TextSpan(
                            children: [
                              TextSpan(
                                text: value,
                                style: TextStyle(
                                  fontSize: 17,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.primary,
                                ),
                              ),
                              if (!widget.compact) TextSpan(
                                text: '   ${_caption(value)}',
                                style: TextStyle(
                                  fontSize: 13,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                ),
                Icon(
                  Icons.expand_more_rounded,
                  size: 20,
                  color: scheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static String _caption(String grade) => GradeConstants.isLetterGrade(grade)
      ? GradePicker._points(grade)
      : GradeConstants.descriptionFor(grade);

  Widget _tile(String grade, String caption, {required double width}) {
    final scheme = Theme.of(context).colorScheme;
    final chosen = grade == widget.value;
    return Semantics(
      button: true,
      selected: chosen,
      child: SizedBox(
        width: width,
        child: Material(
          color: chosen
              ? scheme.primary
              : scheme.primary.withValues(alpha: 0.08),
          borderRadius: AppDesign.innerBorderRadius(context),
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: () => _pick(grade),
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
              child: Column(
                children: [
                  Text(
                    grade,
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: chosen ? scheme.onPrimary : scheme.onSurface,
                    ),
                  ),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      caption,
                      style: TextStyle(
                        fontSize: 12,
                        color:
                            chosen ? scheme.onPrimary : scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
