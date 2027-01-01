import '../services/data/student_features.dart';
import 'common/app_button_styles.dart';
import '../services/ui/native_share.dart';
import 'package:firebase_core/firebase_core.dart' show FirebaseException;
import 'package:flutter/material.dart';
import '../constants/app_constants.dart';
import '../models/timetable.dart';
import '../services/data/auth_service.dart';
import '../services/data/timetable_sharing_service.dart';
import '../utils/app_routes.dart';
import '../services/ui/toast_service.dart';
import '../utils/design_constants.dart';
import 'common/app_button.dart';
import 'shared_links.dart';
import 'common/app_dialog.dart';
import 'common/tabulr_mark.dart';

class ShareTimetableDialog extends StatefulWidget {
  final Timetable timetable;

  /// Saves a replacement link's code. Called at once, because the pop-up can be
  /// closed in ways that return nothing.
  final Future<void> Function(String code) onNewCode;

  const ShareTimetableDialog({
    super.key,
    required this.timetable,
    required this.onNewCode,
  });

  static Future<void> show(
    BuildContext context,
    Timetable timetable, {
    required Future<void> Function(String code) onNewCode,
  }) => AppDialog.open<void>(
    context: context,
    builder:
        (_) => ShareTimetableDialog(timetable: timetable, onNewCode: onNewCode),
  );

  @override
  State<ShareTimetableDialog> createState() => _ShareTimetableDialogState();
}

class _ShareTimetableDialogState extends State<ShareTimetableDialog> with WatchStudentFeatures {
  late String _code = widget.timetable.shareId!;

  /// The link opens something. Until then it isn't shown.
  bool _ready = false;
  bool _isRevoking = false;
  String? _error;

  /// What failed, for "Try again".
  VoidCallback? _retry;

  @override
  void initState() {
    super.initState();
    _upload();
  }

