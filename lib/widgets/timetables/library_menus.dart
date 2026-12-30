import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../../models/timetable.dart';
import '../../services/data/offline_card.dart';
import '../../services/ui/toast_service.dart';
import '../common/app_dialog.dart';

class TimetableImportMenu extends StatelessWidget {
  const TimetableImportMenu({super.key, required this.fromCode, required this.fromText, required this.fromBackup});
  final VoidCallback fromCode, fromText, fromBackup;

  @override
  Widget build(BuildContext context) => MenuAnchor(
      consumeOutsideTap: true,
    builder: (_, menu, _) => TextButton.icon(
      onPressed: menu.isOpen ? menu.close : menu.open,
      icon: const Icon(Icons.download_outlined, size: 18),
      label: const Row(mainAxisSize: MainAxisSize.min, children: [
        Text('Import'), SizedBox(width: 2), Icon(Icons.expand_more, size: 16),
      ]),
    ),
    menuChildren: [
      MenuItemButton(
        leadingIcon: const Icon(Icons.link_rounded),
        onPressed: fromCode,
        child: const Text('Share code or link'),
      ),
      MenuItemButton(
        leadingIcon: Icon(kIsWeb ? Icons.image_search : Icons.notes_rounded),
        onPressed: fromText,
        child: Text(kIsWeb ? 'Screenshot or text' : 'Paste text'),
      ),
      MenuItemButton(
        leadingIcon: const Icon(Icons.settings_backup_restore_rounded),
        onPressed: fromBackup,
        child: const Text('Backup file (.tt)'),
      ),
    ],
  );
}

class TimetableLibraryMenu extends StatelessWidget {
  const TimetableLibraryMenu({super.key, required this.recover, this.offline, this.links, this.clear});
  final VoidCallback recover;
  final VoidCallback? offline, links, clear;

  @override
  Widget build(BuildContext context) {
    final error = Theme.of(context).colorScheme.error;
    return MenuAnchor(
      consumeOutsideTap: true,
      builder: (_, menu, _) => IconButton(
        tooltip: 'More timetable actions',
        icon: const Icon(Icons.more_horiz_rounded),
        onPressed: menu.isOpen ? menu.close : menu.open,
      ),
      menuChildren: [
        if (links != null) MenuItemButton(
          leadingIcon: const Icon(Icons.link_rounded),
          onPressed: links,
          child: const Text('Manage shared links'),
        ),
        if (offline != null) MenuItemButton(
          leadingIcon: Icon(OfflineCard.id == null ? Icons.offline_pin_outlined : Icons.offline_pin),
          onPressed: offline,
          child: const Text('Offline timetable'),
        ),
        MenuItemButton(
          leadingIcon: const Icon(Icons.restore_from_trash_outlined),
          onPressed: recover,
          child: const Text('Deleted plans & conflicts'),
        ),
        if (clear != null) ...[
          const Divider(height: 9),
          MenuItemButton(
            leadingIcon: Icon(Icons.delete_sweep_outlined, color: error),
            onPressed: clear,
            child: Text('Clear all plans', style: TextStyle(color: error)),
          ),
        ],
      ],
    );
  }
}

Future<void> chooseOfflineTimetable(BuildContext context, List<Timetable> weeks) async {
  await AppDialog.open<void>(context: context, builder: (ctx) {
    final current = OfflineCard.id;
    void save(Timetable? week) {
      if (!OfflineCard.store(week)) {
        ToastService.showError('Couldn’t update browser storage');
        return;
      }
      Navigator.pop(ctx);
      ToastService.showSuccess(week == null ? 'Offline week removed' : 'Offline week refreshed');
    }
    return AppDialogFrame(
      title: 'Offline timetable',
      icon: Icons.offline_pin_outlined,
      subtitle: current == null ? 'Off' : 'One week saved in this browser',
      content: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Text('Anyone using this browser can see these classes, rooms and exam dates offline. '
            'Only save a week on a private device. Signing out clears it.'),
        const SizedBox(height: 12),
        if (weeks.isEmpty) const Text('Create a timetable to save it offline.'),
        for (final week in weeks) ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(week.name),
          subtitle: week.id == current ? const Text('Saved · Tap to refresh') : null,
          trailing: Icon(week.id == current ? Icons.offline_pin : Icons.download_outlined),
          onTap: () => save(week),
        ),
        if (current != null) TextButton(
          onPressed: () => save(null),
          child: const Text('Remove offline week'),
        ),
      ]),
    );
  });
}
