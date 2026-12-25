import 'drive_style.dart';
import 'package:flutter/material.dart';
import '../../utils/design_constants.dart';
import '../../models/acad_file.dart';
import '../../models/acad_resource_type.dart';
import '../../widgets/common/app_tappable.dart';
import 'course_row.dart';

class FileCard extends StatelessWidget {
  const FileCard({super.key,
    required this.file,
    required this.onOpen,
    required this.onInfo,
    this.indent = 0,
    this.showDrive = false,
    this.isBookmarked = false,
    this.onToggleBookmark,
    this.onOpenSolution,
    this.onReport,
    this.onEditTags,
    this.mentions,
  });

  /// The search this file answers inside, when its name doesn't show it.
  final String? mentions;

  /// Opens the tag editor; admins only.
  final VoidCallback? onEditTags;

  /// Opens the report dialog for this file.
  final VoidCallback? onReport;

  final AcadFile file;
  /// Opens this paper's solution, when the same exam and term has one.
  final VoidCallback? onOpenSolution;
  final void Function(String) onOpen;
  final VoidCallback onInfo;
  final double indent;
  final bool showDrive;
  final bool isBookmarked;
  final VoidCallback? onToggleBookmark;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final hasDriveLink = file.driveLink != null;
    final hasDownloadUrl = file.url != null;
    final primaryAction =
        hasDownloadUrl
            ? 'download'
            : hasDriveLink
            ? 'drive'
            : null;
    final type = file.type;
    final tint = driveTypeColor(type, context);
    final exam = [acadExamLabel(file.exam), acadTermLabel(file)]
        .whereType<Object>()
        .join(' ');
    final drive = file.driveName;
    final muted = text.bodySmall?.copyWith(color: scheme.onSurfaceVariant);

    return AppTappable(
      borderRadius: AppDesign.cardBorderRadius(context),
      onTap: primaryAction == null ? onInfo : () => onOpen(primaryAction),
      child: Container(
        padding: EdgeInsets.fromLTRB(14 + indent, 8, 2, 8),
        decoration: BoxDecoration(
          border: Border(
            top: BorderSide(color: scheme.outlineVariant.withValues(alpha: .35)),
          ),
        ),
        child: Row(
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                color: tint.withValues(alpha: .13),
                borderRadius: AppDesign.innerBorderRadius(context),
              ),
              child: Icon(
                fileIcon(file.mimeType),
                size: 18,
                color: tint,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    file.name,
                    style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 2),
                  Wrap(
                    spacing: 8,
                    runSpacing: 2,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (exam.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerHighest,
                            borderRadius: AppDesign.chipBorderRadius(context),
                          ),
                          child: Text(
                            exam,
                            style: text.labelSmall?.copyWith(fontWeight: FontWeight.w600),
                          ),
                        ),
                      Text(formatFileSize(file.size), style: muted),
                      if (mentions != null)
                        Text(
                          'Mentions "$mentions"',
                          style: text.bodySmall?.copyWith(color: scheme.primary),
                        ),
                      if (onOpenSolution != null)
                        InkWell(
                          onTap: onOpenSolution,
                          borderRadius: AppDesign.chipBorderRadius(context),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(Icons.task_alt_rounded, size: 14, color: driveTypeColor(AcadResourceType.solutions, context)),
                                const SizedBox(width: 3),
                                Text(
                                  'Solution',
                                  style: text.labelSmall?.copyWith(
                                    color: driveTypeColor(AcadResourceType.solutions, context),
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (showDrive && drive != null)
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 5),
                              child: DriveDot(drive),
                            ),
                            const SizedBox(width: 5),
                            Flexible(child: Text(drive, style: muted)),
                          ],
                        ),
                    ],
                  ),
                ],
              ),
            ),
            if (onToggleBookmark != null)
              IconButton(
                onPressed: onToggleBookmark,
                icon: Icon(
                  isBookmarked ? Icons.bookmark_rounded : Icons.bookmark_border_rounded,
                  size: 20,
                ),
                tooltip: isBookmarked ? 'Remove from saved' : 'Save for later',
                color: isBookmarked ? scheme.primary : scheme.onSurfaceVariant,
              ),
            PopupMenuButton<String>(
              tooltip: 'More',
              icon: Icon(Icons.more_vert_rounded, size: 20, color: scheme.onSurfaceVariant),
              onSelected: (value) => switch (value) {
                'info' => onInfo(),
                'report' => onReport?.call(),
                'tags' => onEditTags?.call(),
                _ => onOpen(value),
              },
              itemBuilder:
                  (context) => [
                    if (hasDownloadUrl)
                      const PopupMenuItem(
                        value: 'download',
                        child: ListTile(
                          leading: Icon(Icons.download_rounded),
                          title: Text('Open / download'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    if (hasDriveLink)
                      const PopupMenuItem(
                        value: 'drive',
                        child: ListTile(
                          leading: Icon(Icons.open_in_new_rounded),
                          title: Text('Open in Google Drive'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    const PopupMenuItem(
                      value: 'info',
                      child: ListTile(
                        leading: Icon(Icons.info_outline_rounded),
                        title: Text('File details'),
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    if (onEditTags != null)
                      const PopupMenuItem(
                        value: 'tags',
                        child: ListTile(
                          leading: Icon(Icons.sell_outlined),
                          title: Text('Edit tags'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                    if (onReport != null)
                      const PopupMenuItem(
                        value: 'report',
                        child: ListTile(
                          leading: Icon(Icons.flag_outlined),
                          title: Text('Report a problem'),
                          contentPadding: EdgeInsets.zero,
                        ),
                      ),
                  ],
            ),
          ],
        ),
      ),
    );
  }
}

class InfoRow extends StatelessWidget {
  final String label;
  final String value;

  const InfoRow(this.label, this.value, {super.key});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 80,
            child: Text(
              '$label:',
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
                color: Theme.of(
                  context,
                ).colorScheme.onSurface.withValues(alpha: 0.7),
              ),
            ),
          ),
          Expanded(
            child: Text(value, style: Theme.of(context).textTheme.bodyMedium),
          ),
        ],
      ),
    );
  }
}

IconData fileIcon(String mimeType) {
  final mt = mimeType.toLowerCase();
  if (mt.contains('pdf')) return Icons.picture_as_pdf_rounded;
  if (mt.contains('image')) return Icons.image_rounded;
  if (mt.contains('video')) return Icons.videocam_rounded;
  if (mt.contains('audio')) return Icons.audiotrack_rounded;
  if (mt.contains('spreadsheet') ||
      mt.contains('excel') ||
      mt.contains('csv')) {
    return Icons.table_chart_rounded;
  }
  if (mt.contains('presentation') || mt.contains('powerpoint')) {
    return Icons.slideshow_rounded;
  }
  if (mt.contains('document') ||
      mt.contains('word') ||
      mt.contains('msword')) {
    return Icons.article_rounded;
  }
  if (mt.contains('zip') || mt.contains('rar') || mt.contains('compressed')) {
    return Icons.folder_zip_rounded;
  }
  if (mt.contains('text')) return Icons.description_rounded;
  return Icons.insert_drive_file_rounded;
}

String formatFileSize(int bytes) {
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) return '${(bytes / 1024).toStringAsFixed(1)} KB';
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} MB';
}
