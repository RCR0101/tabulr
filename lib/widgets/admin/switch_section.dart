import 'package:flutter/material.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/design_constants.dart';
import '../../widgets/common/app_dialog.dart';
import 'admin_form.dart';

/// Confirms a pause and saves one row of the Student features card.
class SwitchSection extends StatefulWidget {
  const SwitchSection({
    super.key,
    required this.title,
    required this.icon,
    required this.off,
    required this.onText,
    required this.offText,
    required this.confirmTitle,
    required this.confirmMessage,
    required this.subject,
    required this.setOff,
    this.onChanged,
    this.pausedBy,
  });

  final String title;
  final String? pausedBy;
  final IconData icon;
  final bool off;
  final String onText;
  final String offText;
  final String confirmTitle;
  final String confirmMessage;
  final String subject;
  final Future<void> Function(bool off) setOff;

  /// The dashboard shows the state elsewhere too.
  final VoidCallback? onChanged;

  @override
  State<SwitchSection> createState() => _SwitchSectionState();
}

class _SwitchSectionState extends State<SwitchSection> with AdminForm {
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final color =
        widget.pausedBy != null
            ? AppDesign.warning(context)
            : widget.off
            ? AppDesign.danger(context)
            : AppDesign.success(context);
    final text = Theme.of(context).textTheme;
    return Row(
      children: [
        Icon(widget.icon, size: 20, color: color),
        const SizedBox(width: AppDesign.spacingSm + 4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(widget.title, style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
              const SizedBox(height: AppDesign.spacingXxs),
              Text(
                widget.pausedBy == null
                    ? (widget.off ? widget.offText : widget.onText)
                    : 'Paused by ${widget.pausedBy}. Saved setting is ${widget.off ? "off" : "on"}.',
                style: text.bodySmall?.copyWith(
                  color: widget.off ? color : AppDesign.muted(context),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: AppDesign.spacingSm),
        Switch(
          value: !widget.off,
          onChanged:
              _saving
                  ? null
                  : (on) async {
                    if (!on) {
                      final ok = await AppDialog.confirm(
                        context: context,
                        title: widget.confirmTitle,
                        message: widget.confirmMessage,
                        confirmLabel: 'Turn off',
                      );
                      if (!ok || !mounted || widget.off) return;
                    }
                    setStateIfMounted(() => _saving = true);
                    try {
                      await widget.setOff(!on);
                      widget.onChanged?.call();
                      ToastService.showSuccess(
                        widget.pausedBy == null
                            ? '${widget.subject} ${on ? 'on' : 'off'}'
                            : 'Setting saved. Paused by ${widget.pausedBy}.',
                      );
                    } catch (e) {
                      ToastService.showError('Could not change it: $e');
                    } finally {
                      setStateIfMounted(() => _saving = false);
                    }
                  },
        ),
      ],
    );
  }
}
