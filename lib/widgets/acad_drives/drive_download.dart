import '../../services/data/student_features.dart';
import '../../utils/design_constants.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../services/data/acad_drives_service.dart';
import '../../services/data/drive_zip.dart';
import '../../services/ui/secure_logger.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/web_utils.dart' as web;
import '../common/app_button.dart';
import '../common/app_dialog.dart';
import 'download_failures_dialog.dart';

/// One coordinator per drive browser. The open folder and filters stay on the page.
class DriveDownload {
  DriveDownload(this.service);
  final AcadDrivesService service;
  bool _busy = false;
  bool get busy => _busy;

  Future<void> start(BuildContext context, String name, DriveZip zip) async {
    if (!StudentFeature.zip.enabled) {
      ToastService.showInfo('Bulk downloads are paused.');
      return;
    }
    if (!kIsWeb) {
      ToastService.showError('Mass download is only available on web');
      return;
    }
    if (_busy) return;
    _busy = true;
    try {
      if (zip.total == 0) {
        ToastService.showError(
          'None of these files can be downloaded',
          actionLabel: 'See why',
          onAction: _review(context, name, zip),
        );
        return;
      }

      final bytes = await AppDialog.open<Uint8List>(
        context: context,
        dismissible: false,
        builder: (_) => _Progress(name: name, zip: zip, service: service),
      );
      if (!context.mounted || zip.cancelled || !StudentFeature.zip.enabled) return;
      if (zip.fetched == 0 && zip.failures.isNotEmpty) {
        ToastService.showError(
          'None of the ${zip.failures.length} files could be downloaded',
          actionLabel: 'See why',
          onAction: _review(context, name, zip),
        );
        return;
      }
      if (bytes == null) {
        ToastService.showError(
          'Could not create the zip. Check your connection and try again.',
        );
        return;
      }

      final sanitized = name.replaceAll(RegExp(r'[^\w\s\-.]'), '_');
      web.downloadBlob(bytes, '$sanitized.zip');
      if (zip.failures.isEmpty) {
        ToastService.showSuccess('Downloaded ${zip.fetched} files');
      } else {
        ToastService.showWarning(
          'Downloaded ${zip.fetched} files. ${zip.failures.length} are missing from the zip.',
          actionLabel: 'See which',
          onAction: _review(context, name, zip),
        );
      }
    } catch (e) {
      SecureLogger.error('UI', 'Download failed', e);
      ToastService.showError(
        'The download didn’t finish. Check your connection and try again.',
      );
    } finally {
      _busy = false;
    }
  }

  VoidCallback _review(BuildContext context, String name, DriveZip zip) {
    final failures = zip.failures;
    final retry = zip.retryBatch();
    return () async {
      if (!context.mounted || busy) return;
      final again = await showDownloadFailures(
        context,
        failures,
        retryCount: retry.total,
      );
      if (again == true && context.mounted) {
        await start(
          context,
          name.endsWith(' (retry)') ? name : '$name (retry)',
          retry,
        );
      }
    };
  }
}

class _Progress extends StatefulWidget {
  const _Progress({
    required this.name,
    required this.zip,
    required this.service,
  });
  final String name;
  final DriveZip zip;
  final AcadDrivesService service;

  @override
  State<_Progress> createState() => _ProgressState();
}

class _ProgressState extends State<_Progress> {
  int done = 0;
  bool encoding = false;

  @override
  void initState() {
    super.initState();
    StudentFeatures.instance.addListener(_checkAccess);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _checkAccess();
      if (!widget.zip.cancelled) _run();
    });
  }

  void _checkAccess() {
    if (StudentFeature.zip.enabled || widget.zip.cancelled) return;
    widget.zip.cancelled = true;
    _finish(null);
    ToastService.showInfo('Bulk downloads are paused.');
  }

  @override
  void dispose() {
    StudentFeatures.instance.removeListener(_checkAccess);
    super.dispose();
  }

  Future<void> _run() async {
    final zip = widget.zip;
    Uint8List? bytes;
    try {
      await widget.service.ensureFileToken();
      if (!mounted || zip.cancelled) return;
      await zip.fetch((count) {
        if (mounted && !zip.cancelled) setState(() => done = count);
      });
      if (!mounted || zip.cancelled) return;
      if (zip.fetched > 0) {
        setState(() => encoding = true);
        await WidgetsBinding.instance.endOfFrame;
        if (!mounted || zip.cancelled) return;
        bytes = await zip.encode();
      }
    } catch (e) {
      SecureLogger.error('UI', 'Zip preparation failed', e);
    }
    if (mounted && !zip.cancelled) _finish(bytes);
  }

  void _finish(Uint8List? result) {
    final route = ModalRoute.of(context);
    if (route == null || !route.isActive) return;
    final navigator = Navigator.of(context);
    if (route.isCurrent) {
      navigator.pop(result);
    } else {
      navigator.removeRoute(route, result);
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.zip.total;
    return PopScope(
      canPop: false,
      child: AppDialogFrame(
        title: 'Making your zip',
        icon: Icons.folder_zip_outlined,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              encoding
                  ? 'Creating zip…'
                  : done == 0
                  ? (total == 1
                      ? 'Preparing 1 file…'
                      : 'Preparing $total files…')
                  : 'Downloading $done/$total files…',
            ),
            const SizedBox(height: 12),
            LinearProgressIndicator(
              value: encoding || done == 0 ? null : done / total,
              minHeight: 6,
              borderRadius: AppDesign.pillBorderRadius,
            ),
            const SizedBox(height: 12),
            Text(widget.name, style: Theme.of(context).textTheme.bodySmall),
          ],
        ),
        actions: [
          AppButton(
            label: 'Cancel',
            variant: AppButtonVariant.ghost,
            onTap: () {
              widget.zip.cancelled = true;
              _finish(null);
              ToastService.showInfo('Download cancelled');
            },
          ),
        ],
      ),
    );
  }
}
