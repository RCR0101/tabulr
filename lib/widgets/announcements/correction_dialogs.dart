import 'package:flutter/material.dart';

import '../../utils/design_constants.dart';
import '../common/app_button.dart';
import '../common/app_dialog.dart';
import '../common/app_dropdown.dart';

class FlagDialog extends StatefulWidget {
  final Future<bool> Function(
    String reason,
    String? counterSourceUrl,
    String confidence,
  )
  onSubmit;

  const FlagDialog({super.key, required this.onSubmit});

  @override
  State<FlagDialog> createState() => _FlagDialogState();
}

class _FlagDialogState extends State<FlagDialog> {
  final _reasonController = TextEditingController();
  final _counterSourceController = TextEditingController();
  String _confidence = 'fairly_sure';
  bool _isSubmitting = false;

  @override
  void dispose() {
    _reasonController.dispose();
    _counterSourceController.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      _reasonController.text.trim().length >= 20 && !_isSubmitting;

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() => _isSubmitting = true);
    final counterSource = _counterSourceController.text.trim();
    final saved = await widget.onSubmit(
      _reasonController.text.trim(),
      counterSource.isNotEmpty ? counterSource : null,
      _confidence,
    );
    if (!mounted) return;
    if (saved) return AppDialog.closeIfOpen(context);
    setState(() => _isSubmitting = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final charCount = _reasonController.text.trim().length;

    return AppDialogFrame(
      title: 'Report a mistake',
      subtitle: 'Say what is wrong, and be specific',
      icon: Icons.flag_outlined,
      iconColor: theme.colorScheme.error,
      content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _reasonController,
              style: AppDesign.fieldText(context, size: 14),
              decoration: AppDesign.inputDecoration(
                context,
                label: 'Reason *',
                hint: 'Describe what is incorrect and why…',
              ).copyWith(
                helperText:
                    charCount < 20
                        ? '${20 - charCount} more characters needed'
                        : null,
              ),
              // Mirrors the bound submitFlag enforces (functions/index.js
              // LIMITS), so over-long text is stopped here, not by an error.
              maxLength: 500,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _counterSourceController,
              style: AppDesign.fieldText(context, size: 14),
              decoration: AppDesign.inputDecoration(
                context,
                label: 'Counter-source URL (optional)',
                hint: 'Link to correct information…',
              ).copyWith(counterText: ''),
              maxLength: 500,
              keyboardType: TextInputType.url,
            ),
            const SizedBox(height: 12),
            AppDropdown<String>(
              isExpanded: true,
              value: _confidence,
              decoration: AppDesign.inputDecoration(
                context,
                label: 'How sure are you?',
              ),
              items: const [
                DropdownMenuItem(value: 'certain', child: Text('Certain')),
                DropdownMenuItem(
                  value: 'fairly_sure',
                  child: Text('Fairly sure'),
                ),
              ],
              onChanged:
                  (v) => setState(() => _confidence = v ?? 'fairly_sure'),
            ),
          ],
        ),
      actions: [
                AppButton(
                  label: 'Cancel',
                  variant: AppButtonVariant.ghost,
                  onTap: () => Navigator.pop(context),
                ),
                AppButton(
                  label: 'Send report',
                  variant: AppButtonVariant.danger,
                  isLoading: _isSubmitting,
                  onTap: _canSubmit ? _submit : null,
                ),
              ],
    );
  }
}

class AcceptCorrectionDialog extends StatefulWidget {
  final Future<bool> Function(String correctionText, String? correctionSource)
  onSubmit;

  const AcceptCorrectionDialog({super.key, required this.onSubmit});

  @override
  State<AcceptCorrectionDialog> createState() =>
      _AcceptCorrectionDialogState();
}

class _AcceptCorrectionDialogState extends State<AcceptCorrectionDialog> {
  final _correctionController = TextEditingController();
  final _sourceController = TextEditingController();
  bool _isSubmitting = false;

  @override
  void dispose() {
    _correctionController.dispose();
    _sourceController.dispose();
    super.dispose();
  }

  bool get _canSubmit =>
      _correctionController.text.trim().isNotEmpty && !_isSubmitting;

  Future<void> _submit() async {
    if (!_canSubmit) return;
    setState(() => _isSubmitting = true);
    final source = _sourceController.text.trim();
    final saved = await widget.onSubmit(
      _correctionController.text.trim(),
      source.isNotEmpty ? source : null,
    );
    if (!mounted) return;
    if (saved) return AppDialog.closeIfOpen(context);
    setState(() => _isSubmitting = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return AppDialogFrame(
      title: 'Correct this post',
      subtitle: 'The right information shows next to the original',
      icon: Icons.edit_note_rounded,
      content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: theme.colorScheme.error.withValues(alpha: 0.05),
                borderRadius: AppDesign.cardBorderRadius(context),
              ),
              child: Text(
                'If a correction is accepted, the person who posted loses some reputation.',
                style: TextStyle(fontSize: 12, color: theme.colorScheme.error),
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              controller: _correctionController,
              style: AppDesign.fieldText(context, size: 14),
              decoration: AppDesign.inputDecoration(
                context,
                label: 'Correct information *',
                hint: 'What is the correct information?',
              ),
              maxLength: 2000,
              maxLines: 3,
              textCapitalization: TextCapitalization.sentences,
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _sourceController,
              style: AppDesign.fieldText(context, size: 14),
              decoration: AppDesign.inputDecoration(
                context,
                label: 'Source URL (optional)',
                hint: 'Link to correct source…',
              ).copyWith(counterText: ''),
              maxLength: 500,
              keyboardType: TextInputType.url,
            ),
          ],
        ),
      actions: [
                AppButton(
                  label: 'Cancel',
                  variant: AppButtonVariant.ghost,
                  onTap: () => Navigator.pop(context),
                ),
                AppButton(
                  label: 'Save correction',
                  isLoading: _isSubmitting,
                  onTap: _canSubmit ? _submit : null,
                ),
              ],
    );
  }
}
