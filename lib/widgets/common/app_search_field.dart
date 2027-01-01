import 'package:flutter/material.dart';
import '../../utils/design_constants.dart';

/// The app's search field, with a clear button when [controller] has text.
class AppSearchField extends StatefulWidget {
  /// Omit for a transient query. The caller owns any supplied controller.
  final TextEditingController? controller;
  final String hint;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final FocusNode? focusNode;

  /// Custom clear handler for the trailing clear button. When null, the button
  /// clears the controller and fires [onChanged] with an empty string.
  final VoidCallback? onClear;

  /// Compact variant (smaller radius/padding) for toolbars and inline forms.
  final bool dense;
  final bool autofocus;

  const AppSearchField({
    super.key,
    this.controller,
    this.hint = 'Search…',
    this.onChanged,
    this.onSubmitted,
    this.focusNode,
    this.onClear,
    this.dense = false,
    this.autofocus = false,
  });

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  late final _own = FocusNode();
  FocusNode get _focus => widget.focusNode ?? _own;

  TextEditingController? _local;
  TextEditingController get controller =>
      widget.controller ?? (_local ??= TextEditingController());

  @override
  void didUpdateWidget(AppSearchField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != null && widget.controller == null) {
      controller.value = oldWidget.controller!.value;
    }
  }

  @override
  void dispose() {
    _local?.dispose();
    _own.dispose();
    super.dispose();
  }

  void _clear() {
    // Or a phone's keyboard closes just as the next search is typed.
    _focus.requestFocus();
    if (widget.onClear != null) {
      widget.onClear!();
    } else {
      controller.clear();
      widget.onChanged?.call('');
    }
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        return TextField(
          controller: controller,
          autofocus: widget.autofocus,
          focusNode: _focus,
          onChanged: widget.onChanged,
          onSubmitted: widget.onSubmitted,
          style: AppDesign.fieldText(context, size: widget.dense ? 13 : 14),
          decoration: AppDesign.inputDecoration(
            context,
            hint: widget.hint,
            dense: widget.dense,
            prefixIcon: Icon(Icons.search_rounded, size: AppDesign.iconSizeMd),
            suffixIcon:
                value.text.isEmpty
                    ? null
                    : IconButton(
                      icon: Icon(
                        Icons.close_rounded,
                        size: AppDesign.iconSizeMd,
                      ),
                      tooltip: 'Clear',
                      onPressed: _clear,
                    ),
          ),
        );
      },
    );
  }
}
