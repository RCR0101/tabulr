import 'app_button_styles.dart';
import 'package:flutter/material.dart';
import '../../utils/design_constants.dart';
import 'app_dialog.dart';

/// Shows the active order and returns a typed selection. The host owns any
/// persistence. The dialog closes before the callback can start async work.
class AppSortButton<T extends Object> extends StatelessWidget {
  const AppSortButton({
    super.key,
    required this.title,
    required this.value,
    required this.labels,
    required this.onChanged,
    this.iconFor,
  });

  final String title;
  final T value;
  final Map<T, String> labels;
  final IconData Function(T)? iconFor;
  final ValueChanged<T> onChanged;

  Future<void> _open(BuildContext context) async {
    final selected = await AppDialog.adaptive<T>(
      context: context,
      title: title,
      icon: Icons.sort_rounded,
      content: Builder(
        builder:
            (dialog) => Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final item in labels.entries)
                  AppDialogOption(
                    icon: iconFor?.call(item.key),
                    title: item.value,
                    selected: item.key == value,
                    onTap: () => Navigator.pop(dialog, item.key),
                  ),
              ],
            ),
      ),
    );
    if (context.mounted && selected != null && selected != value) {
      onChanged(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    assert(labels.containsKey(value), 'Provide a label for the current order');
    return TextButton.icon(
      onPressed: () => _open(context),
      icon: Icon(
        iconFor?.call(value) ?? Icons.swap_vert_rounded,
        size: AppDesign.iconSizeSm,
      ),
      label: Text(
        labels[value] ?? title,
        overflow: TextOverflow.ellipsis,
        maxLines: 1,
      ),
      style: AppButtonStyles.compact,
    );
  }
}
