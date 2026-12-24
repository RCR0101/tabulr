import 'package:flutter/material.dart';

import '../../services/ui/responsive_service.dart';
import '../../utils/design_constants.dart';
import 'app_search_field.dart';

/// The app's only dropdown: a small rounded box for filters, or a full form
/// field when given a [decoration]. Lists too long to scan open with a search.
class AppDropdown<T> extends StatefulWidget {
  const AppDropdown({
    super.key,
    required this.value,
    required this.items,
    required this.onChanged,
    this.decoration,
    this.hint,
    this.width,
    this.height = 34,
    this.isExpanded = false,
    this.icon,
    this.textStyle,
  });

  final T? value;
  final List<DropdownMenuItem<T>> items;
  final ValueChanged<T?>? onChanged;

  /// Label, hint and icons for a form field. [width] and [height] are ignored.
  final InputDecoration? decoration;
  final Widget? hint;

  /// Null sizes the box to its content.
  final double? width;
  final double height;

  final bool isExpanded;
  final Widget? icon;
  final TextStyle? textStyle;

  static const searchAbove = 12;

  @override
  State<AppDropdown<T>> createState() => _AppDropdownState<T>();
}

class _AppDropdownState<T> extends State<AppDropdown<T>> {
  bool _focused = false;

  bool get _enabled => widget.onChanged != null && widget.items.isNotEmpty;

  static String? _labelOf(Widget child) =>
      child is Text ? child.data ?? child.textSpan?.toPlainText() : null;

  /// Only rows of plain text can be searched.
  bool get _searchable =>
      widget.items.length > AppDropdown.searchAbove &&
      widget.items.every((i) => _labelOf(i.child) != null);

  Future<void> _openSearch() async {
    final box = context.findRenderObject()! as RenderBox;
    final list = _SearchList<T>(
      items: [for (final i in widget.items) (_labelOf(i.child)!, i)],
      value: widget.value,
    );
    final DropdownMenuItem<T>? picked;
    if (ResponsiveService.isMobile(context)) {
      picked = await showModalBottomSheet(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        showDragHandle: true,
        builder:
            (context) => Padding(
              padding: MediaQuery.viewInsetsOf(context),
              child: SizedBox(
                height: MediaQuery.sizeOf(context).height * 0.6,
                child: list,
              ),
            ),
      );
    } else {
      final field = box.localToGlobal(Offset.zero) & box.size;
      picked = await showDialog(
        context: context,
        barrierColor: Colors.transparent,
        builder: (context) {
          final screen = MediaQuery.sizeOf(context);
          final width = field.width.clamp(300.0, 480.0);
          const height = 380.0;
          return Stack(
            children: [
              Positioned(
                left: field.left.clamp(8.0, screen.width - width - 8),
                // Below the field, or as low as fits.
                top: (field.bottom + 4).clamp(
                  8.0,
                  (screen.height - height - 8).clamp(8.0, double.infinity),
                ),
                width: width,
                height: height.clamp(0.0, screen.height - 16),
                child: Material(
                  color: Theme.of(context).colorScheme.surfaceContainer,
                  elevation: 6,
                  borderRadius: AppDesign.cardBorderRadius(context),
                  clipBehavior: Clip.antiAlias,
                  child: list,
                ),
              ),
            ],
          );
        },
      );
    }
    if (picked != null && mounted) widget.onChanged?.call(picked.value);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final decoration = widget.decoration;
    final style =
        widget.textStyle ??
        // From the text theme, or it falls back to the platform's font.
        Theme.of(context).textTheme.bodyMedium?.copyWith(
          fontSize: decoration == null ? 13 : null,
          color: scheme.onSurface,
        );
    final selected =
        widget.items.where((i) => i.value == widget.value).firstOrNull;
    final hintText = decoration?.hintText;
    final hint =
        widget.hint ??
        (hintText == null
            ? null
            : Text(
              hintText,
              overflow: TextOverflow.ellipsis,
              style: decoration!.hintStyle ?? style?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ));

    Widget control;
    if (_searchable) {
      control = Row(
        mainAxisSize:
            widget.isExpanded || widget.width != null || decoration != null
                ? MainAxisSize.max
                : MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: DefaultTextStyle.merge(
              style: style,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              child: selected?.child ?? hint ?? const SizedBox.shrink(),
            ),
          ),
          widget.icon ??
              Icon(
                Icons.arrow_drop_down,
                color:
                    _enabled
                        ? scheme.onSurfaceVariant
                        : Theme.of(context).disabledColor,
              ),
        ],
      );
    } else {
      control = DropdownButtonHideUnderline(
        child: DropdownButton<T>(
          // A value that has left the list shows as nothing picked.
          value: selected?.value,
          hint: hint,
          disabledHint: selected?.child ?? hint,
          isDense: true,
          isExpanded: widget.isExpanded || decoration != null,
          icon: widget.icon,
          // The border shows focus; this highlight is square and pokes out.
          focusColor: Colors.transparent,
          borderRadius: AppDesign.cardBorderRadius(context),
          style: style,
          items: widget.items,
          onChanged: widget.onChanged,
        ),
      );
    }

    if (decoration != null) {
      control = InputDecorator(
        // The hint is drawn by the control, so that it can be tapped.
        decoration: decoration.copyWith(
          hintText: '',
          enabled: _enabled,
          floatingLabelBehavior:
              hint == null ? null : FloatingLabelBehavior.always,
        ),
        isEmpty: selected == null && hint == null,
        isFocused: _focused && _enabled,
        child: control,
      );
    } else {
      control = AnimatedContainer(
        duration: const Duration(milliseconds: 150),
        curve: Curves.easeOut,
        width: widget.width,
        height: widget.height,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          borderRadius: AppDesign.inputBorderRadius(context),
          color:
              _focused && _enabled
                  ? scheme.primary.withValues(alpha: 0.06)
                  : Colors.transparent,
          border: Border.all(
            color: _focused && _enabled ? scheme.primary : scheme.outlineVariant,
            width: _focused && _enabled ? 1.6 : 1,
          ),
        ),
        child: control,
      );
    }

    void onFocus(bool focused) {
      if (mounted && focused != _focused) setState(() => _focused = focused);
    }

    if (_searchable) {
      return Semantics(
        button: true,
        enabled: _enabled,
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            onTap: _enabled ? _openSearch : null,
            onFocusChange: onFocus,
            borderRadius: AppDesign.inputBorderRadius(context),
            child: control,
          ),
        ),
      );
    }
    // Watches the button's focus without taking it.
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      onFocusChange: onFocus,
      child: control,
    );
  }
}

