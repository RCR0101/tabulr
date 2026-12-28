import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../services/data/acad_drives_service.dart';
import '../../services/data/drive_zip.dart';
import '../../utils/design_constants.dart';
import '../common/app_dialog.dart';
import '../common/app_button.dart';

/// The files a zip download left out, each with a plain reason and, where
/// there is a link, a button to open that one file directly.
Future<bool?> showDownloadFailures(
  BuildContext context,
  List<DownloadFailure> failures, {
  int retryCount = 0,
}) {
  final text = Theme.of(context).textTheme;
  return AppDialog.adaptive<bool>(
    context: context,
    title:
        '${failures.length} ${failures.length == 1 ? 'file' : 'files'} not in the zip',
    icon: Icons.error_outline_rounded,
    iconColor: AppDesign.warning(context),
    actions: [
      Builder(
        builder:
            (ctx) => AppButton(
              label: 'Close',
              variant: AppButtonVariant.ghost,
              onTap: () => Navigator.pop(ctx, false),
            ),
      ),
      if (retryCount > 0)
        Builder(
          builder:
              (ctx) => AppButton(
                label:
                    'Retry $retryCount ${retryCount == 1 ? 'file' : 'files'}',
                onTap: () => Navigator.pop(ctx, true),
              ),
        ),
    ],
    content: ListView.separated(
      shrinkWrap: true,
      padding: EdgeInsets.zero,
      physics: const NeverScrollableScrollPhysics(),
      itemCount: failures.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final f = failures[i];
        final slash = f.path.lastIndexOf('/');
        return ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            f.path.substring(slash + 1),
            style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (slash > 0)
                Text(
                  f.path.substring(0, slash),
                  style: text.bodySmall?.copyWith(
                    color: AppDesign.muted(context),
                  ),
                ),
              Text(
                f.reason,
                style: text.bodySmall?.copyWith(
                  color: AppDesign.warning(context),
                ),
              ),
            ],
          ),
          trailing:
              f.url == null
                  ? null
                  : IconButton(
                    tooltip: 'Open this file',
                    icon: const Icon(Icons.open_in_new_rounded),
                    onPressed:
                        () => launchUrl(
                          Uri.parse(AcadDrivesService.withToken(f.url!)),
                          mode: LaunchMode.externalApplication,
                        ),
                  ),
        );
      },
    ),
  );
}
