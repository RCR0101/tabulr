import 'package:flutter/material.dart';
import '../../services/core/plan_journal.dart';
import '../../services/core/timetable_generator_controller.dart';
import '../../services/ui/toast_service.dart';
import '../common/app_dialog.dart';

class GeneratorPresets extends StatelessWidget {
  const GeneratorPresets(this.controller, {super.key});
  final TimetableGeneratorController controller;
  static const _key = 'generatorPresets.v1';

  Future<void> _open(BuildContext context) async {
    final store = StudentStore.current();
    final items =
        (await store.list(
          _key,
        )).map(GeneratorPreset.decode).whereType<GeneratorPreset>().toList();
    if (!context.mounted || controller.isGenerating) return;
    final choice = await AppDialog.adaptive<GeneratorPreset>(
      context: context,
      title: 'Generator presets',
      icon: Icons.bookmarks_outlined,
      subtitle:
          'Saved on this device. Applying replaces preferences and ranking weights. Your course list stays the same.',
      content: StatefulBuilder(
        builder: (context, update) {
          Future<void> save(List<GeneratorPreset> next) async {
            if (!await store.put(_key, next.map((e) => e.encode()))) {
              ToastService.showError('Could not save presets on this device.');
              return;
            }
            if (context.mounted) {
              update(
                () =>
                    items
                      ..clear()
                      ..addAll(next),
              );
            }
          }

          Future<void> create() async {
            final name =
                (await AppDialog.input(
                  context: context,
                  title: 'Save current preferences',
                  hint: 'Preset name',
                  confirmLabel: 'Save',
                ))?.trim();
            if (name == null || name.isEmpty || !context.mounted) return;
            if (name.length > 60 ||
                [
                  ...items,
                  ...GeneratorPreset.examples,
                ].any((p) => p.name.toLowerCase() == name.toLowerCase())) {
              ToastService.showInfo(
                'Choose a unique name up to 60 characters.',
              );
              return;
            }
            await save([GeneratorPreset.capture(name, controller), ...items]);
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              FilledButton.tonalIcon(
                onPressed: create,
                icon: const Icon(Icons.bookmark_add_outlined),
                label: const Text('Save current preferences'),
              ),
              for (final preset in [...items, ...GeneratorPreset.examples])
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(preset.name),
                  leading: Icon(
                    items.contains(preset)
                        ? Icons.bookmark_rounded
                        : Icons.auto_awesome_outlined,
                  ),
                  onTap: () => Navigator.pop(context, preset),
                  trailing:
                      items.contains(preset)
                          ? IconButton(
                            tooltip: 'Delete preset',
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () async {
                              final before = [...items];
                              await save([...items]..remove(preset));
                              ToastService.showInfo(
                                'Deleted ${preset.name}',
                                actionLabel: 'Undo',
                                onAction: () {
                                  if (context.mounted) save(before);
                                },
                              );
                            },
                          )
                          : null,
                ),
            ],
          );
        },
      ),
    );
    if (!context.mounted || choice == null || controller.isGenerating) return;
    final previous = GeneratorPreset.capture('', controller);
    controller.applyPreset(choice);
    ToastService.showInfo(
      'Applied ${choice.name}',
      actionLabel: 'Undo',
      onAction: () {
        if (context.mounted && !controller.isGenerating) {
          controller.applyPreset(previous);
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
    icon: const Icon(Icons.bookmarks_outlined, size: 18),
    label: const Text('Generator presets'),
    onPressed: controller.isGenerating ? null : () => _open(context),
  );
}
