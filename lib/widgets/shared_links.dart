import '../services/data/student_features.dart';
import 'package:flutter/material.dart';
import '../models/timetable.dart';
import '../services/data/auth_service.dart';
import '../services/data/shared_links.dart';
import '../services/ui/toast_service.dart';
import 'common/app_dialog.dart';

Future<void> showSharedLinks(
  BuildContext context,
  List<Timetable> weeks, {
  Future<List<SharedLink>> Function(Map<String, String>) load = SharedLink.load,
}) => AppDialog.adaptive<void>(
  context: context,
  title: 'Shared links',
  icon: Icons.link_rounded,
  subtitle:
      'Across all campuses and devices. Revoking a link cannot remove copies already imported.',
  content: _Links({for (final week in weeks) week.id: week.name}, load),
);

class _Links extends StatefulWidget {
  const _Links(this.plans, this.load);
  final Future<List<SharedLink>> Function(Map<String, String>) load;
  final Map<String, String> plans;
  @override
  State<_Links> createState() => _LinksState();
}

class _LinksState extends State<_Links> with WatchStudentFeatures {
  late final uid = AuthService().currentUser?.uid;
  // The read can fail before the next frame attaches the FutureBuilder.
  Future<List<SharedLink>?> load() async {
    try {
      return await widget.load(widget.plans);
    } catch (_) {
      return null;
    }
  }

  late Future<List<SharedLink>?> links = load();
  bool busy = false;
  void refresh() => setState(() {
    links = load();
  });

  Future<void> revoke(SharedLink link) async {
    if (!await AppDialog.confirm(
      context: context,
      title: 'Revoke link?',
      message: 'Everyone using this link will lose access to “${link.title}”.',
      confirmLabel: 'Revoke',
      isDangerous: true,
    )) {
      return;
    }
    if (!mounted || uid != AuthService().currentUser?.uid) return;
    setState(() => busy = true);
    try {
      await link.revoke();
      if (mounted) refresh();
    } catch (_) {
      ToastService.showError(
        'Could not revoke this link. Refresh and try again.',
      );
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => StreamBuilder(
    stream: AuthService().authStateChanges,
    initialData: AuthService().currentUser,
    builder: (_, user) {
      if (user.data?.uid != uid || uid == null) {
        return const Text('Account changed. Reopen this panel.');
      }
      return FutureBuilder(
        future: links,
        builder: (context, snapshot) {
          if (snapshot.connectionState != ConnectionState.done) {
            return const LinearProgressIndicator();
          }
          final rows = snapshot.data;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (rows == null)
                const Text('Could not check your links. Try again when online.')
              else if (rows.isEmpty)
                const Text('No active links.')
              else
                for (final link in rows)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(link.title),
                    subtitle: Text(
                      [
                        switch (link.kind) {
                          LinkKind.calendar => 'Live calendar',
                          LinkKind.timetable => 'Full week',
                          LinkKind.availability => 'Busy hours',
                        },
                        link.id.substring(0, link.id.length.clamp(0, 8)),
                        link.expires == null
                            ? 'No expiry'
                            : 'Expires ${link.expires!.toLocal().toString().substring(0, 16)}',
                      ].join(' · '),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (link.kind == LinkKind.calendar ||
                            StudentFeature.links.enabled)
                          IconButton(
                            icon: const Icon(Icons.copy_rounded),
                            tooltip: 'Copy link',
                            onPressed:
                                busy
                                    ? null
                                    : () => ToastService.copy(
                                      link.url,
                                      'Link copied',
                                    ),
                          ),
                        IconButton(
                          icon: const Icon(Icons.link_off_rounded),
                          tooltip: 'Revoke link',
                          onPressed: busy ? null : () => revoke(link),
                        ),
                      ],
                    ),
                  ),
              TextButton.icon(
                onPressed: busy ? null : refresh,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Refresh'),
              ),
            ],
          );
        },
      );
    },
  );
}
