part of 'theme_selector_widget.dart';

class _ThemeCreator extends StatefulWidget {
  const _ThemeCreator({required this.item, required this.brightness});
  final SavedTheme? item;
  ThemeSeeds get initial => item?.seeds ?? ThemeService.defaultSeeds;
  final Brightness brightness;
  @override
  State<_ThemeCreator> createState() => _ThemeCreatorState();
}

class _ThemeCreatorState extends State<_ThemeCreator> {
  late final colours = [
    HSLColor.fromColor(widget.initial.primary),
    HSLColor.fromColor(widget.initial.accent),
  ];
  late final name = TextEditingController(text: widget.item?.name ?? '');
  late final hex = TextEditingController(
    text: hexColour(widget.initial.primary),
  );
  late bool dark = widget.brightness == Brightness.dark;
  int active = 0;
  bool invalid = false;

  @override
  void dispose() {
    name.dispose();
    hex.dispose();
    super.dispose();
  }

  void select(int index, HSLColor colour) {
    setState(() {
      active = index;
      colours[index] = colour;
      hex.text = hexColour(colour.toColor());
      invalid = false;
    });
  }

  Widget channel(
    String label,
    double value,
    ValueChanged<double> change,
    List<Color> stops,
  ) {
    final track = Stack(
      alignment: Alignment.center,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 22),
          child: Container(
            height: 10,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(5),
              gradient: LinearGradient(colors: stops),
            ),
          ),
        ),
        Semantics(
          label: label,
          child: Slider(
            activeColor: Colors.transparent,
            inactiveColor: Colors.transparent,
            thumbColor: Theme.of(context).colorScheme.onSurface,
            value: value,
            onChanged: change,
          ),
        ),
      ],
    );
    if (MediaQuery.textScalerOf(context).scale(14) > 14) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [Text(label), track],
      );
    }
    return Row(
      children: [
        SizedBox(width: 88, child: Text(label)),
        Expanded(child: track),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final pair = (
      primary: colours.first.toColor(),
      accent: colours.last.toColor(),
    );
    final brightness = dark ? Brightness.dark : Brightness.light;
    final preview = ThemeService().preview(pair, brightness);
    final c = colours[active];
    final scale = MediaQuery.textScalerOf(context).scale(14) / 14;
    return AppDialogFrame(
      title: widget.item == null ? 'Create theme' : 'Edit theme',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            key: const ValueKey('theme-name'),
            controller: name,
            decoration: const InputDecoration(
              labelText: 'Theme name',
              hintText: 'Midnight mango',
            ),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: AppDesign.cardBorderRadius(context),
            child: SizedBox(
              height: 162 + 42 * (scale - 1).clamp(0, 2),
              child: Theme(
                data: preview,
                child: _ThemePreviewContent(
                  theme: AppTheme.custom,
                  name: name.text.trim().isEmpty ? null : name.text.trim(),
                  brightness: brightness,
                  selected: false,
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final colour in preview.extension<TimetableTheme>()!.accents)
                Expanded(
                  child: Container(
                    height: 12,
                    margin: const EdgeInsets.symmetric(horizontal: 1),
                    decoration: BoxDecoration(
                      color: colour,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
              IconButton(
                tooltip: dark ? 'Preview light mode' : 'Preview dark mode',
                icon: Icon(
                  dark ? Icons.light_mode_outlined : Icons.dark_mode_outlined,
                ),
                onPressed: () => setState(() => dark = !dark),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (var i = 0; i < 2; i++)
                ChoiceChip(
                  label: Text(i == 0 ? 'Primary' : 'Accent'),
                  avatar: CircleAvatar(backgroundColor: colours[i].toColor()),
                  showCheckmark: false,
                  selected: active == i,
                  onSelected: (_) => select(i, colours[i]),
                ),
            ],
          ),
          const SizedBox(height: 14),
          TextField(
            key: const ValueKey('theme-hex'),
            controller: hex,
            autocorrect: false,
            decoration: InputDecoration(
              labelText: active == 0 ? 'Primary hex' : 'Accent hex',
              hintText: '#5268ED',
              errorText: invalid ? 'Enter six hex digits' : null,
            ),
            onChanged:
                (value) => setState(() {
                  final colour = parseColour(value);
                  invalid = colour == null;
                  if (colour != null) {
                    colours[active] = HSLColor.fromColor(colour);
                  }
                }),
          ),
          channel(
            'Hue',
            c.hue / 360,
            (v) => select(active, c.withHue(v * 360)),
            [
              for (var i = 0; i <= 6; i++)
                HSLColor.fromAHSL(1, i * 60.0, 1, .5).toColor(),
            ],
          ),
          channel(
            'Saturation',
            c.saturation,
            (v) => select(active, c.withSaturation(v)),
            [c.withSaturation(0).toColor(), c.withSaturation(1).toColor()],
          ),
          channel(
            'Lightness',
            c.lightness,
            (v) => select(active, c.withLightness(v)),
            [Colors.black, c.withLightness(.5).toColor(), Colors.white],
          ),
        ],
      ),
      actions: [
        if (widget.item case final item?)
          IconButton(
            tooltip: 'Delete theme',
            icon: Icon(
              Icons.delete_outline,
              color: Theme.of(context).colorScheme.error,
            ),
            onPressed: () async {
              final confirmed = await AppDialog.confirm(
                context: context,
                title: 'Delete theme?',
                message:
                    ThemeService().activeCustom?.id == item.id
                        ? 'Delete “${item.name}” and switch to Tabulr?'
                        : 'Delete “${item.name}”?',
                confirmLabel: 'Delete',
                isDangerous: true,
              );
              if (!confirmed || !context.mounted) return;
              Navigator.pop(context);
              await ThemePreferencesController().removeCustom(item.id);
            },
          ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed:
              invalid || name.text.trim().isEmpty
                  ? null
                  : () => Navigator.pop<SavedTheme>(context, (
                    id:
                        widget.item?.id ??
                        DateTime.now().microsecondsSinceEpoch.toString(),
                    name: name.text.trim(),
                    seeds: pair,
                  )),
          child: const Text('Save & apply'),
        ),
      ],
    );
  }
}