class _SearchList<T> extends StatefulWidget {
  const _SearchList({required this.items, required this.value});

  final List<(String, DropdownMenuItem<T>)> items;
  final T? value;

  @override
  State<_SearchList<T>> createState() => _SearchListState<T>();
}

class _SearchListState<T> extends State<_SearchList<T>> {
  final _query = TextEditingController();

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final words = _query.text.toLowerCase().split(' ');
    final found = [
      for (final (label, item) in widget.items)
        if (words.every(label.toLowerCase().contains)) (label, item),
    ];
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.all(10),
          child: AppSearchField(
            controller: _query,
            hint: 'Search',
            dense: true,
            autofocus: true,
            onChanged: (_) => setState(() {}),
            onSubmitted: (_) {
              if (_query.text.isNotEmpty && found.isNotEmpty) {
                Navigator.pop(context, found.first.$2);
              }
            },
          ),
        ),
        Expanded(
          child:
              found.isEmpty
                  ? Center(
                    child: Text(
                      'Nothing matches "${_query.text}"',
                      style: TextStyle(color: AppDesign.muted(context)),
                    ),
                  )
                  : ListView.builder(
                    padding: const EdgeInsets.only(bottom: 8),
                    itemCount: found.length,
                    itemBuilder: (context, i) {
                      final (label, item) = found[i];
                      final selected = item.value == widget.value;
                      return ListTile(
                        dense: true,
                        enabled: item.enabled,
                        selected: selected,
                        title: Text(
                          label,
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                        trailing:
                            selected
                                ? const Icon(Icons.check_rounded, size: 18)
                                : null,
                        onTap: () => Navigator.pop(context, item),
                      );
                    },
                  ),
        ),
      ],
    );
  }
}
