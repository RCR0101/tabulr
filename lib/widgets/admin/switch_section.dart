import 'package:flutter/material.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/design_constants.dart';
import '../../widgets/common/app_dialog.dart';
import 'admin_form.dart';

/// Turns one feature off for everyone, after asking.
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
    required this.onChanged,
  });

  final String title;
  final IconData icon;
  final bool off;
  final String onText;
  final String offText;
  final String confirmTitle;
  final String confirmMessage;
  final String subject;
  final Future<void> Function(bool off) setOff;

  /// The dashboard shows the state elsewhere too.
  final VoidCallback onChanged;

  @override
  State<SwitchSection> createState() => _SwitchSectionState();
}

class _SwitchSectionState extends State<SwitchSection> with AdminForm {
  bool _saving = false;

  @override
  Widget build(BuildContext context) {
    final color = widget.off ? AppDesign.danger(context) : AppDesign.success(context);
    return buildSection(
      title: widget.title,
      icon: widget.icon,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                widget.off ? widget.offText : widget.onText,
                style: TextStyle(fontSize: 13, color: color, fontWeight: FontWeight.w600),
              ),
            ),
            Switch(
              value: !widget.off,
              onChanged: _saving
                  ? null
                  : (on) async {
                      if (!on) {
                        final ok = await AppDialog.confirm(
                          context: context,
                          title: widget.confirmTitle,
                          message: widget.confirmMessage,
                          confirmLabel: 'Turn off',
                        );
                        if (!ok) return;
                      }
                      setStateIfMounted(() => _saving = true);
                      try {
                        await widget.setOff(!on);
                        widget.onChanged();
                        ToastService.showSuccess('${widget.subject} ${on ? 'on' : 'off'}');
                      } catch (e) {
                        ToastService.showError('Could not change it: $e');
                      } finally {
                        setStateIfMounted(() => _saving = false);
                      }
                    },
            ),
          ],
        ),
      ],
    );
  }
}
