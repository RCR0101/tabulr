import 'package:flutter/material.dart';

import '../../models/acad_file.dart';
import '../../utils/datetime_utils.dart';
import '../common/app_dialog.dart';
import 'file_card.dart';

Future<void> showAcadFileInfo(BuildContext context, AcadFile file) {
  return AppDialog.adaptive(
    context: context,
    title: file.name,
    icon: Icons.info_outline,
    content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          InfoRow('Size', formatFileSize(file.size)),
          InfoRow('Uploaded', switch (file.uploadedAt) {
              final at? => formatDayMonthYear(at),
              null => 'Unknown',
            }),

          if (file.contributor case final contributor?)
            InfoRow('Contributor', contributor),

          if (file.driveName case final drive?) InfoRow('Drive', drive),

          if (file.courseCodes?.firstOrNull case final code?)
            InfoRow('Course', code),

          if (file.tags.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text(
              'Tags',
              style: Theme.of(
                context,
              ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children:
                  file.tags
                      .map(
                        (tag) => Chip(
                          label: Text(
                            tag,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          backgroundColor:
                              Theme.of(
                                context,
                              ).colorScheme.secondaryContainer,
                        ),
                      )
                      .toList(),
            ),
          ],
        ],
      ),
  );
}
