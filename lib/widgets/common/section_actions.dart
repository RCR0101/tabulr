import 'package:flutter/material.dart';
import '../../models/course.dart';
import '../../services/core/plan_journal.dart';
import '../../services/data/config_service.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/name_utils.dart';
import '../../utils/design_constants.dart';

/// Personal bookmarks across plans. These never become registration locks.
class SectionPins extends ValueNotifier<Set<String>> {
  SectionPins(this.store, this.key) : super({}) {
    ready = store.list(key).then((rows) => value = rows.toSet());
  }
  final StudentStore store;
  final String key;
  late final Future<void> ready;
  static SectionPins? _active;
  static SectionPins get current {
    final store = StudentStore.current();
    final key = 'sectionPins.${ConfigService().currentTerm}';
    if (_active?.store.scope != store.scope || _active?.key != key) {
      _active = SectionPins(store, key);
    }
    return _active!;
  }

  bool has(String code, String section) => value.contains('$code $section');
  Future<void> toggle(String code, String section) async {
    await ready;
    final id = '$code $section';
    final next = {...value};
    if (!next.remove(id)) next.add(id);
    value = next;
    if (!await store.put(key, next)) {
      ToastService.showInfo(
        'Section pins are available for this session only.',
      );
    }
  }
}

class SectionPinButton extends StatelessWidget {
  const SectionPinButton(this.code, this.section, {super.key});
  final String code, section;
  @override
  Widget build(BuildContext context) {
    final pins = SectionPins.current;
    return ValueListenableBuilder(
      valueListenable: pins,
      builder: (_, _, _) {
        final on = pins.has(code, section);
        return IconButton(
          tooltip: '${on ? "Unpin" : "Pin"} $code $section',
          iconSize: 17,
          color:
              on
                  ? Theme.of(context).colorScheme.primary
                  : Theme.of(context).colorScheme.onSurfaceVariant,
          icon: Icon(on ? Icons.push_pin_rounded : Icons.push_pin_outlined),
          onPressed: () => pins.toggle(code, section),
        );
      },
    );
  }
}

/// Keep each name and room individually tappable, even when lines wrap.
class SectionFacts extends StatelessWidget {
  const SectionFacts(this.section, {super.key, this.style});
  final Section section;
  final TextStyle? style;
  @override
  Widget build(BuildContext context) {
    final room = section.room.trim();
    Widget copy(String text, String label) => Tooltip(
      message: 'Copy $label',
      child: InkWell(
        borderRadius: AppDesign.innerBorderRadius(context),
        onTap: () => ToastService.copy(text, '$label copied'),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 5),
          child: Text(text, style: style),
        ),
      ),
    );
    return Wrap(
      spacing: 10,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        for (final name in section.instructor
            .split(',')
            .map((n) => n.trim())
            .where((n) => n.isNotEmpty))
          copy(titleCaseName(name), 'Instructor'),
        if (!section.isUnscheduled)
          if (room.isEmpty || room == 'TBA')
            Text(roomLabel(room), style: style)
          else
            copy(room, 'Room'),
      ],
    );
  }
}

class CopyFactButton extends StatelessWidget {
  const CopyFactButton(this.label, this.value, {super.key});
  final String label, value;
  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: 'Copy $label',
    visualDensity: VisualDensity.compact,
    icon: const Icon(Icons.copy_rounded, size: 17),
    onPressed: () => ToastService.copy(value, '$label copied'),
  );
}