  Future<void> _upload() async {
    setState(() => _error = null);
    try {
      final save = widget.onNewCode;
      final code = await TimetableSharingService()
          .publish(widget.timetable.copyWith(shareId: () => _code))
          .timeout(AppDurations.saveTimeout);
      if (_code != code) {
        _code = code;
        await save(code);
      }
      if (mounted) setState(() => _ready = true);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error =
              'Could not share this timetable. Check your connection and try again.';
          _retry = _upload;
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
    if (confirmed && mounted) await _replaceLink();
  }

  Future<void> _replaceLink() async {
    // Out of reach once the pop-up is closed.
    final save = widget.onNewCode;
    setState(() {
      _isRevoking = true;
      _error = null;
    });
    try {
      final newCode = await TimetableSharingService()
          .revokeAndReshare(widget.timetable.copyWith(shareId: () => _code))
          .timeout(AppDurations.saveTimeout);
      await save(newCode);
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
          _error =
              'Could not make a new link. Check your connection and try again.';
          _retry = _replaceLink;
          _isRevoking = false;
        });
      }
    }
  }

  void _copy() => ToastService.copy(AppRoutes.shareUrl(_code), 'Link copied');

  @override
  Widget build(BuildContext context) {
    if (!StudentFeature.sharing.enabled) {
      return AppDialogFrame(title: 'Sharing paused',
        content: const Text('Manage existing links from My timetables.'),
        actions: [TextButton(onPressed: () => Navigator.pop(context), child: const Text('Close'))]);
    }
    final scheme = Theme.of(context).colorScheme;
    return AppDialogFrame(
      title: 'Share timetable',
      subtitle: 'Anyone who signs in with the link can add a copy of it',
      icon: Icons.ios_share_rounded,
      content:
          _error != null
              ? Text(_error!, style: TextStyle(color: scheme.error))
              : !_ready
              ? const Center(child: TileLoader())
              : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.fromLTRB(16, 6, 6, 6),
                    decoration: BoxDecoration(
                      color: AppDesign.cardColor(context),
                      borderRadius: AppDesign.buttonBorderRadius(context),
                    ),
                    child: SelectableText(AppRoutes.shareUrl(_code)),
                  ),
                  const SizedBox(height: 12),
                  Text('Creating a replacement link stops the current one from working.',
                    style: TextStyle(color: scheme.onSurfaceVariant)),
                  Wrap(children: [
                    TextButton.icon(
                      onPressed: _isRevoking ? null : () async {
                        await showSharedLinks(context, [widget.timetable]);
                        // A revoked link must not remain available for copying.
                        if (context.mounted) Navigator.pop(context);
                      },
                      icon: const Icon(Icons.link),
                      label: const Text('Manage shared links'),
                    ),
                    TextButton.icon(
                      onPressed: _isRevoking ? null : _revoke,
                      style: AppButtonStyles.danger(context),
                      icon:
                          _isRevoking
                              ? const SizedBox.square(
                                dimension: 16,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                              : const Icon(Icons.link_off_rounded, size: 18),
                      label: const Text('Make a new link'),
                    ),
                  ]),
                ],
              ),
      actions: [
        AppButton(
          label: 'Close',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.pop(context),
        ),
        if (_ready && !_isRevoking && _error == null)
          AppButton(
            label: 'Share link',
            variant: AppButtonVariant.secondary,
            icon: Icons.ios_share,
            onTap: () => shareText(AppRoutes.shareUrl(_code)),
          ),
        if (_error != null)
          AppButton(label: 'Try again', onTap: _retry)
        else if (_ready && !_isRevoking)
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

  /// Why a timetable that was found can't be used, or null when it can.
  final String? Function(SharedTimetableData shared)? problemWith;

  const ImportTimetableDialog({super.key, this.initialCode, this.problemWith});

  static Future<SharedTimetableData?> show(
    BuildContext context, {
    String? initialCode,
    String? Function(SharedTimetableData shared)? problemWith,
  }) async {
    // shared_timetables needs a sign-in in the rules.
    if (!AuthService().isAuthenticated) {
      ToastService.showInfo('Sign in with Google to open shared timetables.');
      return null;
    }
    return AppDialog.open<SharedTimetableData>(
      context: context,
      builder:
          (_) => ImportTimetableDialog(
            initialCode: initialCode,
            problemWith: problemWith,
          ),
    );
  }

  @override
  State<ImportTimetableDialog> createState() => _ImportTimetableDialogState();
}

class _ImportTimetableDialogState extends State<ImportTimetableDialog> with WatchStudentFeatures {
  @override
  void featuresChanged() {
    if (!StudentFeature.links.enabled && _preview != null && !_preview!.code.contains('.')) {
      _preview = null;
      _error = 'Shared links are paused.';
    }
    super.featuresChanged();
  }
  final _controller = TextEditingController();
  final _codeFocus = FocusNode();
  int _lookupId = 0;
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
    _codeFocus.dispose();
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
    final request = ++_lookupId;
    final code = AppRoutes.shareCodeInText(_controller.text);
    if (code == null) {
      _codeFocus.requestFocus();
      setState(() {
        _preview = null;
        _error = 'Enter a Tabulr timetable link or code.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
      _preview = null;
    });

    try {
      final data = await TimetableSharingService().fetchSharedTimetable(code);
      if (!mounted || request != _lookupId) return;
      final problem =
          data == null
              ? 'No timetable found for this link'
              : widget.problemWith?.call(data);
      if (data == null || problem != null) {
        setState(() {
          _error = problem;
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
      if (mounted && request == _lookupId) {
        setState(() {
          _error = e is FormatException
              ? e.message
              : e is FirebaseException && e.code == 'permission-denied'
                  ? 'This link won\'t open with this account. Ask whoever sent it to share the timetable again.'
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
      subtitle: 'Paste the link a friend sent you. They make it in Tabulr: open the timetable, then Share timetable.',
      icon: Icons.download_rounded,
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _controller,
            focusNode: _codeFocus,
            decoration: AppDesign.inputDecoration(
              context,
              label: 'Link or code',
            ),
            onChanged: (_) => setState(() {
              _lookupId++;
              _preview = null;
              _error = null;
              _isLoading = false;
            }),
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
