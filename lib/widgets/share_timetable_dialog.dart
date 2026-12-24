import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/timetable.dart';
import '../services/data/auth_service.dart';
import '../services/data/timetable_sharing_service.dart';
import '../utils/app_routes.dart';
import '../services/ui/toast_service.dart';
import '../utils/design_constants.dart';
import 'common/app_button.dart';
import 'common/app_dialog.dart';

class ShareTimetableDialog extends StatefulWidget {
  final Timetable timetable;

  const ShareTimetableDialog({super.key, required this.timetable});

  static Future<String?> show(BuildContext context, Timetable timetable) =>
      AppDialog.open<String>(
        context: context,
        builder: (_) => ShareTimetableDialog(timetable: timetable),
      );

  @override
  State<ShareTimetableDialog> createState() => _ShareTimetableDialogState();
}

class _ShareTimetableDialogState extends State<ShareTimetableDialog> {
  String? _code;
  bool _isRevoking = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _code = widget.timetable.shareId;
    _upload();
  }

  Future<void> _upload() async {
    if (_code == null) return;
    try {
      await TimetableSharingService().uploadShare(_code!, widget.timetable);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Could not share this timetable. Try again.';
        });
      }
    }
  }

  Future<void> _revoke() async {
    final confirmed = await AppDialog.confirm(
      context: context,
      title: 'Make a new link?',
      message:
          'The current link will stop working for everyone who has it.',
      confirmLabel: 'Make a new link',
      isDangerous: true,
    );
    if (!confirmed || !mounted) return;

    setState(() {
      _isRevoking = true;
      _error = null;
    });
    try {
      final newCode = await TimetableSharingService().revokeAndReshare(
        widget.timetable,
      );
      if (mounted) {
        setState(() {
          _code = newCode;
          _isRevoking = false;
        });
        ToastService.showSuccess(
          'New link ready. The old one no longer works.',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Could not make a new link. Try again.';
          _isRevoking = false;
        });
      }
    }
  }

  void _copy() {
    Clipboard.setData(ClipboardData(text: AppRoutes.shareUrl(_code!)));
    ToastService.showSuccess('Link copied');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final code = _code;
    return AppDialogFrame(
      title: 'Share timetable',
      subtitle: 'Anyone at BITS with the link can add a copy of it',
      icon: Icons.ios_share_rounded,
      content:
          _error != null
              ? Text(_error!, style: TextStyle(color: scheme.error))
              : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (code != null)
                    Container(
                      padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: AppDesign.buttonBorderRadius(context),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: SelectableText(AppRoutes.shareUrl(code)),
                          ),
                          IconButton(
                            icon: const Icon(Icons.copy_rounded, size: 20),
                            tooltip: 'Copy',
                            onPressed: _copy,
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 12),
                  Text(
                    'Shared with someone by mistake? A new link stops this one '
                    'from working.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                  TextButton.icon(
                    onPressed: code == null || _isRevoking ? null : _revoke,
                    style: TextButton.styleFrom(
                      foregroundColor: scheme.error,
                      padding: EdgeInsets.zero,
                    ),
                    icon:
                        _isRevoking
                            ? const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                            : const Icon(Icons.link_off_rounded, size: 18),
                    label: const Text('Make a new link'),
                  ),
                ],
              ),
      actions: [
        AppButton(
          label: 'Close',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.pop(context, code),
        ),
        if (code != null)
          AppButton(
            label: 'Copy link',
            icon: Icons.copy_rounded,
            onTap: _copy,
          ),
      ],
    );
  }
}

class ImportTimetableDialog extends StatefulWidget {
  /// Fills in the code and looks it up, when the app was opened on a
  /// `/s/<code>` link.
  final String? initialCode;

  const ImportTimetableDialog({super.key, this.initialCode});

  static Future<SharedTimetableData?> show(
    BuildContext context, {
    String? initialCode,
  }) async {
    // shared_timetables is BITS-only in the rules.
    if (!AuthService().isBitsAccount) {
      ToastService.showInfo('Sign in with your BITS email to open shared timetables.');
      return null;
    }
    return AppDialog.open<SharedTimetableData>(
      context: context,
      builder: (_) => ImportTimetableDialog(initialCode: initialCode),
    );
  }

  @override
  State<ImportTimetableDialog> createState() => _ImportTimetableDialogState();
}

class _ImportTimetableDialogState extends State<ImportTimetableDialog> {
  final _controller = TextEditingController();
  final _name = TextEditingController();
  bool _isLoading = false;
  SharedTimetableData? _preview;
  String? _error;

  @override
  void initState() {
    super.initState();
    if (widget.initialCode != null) {
      _controller.text = widget.initialCode!;
      _lookup();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _name.dispose();
    super.dispose();
  }

  void _import() {
    final name = _name.text.trim();
    Navigator.pop(context, name.isEmpty ? _preview : _preview!.named(name));
  }

  Future<void> _lookup() async {
    // People paste the whole link, because that is what they were given.
    final code = AppRoutes.shareCodeInText(_controller.text);
    if (code == null) return;

    setState(() {
      _isLoading = true;
      _error = null;
      _preview = null;
    });

    try {
      final data = await TimetableSharingService().fetchSharedTimetable(code);
      if (!mounted) return;
      if (data == null) {
        setState(() {
          _error = 'No timetable found for this link';
          _isLoading = false;
        });
      } else {
        _name.text = data.name;
        setState(() {
          _preview = data;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          // Shares are readable by BITS accounts only (firestore.rules); a
          // personal Google account gets a denial, not a missing link.
          _error = e is FormatException
              ? e.message
              : e is FirebaseException && e.code == 'permission-denied'
                  ? 'Shared timetables open only for BITS accounts. Sign out '
                      'and sign in with your BITS Google account to add it.'
                  : 'Error looking up that link';
          _isLoading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final preview = _preview;
    return AppDialogFrame(
      title: 'Add a shared timetable',
      subtitle: 'Paste the link a friend sent you',
      icon: Icons.download_rounded,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _controller,
            decoration: AppDesign.inputDecoration(
              context,
              label: 'Link or code',
            ),
            onChanged: (_) => setState(() => _preview = null),
            onSubmitted: (_) => _lookup(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 12),
            Text(_error!, style: TextStyle(color: scheme.error)),
          ],
          if (preview != null) ...[
            const SizedBox(height: 20),
            Text(
              'From ${preview.ownerName}, ${preview.campus}  ·  '
              '${preview.sections.length} sections',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              maxLength: 60,
              decoration: AppDesign.inputDecoration(
                context,
                label: 'Save it as',
              ).copyWith(counterText: ''),
              onSubmitted: (_) => _import(),
            ),
          ],
        ],
      ),
      actions: [
        AppButton(
          label: 'Cancel',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.pop(context),
        ),
        if (preview != null)
          AppButton(label: 'Add timetable', onTap: _import)
        else
          AppButton(
            label: 'Find it',
            isLoading: _isLoading,
            onTap: _controller.text.trim().isEmpty ? null : _lookup,
          ),
      ],
    );
  }
}
