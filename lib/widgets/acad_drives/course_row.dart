import 'drive_style.dart';
import 'package:flutter/material.dart';
import '../../utils/design_constants.dart';
import '../../models/acad_file.dart';
import '../../models/acad_resource_type.dart';

class CourseRow extends StatelessWidget {
  const CourseRow({super.key,
    required this.course,
    required this.onTap,
    this.compact = false,
    this.titleLines,
    this.selected = false,
    this.starred = false,
    this.onToggleStar,
  });

  final AcadCourse course;
  final VoidCallback onTap;
  final bool compact;
  final int? titleLines;
  final bool selected;
  final bool starred;
  final VoidCallback? onToggleStar;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final code = course.code;
    final unsorted = code == unsortedCourseCode;
    final title = course.name;
    final files = course.fileCount;
    final drives = course.driveCount;
    final filesLabel = '$files file${files == 1 ? '' : 's'}';
    final drivesLabel = '$drives drive${drives == 1 ? '' : 's'}';
    final pyq = pyqLabel(course.pastPapers);
    final aliases = course.aliases;
    final ink = selected ? scheme.onSecondaryContainer : scheme.onSurface;
    final muted = selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant;

    return Material(
      color:
          selected
              ? scheme.secondaryContainer
              : compact
              ? Colors.transparent
              : scheme.surfaceContainerLow,
      borderRadius: AppDesign.cardBorderRadius(context),
      child: InkWell(
        borderRadius: AppDesign.cardBorderRadius(context),
        onTap: onTap,
        child: Padding(
          padding:
              compact
                  ? const EdgeInsets.symmetric(horizontal: 12, vertical: 8)
                  : EdgeInsets.fromLTRB(14, 10, onToggleStar == null ? 14 : 2, 10),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text.rich(
                      TextSpan(children: [
                        TextSpan(text: unsorted ? 'Unsorted files' : code),
                        if (aliases.isNotEmpty)
                          TextSpan(
                            text: '  also ${aliases.join(', ')}',
                            style: text.labelSmall?.copyWith(color: muted, fontWeight: FontWeight.w500),
                          ),
                      ]),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: ink,
                      ),
                    ),
                    if (title.isNotEmpty)
                      Text(
                        title,
                        style: text.bodySmall?.copyWith(color: muted),
                        maxLines: titleLines,
                        overflow: titleLines == null ? null : TextOverflow.ellipsis,
                      ),
                    if (compact)
                      Text(
                        '$filesLabel · $drivesLabel',
                        style: text.labelSmall?.copyWith(color: muted),
                      ),
                    if (pyq != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          pyq,
                          style: text.labelMedium?.copyWith(
                            color: selected ? ink : driveTypeColor(AcadResourceType.pyq, context),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              if (!compact) ...[
                const SizedBox(width: 10),
                Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      filesLabel,
                      style: text.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                        color: ink,
                      ),
                    ),
                    Text(drivesLabel, style: text.labelSmall?.copyWith(color: muted)),
                  ],
                ),
              ],
              if (onToggleStar != null)
                IconButton(
                  onPressed: onToggleStar,
                  icon: Icon(
                    starred ? Icons.star_rounded : Icons.star_outline_rounded,
                    size: 22,
                  ),
                  color: starred ? scheme.tertiary : scheme.onSurfaceVariant,
                  tooltip: starred ? 'Remove star' : 'Star: keep at the top',
                ),
            ],
          ),
        ),
      ),
    );
  }
}

/// A drive's colour, stable across visits, always shown beside its name.
class DriveDot extends StatelessWidget {
  const DriveDot(this.name, {super.key, this.size = 8});

  final String name;
  final double size;

  @override
  Widget build(BuildContext context) {
    final hash = name.codeUnits.fold(0, (h, c) => (h * 31 + c) & 0x7fffffff);
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: driveHueColor((hash % 12) * 30.0, context),
        shape: BoxShape.circle,
      ),
    );
  }
}
