import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import '../services/core/erp_availability.dart';
import '../services/data/section_availability.dart';
import '../services/data/auth_service.dart';
import '../services/data/campus_service.dart';
import '../services/ui/erp_reader.dart'
    if (dart.library.js_interop) '../services/ui/erp_reader_web.dart'
    as erp;
import '../widgets/common/app_dialog.dart';
import '../widgets/erp_panel.dart';
import '../widgets/common/app_notice.dart';
import '../widgets/common/app_search_field.dart';
import '../utils/design_constants.dart';
import '../widgets/admin/admin_workspace.dart';

/// Independent of Registration so staff can prepare before students arrive.
class AvailabilityWorkspace extends StatefulWidget {
  const AvailabilityWorkspace({
    super.key,
    this.assignedCampus,
    this.initialCampus,
    this.call = availabilityCall,
  });
  final String? assignedCampus;
  final Campus? initialCampus;
  final AvailabilityCall call;
  @override
  State<AvailabilityWorkspace> createState() => _Workspace();
}

class _Workspace extends State<AvailabilityWorkspace> {
  late Campus campus =
      widget.initialCampus ??
      Campus.fromCode(widget.assignedCampus ?? CampusService.campusId);
  Map<String, dynamic>? data;
  Map get courses => data?['courses'] as Map? ?? const {};
  bool get admin => data?['isAdmin'] == true;
  final selected = <String>{};
  final email = TextEditingController();
  final search = TextEditingController();
  int hours = 4;
  String? error, notice;
  bool busy = false;
  ErpAvailability reader = const ErpAvailability('off');
  int generation = 0;
  Timer? expiry, heartbeat;
  late final Timer previewTimer;
  StreamSubscription? account;
  String? lease;
  int sequence = 0;
  bool sending = false;
  final sent = <String, String>{};
  int get now => DateTime.now().millisecondsSinceEpoch + clockOffset;
  bool get locked => busy || lease != null;
  Map<String, dynamic> request(String action) => {
    'action': action,
    'campus': campus.code,
    if (data != null) ...{'version': data!['version'], 'term': data!['term']},
  };

  @override
  void initState() {
    super.initState();
    previewTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (data != null) setState(() {});
    });
    if (widget.call == availabilityCall) {
      final uid = AuthService().currentUser?.uid;
      account = AuthService().authStateChanges.listen((user) {
        if (mounted && user?.uid != uid) {
          _stop();
          setState(() {
            data = null;
            error = 'Account changed. Reopen this page.';
          });
          Navigator.of(
            context,
          ).popUntil((r) => r == ModalRoute.of(context) || r.isFirst);
          Navigator.of(context).maybePop();
        }
      });
    }
    _load();
  }

  @override
  void dispose() {
    _stop();
    previewTimer.cancel();
    grantTimer?.cancel();
    account?.cancel();
    email.dispose();
    search.dispose();
    super.dispose();
  }

  void _stop([String reason = 'off']) {
    generation++;
    if (lease != null) erp.disconnect();
    lease = null;
    heartbeat?.cancel();
    expiry?.cancel();
    sending = false;
    busy = false;
    sent.clear();
    reader = ErpAvailability(reason);
  }

  Future<void> _load({Map<String, dynamic>? change, String? success}) async {
    if (locked) return;
    final attempt = ++generation;
    setState(() {
      busy = true;
      error = null;
      notice = null;
    });
    try {
      if (change != null) await widget.call(change);
      if (!mounted || attempt != generation) return;
      final fresh = await widget.call(request('dashboard'));
      if (!mounted || attempt != generation) return;
      setState(() {
        data = fresh;
        clockOffset =
            (fresh['now'] as int? ?? DateTime.now().millisecondsSinceEpoch) -
            DateTime.now().millisecondsSinceEpoch;
        grantTimer?.cancel();
        grantEnded = false;
        if (!admin) {
          lastUpload = fresh['lastPublished'] as int? ?? lastUpload;
          filter = 'All';
          grantTimer = Timer(Duration(milliseconds: fresh['until'] - now), () {
            if (!mounted) return;
            setState(() {
              grantEnded = true;
              _stop('ended');
              notice = null;
            });
            Navigator.of(
              context,
            ).popUntil((r) => r == ModalRoute.of(context) || r.isFirst);
          });
        }
        busy = false;
        selected.removeWhere((c) => !courses.containsKey(c));
        if (!admin) {
          selected
            ..clear()
            ..addAll(courses.keys.cast<String>());
        }
        notice = success;
      });
    } catch (e) {
      if (mounted && attempt == generation) {
        setState(() {
          busy = false;
          data = null;
          error = availabilityError(e);
        });
      }
    }
  }

  Future<void> _change(
    String action,
    String title,
    String message,
    Map<String, dynamic> fields, {
    BuildContext? panel,
  }) async {
    final attempt = generation;
    // A narrow workspace opens these actions in a separate panel. Close
    // the old snapshot before confirmation so settings cannot stay stale.
    if (panel != null) Navigator.pop(panel);
    final ok = await AppDialog.confirm(
      context: context,
      title: title,
      message: message,
      confirmLabel: 'Confirm',
    );
    if (!mounted || !ok || attempt != generation) return;
    await _load(
      change: {...request(action), ...fields},
      success: 'Updated ${campus.displayName}.',
    );
  }

  Future<void> _connect() async {
    if (lease != null) {
      setState(_stop);
      await _load();
      return;
    }
    if (busy || selected.isEmpty || !canPublish) return;
    final attempt = ++generation;
    setState(() {
      busy = true;
      error = null;
      notice = null;
    });
    try {
      final plan = ErpAvailability.plan(
        campus.displayName,
        data!['term'],
        selected,
      );
      if (plan == null) throw const FormatException();
      final available = await erp.available();
      if (!mounted || attempt != generation) return;
      if (!available) {
        setState(() {
          busy = false;
          reader = const ErpAvailability('missing');
        });
        return;
      }
      final open = await showErpSetup(
        context,
        campus: campus.displayName,
        semester: jsonDecode(plan)['term'],
        courses: selected.length,
      );
      if (!mounted || attempt != generation) return;
      if (open == null) {
        setState(() => busy = false);
        return;
      }
      final start = await widget.call({
        ...request('start'),
        'codes': selected.toList(),
      });
      if (!mounted || attempt != generation) return;
      setState(() {
        lease = start['id'];
        sequence = 0;
        busy = false;
        reader = const ErpAvailability('waiting');
      });
      expiry = Timer(Duration(milliseconds: start['until'] - start['now']), () {
        if (mounted && attempt == generation) {
          setState(() {
            _stop('ended');
            notice = 'Publishing session expired. Reconnect to continue.';
          });
        }
      });
      heartbeat = Timer.periodic(const Duration(minutes: 1), (_) async {
        try {
          await widget.call({...request('heartbeat'), 'session': lease});
        } catch (e) {
          _fail(attempt, e);
        }
      });
      erp.connect(plan, (raw) => _receive(raw, attempt), open: open);
    } catch (e) {
      _fail(attempt, e);
    }
  }

  void _fail(int attempt, Object e) {
    if (!mounted || attempt != generation) return;
    setState(() {
      _stop('ended');
      error = availabilityError(e);
    });
  }

  Future<void> _receive(String raw, int attempt) async {
    if (!mounted || attempt != generation) return;
    try {
      final parsed = ErpAvailability.parse(raw, selected, DateTime.now());
      if (!parsed.active) {
        setState(() => _stop(parsed.state));
        return;
      }
      setState(() => reader = parsed);
      if (sending || !{'connected', 'checking'}.contains(parsed.state)) return;
      // Reads are repeated frequently. Send each new observation once,
      // including a matched count supplied after the initial status.
      final updates = <String, Map>{};
      var ignored = 0;
      for (final snap in jsonDecode(raw)['snapshots'] as List) {
        final String code = snap['code'];
        if (!selected.contains(code) || parsed.skipped.contains(code)) continue;
        final sections = <Map>[];
        for (final row in snap['sections']) {
          final id = row['id'] as String;
          if (!parsed.sections.containsKey(id) ||
              !(courses[code] as List).contains(
                id.substring(code.length + 1),
              )) {
            ignored++;
            continue;
          }
          sections.add({
            'id': id,
            'status': row['status'],
            if (row['seats'] != null && row['capacity'] != null) ...{
              'seats': row['seats'],
              'capacity': row['capacity'],
            },
          });
        }
        final clean = {'code': code, 'at': snap['at'], 'sections': sections};
        if (sections.isNotEmpty && sent[code] != jsonEncode(clean)) {
          updates[code] = clean;
        }
      }
      if (updates.isEmpty) {
        if (ignored > 0) {
          setState(() => notice = 'Skipped $ignored unmatched sections.');
        }
        return;
      }
      sending = true;
      await widget.call({
        ...request('publish'),
        'session': lease,
        'seq': ++sequence,
        'snapshots': updates.values.toList(),
      });
      if (!mounted || attempt != generation) return;
      lastUpload = now;
      sending = false;
      for (final entry in updates.entries) {
        sent[entry.key] = jsonEncode(entry.value);
      }
      setState(
        () =>
            notice =
                'Published ${sent.length} of ${selected.length} courses this session. ${ignored > 0 ? "Skipped $ignored unmatched sections." : ""}',
      );
    } catch (e) {
      _fail(attempt, e);
    }
  }

  Future<void> _manual(String code, String id) async {
    final attempt = generation;
    final result = await AppDialog.open<Map<String, dynamic>>(
      context: context,
      builder: (_) => _ObservationForm(code, id),
    );
    if (result == null || !mounted || attempt != generation || !canPublish) {
      return;
    }
    setState(() {
      busy = true;
      error = null;
    });
    try {
      final start = await widget.call({
        ...request('start'),
        'codes': [code],
      });
      if (!mounted || attempt != generation) return;
      await widget.call({
        ...request('publish'),
        'session': start['id'],
        'seq': 1,
        'snapshots': [
          {
            'code': code,
            'at': start['now'],
            'sections': [result],
          },
        ],
      });
      if (!mounted || attempt != generation) return;
      busy = false;
      lastUpload = now;
      await _load(success: 'Published $code $id.');
    } catch (e) {
      _fail(attempt, e);
    }
  }

  bool grantEnded = false;
  String? activeCode;
  String filter = 'All';
  int? lastUpload;
  Timer? grantTimer;
  int clockOffset = 0;

  bool get expired =>
      !admin && data != null && (grantEnded || now >= data!['until']);
  bool get canPublish =>
      data != null &&
      !expired &&
      data!['ready'] != false &&
      data!['paused'] != true;
  String get scope {
    final match = RegExp(
      r'^(\d{4})-\d\d(\d{2})_sem([12])$',
    ).firstMatch(data?['term'] ?? '');
    if (match == null) return campus.displayName;
    return '${campus.displayName} · Semester ${match[3]}, ${match[1]}–${match[2]}';
  }

  String stamp(int ms) {
    final dt = DateTime.fromMillisecondsSinceEpoch(ms);
    return '${MaterialLocalizations.of(context).formatShortDate(dt)} · ${TimeOfDay.fromDateTime(dt).format(context)}';
  }

  String _count(int n) => '$n ${n == 1 ? "course" : "courses"}';

  void _showCourses(Iterable<String> codes) {
    final sorted = codes.toList()..sort();
    var query = '';
    AppDialog.panel<void>(
      context: context,
      title: 'Selected courses',
      maxWidth: 520,
      maxHeight: 620,
      builder:
          (ctx) => StatefulBuilder(
            builder: (ctx, update) {
              final matches = sorted.where(
                (c) => c.replaceAll(' ', '').toUpperCase().contains(query),
              );
              final groups = <String, List<String>>{};
              for (final code in matches) {
                (groups[code.split(' ').first] ??= []).add(code);
              }
              return Padding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      decoration: const InputDecoration(
                        labelText: 'Search courses',
                        prefixIcon: Icon(Icons.search),
                      ),
                      onChanged:
                          (v) => update(
                            () => query = v.replaceAll(' ', '').toUpperCase(),
                          ),
                    ),
                    const SizedBox(height: 12),
                    Text('${matches.length} of ${_count(sorted.length)}'),
                    Expanded(
                      child: ListView(
                        padding: const EdgeInsets.only(bottom: 16),
                        children: [
                          if (groups.isEmpty) const Text('No matching courses'),
                          for (final group in groups.entries) ...[
                            const Divider(height: 24),
                            Text(
                              group.key,
                              style: Theme.of(ctx).textTheme.titleSmall,
                            ),
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 16,
                              runSpacing: 8,
                              children: [
                                for (final code in group.value) Text(code),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
    );
  }

  Widget _courseList(Iterable<String> codes) {
    if (codes.length <= 4) {
      return Wrap(
        spacing: 16,
        runSpacing: 6,
        children: [for (final code in codes) Text(code)],
      );
    }
    return TextButton.icon(
      onPressed: () => _showCourses(codes),
      icon: const Icon(Icons.list_alt_rounded),
      label: Text(_count(codes.length)),
    );
  }

  Future<void> _assign() async {
    final attempt = generation;
    final ok = await AppDialog.open<bool>(
      context: context,
      builder:
          (ctx) => StatefulBuilder(
            builder:
                (ctx, update) => AppDialogFrame(
                  title:
                      'Assign ${selected.length} ${selected.length == 1 ? "course" : "courses"}',
                  subtitle: scope,
                  content: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      const Text(
                        'Use the Google email of an existing Tabulr account. The updater can open Section availability from Account after reloading.',
                      ),
                      TextField(
                        controller: email,
                        keyboardType: TextInputType.emailAddress,
                        onChanged: (_) => update(() {}),
                        decoration: const InputDecoration(
                          labelText: 'Updater email',
                        ),
                      ),
                      Wrap(
                        spacing: 8,
                        children: [
                          for (final h in [1, 4, 12, 24])
                            ChoiceChip(
                              label: Text('${h}h'),
                              selected: hours == h,
                              onSelected: (_) => update(() => hours = h),
                            ),
                        ],
                      ),
                      _courseList(selected),
                    ],
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed:
                          email.text.trim().isEmpty
                              ? null
                              : () => Navigator.pop(ctx, true),
                      child: const Text('Review assignment'),
                    ),
                  ],
                ),
          ),
    );
    if (!mounted || ok != true || generation != attempt) return;
    await _change(
      'grant',
      'Assign publishing access?',
      '''$scope

Allow ${email.text.trim()} to publish for ${_count(selected.length)} for $hours ${hours == 1 ? 'hour' : 'hours'} from approval?

This replaces any previous assignment across campuses.''',
      {'codes': selected.toList(), 'email': email.text.trim(), 'hours': hours},
    );
  }

  Widget _settings([BuildContext? panel]) => Column(
    children: [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Show section availability'),
        subtitle: const Text(
          'For verified students while Registration is open.',
        ),
        value: data!['enabled'],
        onChanged:
            locked
                ? null
                : (v) => _change(
                  'settings',
                  'Change student visibility?',
                  'This affects ${campus.displayName} only.',
                  {'field': 'enabled', 'value': v},
                  panel: panel,
                ),
      ),
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        title: const Text('Pause publishing'),
        value: data!['paused'],
        onChanged:
            locked
                ? null
                : (v) => _change(
                  'settings',
                  'Change publishing access?',
                  'Applies to admins and assigned updaters. Existing reports still expire.',
                  {'field': 'paused', 'value': v},
                  panel: panel,
                ),
      ),
      const Divider(),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton.icon(
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed:
              locked
                  ? null
                  : () => _change(
                    'clear',
                    'Withdraw ${campus.displayName} availability?',
                    'Withdraw all section results and end current publishing sessions. Saved plans are unchanged.',
                    {},
                    panel: panel,
                  ),
          icon: const Icon(Icons.delete_outline),
          label: const Text('Withdraw all results'),
        ),
      ),
    ],
  );

  Widget _roster([BuildContext? panel]) => AdminSection(
    title: 'Approved updaters',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if ((data!['roster'] as List).isEmpty)
          const Text('No assignments yet.'),
        for (final g in data!['roster'])
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(g['email'], style: Theme.of(context).textTheme.titleSmall),
                Text(
                  [
                    if (g['term'] == data!['term'] && g['until'] > now) ...[
                      if (g['lastSeen'] != null && now - g['lastSeen'] < 120000)
                        'Active in the last two minutes',
                      'Expires ${stamp(g["until"])}',
                    ] else
                      'Inactive',
                    g['lastPublished'] == null
                        ? 'No updates yet'
                        : 'Last update ${stamp(g["lastPublished"])}',
                  ].join('\n'),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                Wrap(
                  spacing: 8,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    _courseList((g['codes'] as List).cast<String>()),
                    IconButton(
                      tooltip: 'Revoke access',
                      onPressed:
                          locked
                              ? null
                              : () => _change(
                                'revoke',
                                'Revoke publishing access?',
                                g['email'],
                                {'uid': g['uid']},
                                panel: panel,
                              ),
                      icon: const Icon(Icons.person_remove_outlined),
                    ),
                  ],
                ),
              ],
            ),
          ),
      ],
    ),
  );

  Widget _selection() => Wrap(
    spacing: 8,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      OutlinedButton(
        onPressed: selected.isEmpty ? null : () => _showCourses(selected),
        child: Text('${selected.length}/40 selected'),
      ),
      FilledButton.icon(
        icon: const Icon(Icons.person_add_alt, size: 18),
        onPressed:
            locked || selected.isEmpty || data!['ready'] == false
                ? null
                : _assign,
        label: Text(
          selected.isEmpty
              ? 'Assign courses'
              : 'Assign ${selected.length} ${selected.length == 1 ? "course" : "courses"}',
        ),
      ),
    ],
  );

  Widget _details(String code, {BuildContext? sheet}) {
    final ids = courses[code] as List;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final id in ids)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('$code $id'),
            subtitle:
                admin
                    ? Text(
                      availabilityLabel(data!['preview']?[code]?[id], now) ??
                          'Unverified',
                    )
                    : null,
            trailing: IconButton(
              tooltip: 'Record $code $id',
              icon: const Icon(Icons.edit_outlined),
              onPressed:
                  locked || !canPublish
                      ? null
                      : () {
                        if (sheet != null) {
                          Navigator.pop(sheet, id);
                        } else {
                          _manual(code, id);
                        }
                      },
            ),
          ),
      ],
    );
  }

  Future<void> _showCourse(String code) async {
    final attempt = generation;
    final id = await AppDialog.panel<String>(
      context: context,
      title: '$code · Record status',
      maxWidth: 560,
      maxHeight: 620,
      builder:
          (ctx) => ListView(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            children: [_details(code, sheet: ctx)],
          ),
    );
    if (mounted &&
        id != null &&
        attempt == generation &&
        canPublish &&
        !locked) {
      await _manual(code, id);
    }
  }

  Widget _reader() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 8,
    children: [
      const Text(
        'Publish only authorised section status, optional seat counts and observation times. Reports expire after 15 minutes.',
      ),
      if (lastUpload != null)
        Text(
          'Last upload · ${stamp(lastUpload!)}',
          style: Theme.of(context).textTheme.labelMedium,
        ),
      if (kIsWeb && !busy && (selected.isNotEmpty || reader.active))
        ErpPanel(data: reader, toggle: _connect),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final d = data;
    final wide = MediaQuery.sizeOf(context).width >= 900;
    final preview = d?['preview'] as Map? ?? const {};
    final query = search.text.trim().toUpperCase();
    final totals = {'Fresh': 0, 'Stale': 0, 'Missing': 0};
    final matching = <String>[];
    final summaries = <String, String>{};
    final checkedAt = now;
    for (final code in courses.keys.cast<String>()) {
      final ids = courses[code] as List;
      var fresh = 0;
      bool matches = filter == 'All';
      if (admin) {
        for (final id in ids) {
          final row = preview[code]?[id];
          final at = row?['at'];
          final state =
              at is! int || at > checkedAt
                  ? 'Missing'
                  : checkedAt - at >= 900000 || row['status'] == null
                  ? 'Stale'
                  : 'Fresh';
          totals[state] = totals[state]! + 1;
          if (state == 'Fresh') fresh++;
          if (state == filter) matches = true;
        }
      }
      if (matches && code.contains(query)) {
        matching.add(code);
        summaries[code] =
            admin ? '$fresh of ${ids.length} fresh' : '${ids.length} sections';
      }
    }
    matching.sort();
    final active =
        matching.contains(activeCode) ? activeCode : matching.firstOrNull;
    final total = totals.values.fold(0, (n, v) => n + v);
    final remaining =
        admin || d == null ? 0 : ((d['until'] - now) / 60000).ceil();
    final header = <Widget>[
      if (busy) const LinearProgressIndicator(),
      if (error != null) AppNotice(error!, tone: NoticeTone.error),
      if (notice != null) AppNotice(notice!),
      if (d != null) ...[
        Text(scope, style: Theme.of(context).textTheme.titleMedium),
        if (d['ready'] == false)
          const AppNotice(
            'Waiting for a current timetable and active semester.',
          )
        else if (!expired && !canPublish)
          const AppNotice(
            'Publishing is paused for this campus.',
            tone: NoticeTone.warning,
          ),
        if (admin) ...[
          Row(
            children: [
              Expanded(
                child: Text(
                  '${totals["Fresh"]} of $total fresh',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ),
              if (!wide)
                IconButton(
                  tooltip: 'Publishing settings and updaters',
                  icon: const Icon(Icons.tune_rounded),
                  onPressed:
                      () => AppDialog.panel<void>(
                        context: context,
                        title: 'Publishing settings',
                        maxWidth: 580,
                        maxHeight: 640,
                        builder:
                            (ctx) => ListView(
                              padding: const EdgeInsets.all(16),
                              children: [
                                Text(scope),
                                _settings(ctx),
                                _roster(ctx),
                              ],
                            ),
                      ),
                ),
            ],
          ),
          LinearProgressIndicator(
            value: total == 0 ? 0 : totals['Fresh']! / total,
          ),
          if ((d['unmatched'] ?? 0) > 0)
            Text('${d["unmatched"]} unmatched · excluded from coverage'),
          Wrap(
            spacing: 6,
            children: [
              for (final name in ['All', 'Missing', 'Stale'])
                ChoiceChip(
                  label: Text(name == 'All' ? name : '$name ${totals[name]}'),
                  selected: filter == name,
                  onSelected: (_) => setState(() => filter = name),
                ),
            ],
          ),
        ] else if (!expired) ...[
          Text(
            'My assignment · $remaining min left',
            style: Theme.of(context).textTheme.titleLarge,
          ),
          if (!wide && canPublish) _reader(),
        ],
        AppSearchField(
          controller: search,
          hint: 'Search course codes',
          dense: true,
          onChanged: (_) => setState(() {}),
        ),
        if (admin) ...[
          Wrap(
            spacing: 12,
            children: [
              TextButton(
                onPressed:
                    locked
                        ? null
                        : () => setState(() {
                          for (final c in matching) {
                            if (selected.length >= 40) break;
                            selected.add(c);
                          }
                        }),
                child: const Text('Select up to 40'),
              ),
              TextButton(
                onPressed:
                    locked || selected.isEmpty
                        ? null
                        : () => setState(selected.clear),
                child: const Text('Deselect all'),
              ),
            ],
          ),
          if (!wide && canPublish && selected.isNotEmpty) _reader(),
        ],
        if (matching.isEmpty) const AppNotice('No matching courses.'),
      ],
    ];
    final side = <Widget>[
      if (wide && admin) _selection(),
      if (wide && canPublish && (reader.active || !admin)) _reader(),
      if (wide && active != null)
        AdminSection(title: '$active · Record status', child: _details(active)),
      if (wide && canPublish && !reader.active && admin) _reader(),
      if (admin) ...[
        _roster(),
        AdminSection(title: 'Campus settings', child: _settings()),
      ],
    ];
    Widget stack(List<Widget> items) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: items,
    );
    final list = ListView.builder(
      key: ValueKey(campus),
      itemCount: matching.length + 1,
      itemBuilder: (_, i) {
        if (i == 0) return stack(header);

        final code = matching[i - 1];
        return ListTile(
          contentPadding: EdgeInsets.zero,
          selected: wide && code == active,
          leading:
              admin
                  ? Checkbox(
                    value: selected.contains(code),
                    onChanged:
                        locked ||
                                (!selected.contains(code) &&
                                    selected.length >= 40)
                            ? null
                            : (v) => setState(() {
                              if (v == true) {
                                selected.add(code);
                              } else {
                                selected.remove(code);
                              }
                            }),
                  )
                  : null,
          title: Text(code),
          subtitle: Text(summaries[code]!),
          trailing:
              admin || !canPublish
                  ? const Icon(Icons.chevron_right)
                  : const Text('Record status'),
          onTap:
              wide
                  ? () => setState(() => activeCode = code)
                  : () => _showCourse(code),
        );
      },
    );
    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        title:
            MediaQuery.sizeOf(context).width <
                    420 * MediaQuery.textScalerOf(context).scale(1)
                ? 'Availability'
                : 'Section availability',
        actions: [
          if (widget.assignedCampus == null)
            PopupMenuButton<Campus>(
              enabled: !locked,
              tooltip: 'Change campus',
              icon: const Icon(Icons.location_on_outlined),
              initialValue: campus,
              itemBuilder:
                  (_) => [
                    for (final c in Campus.values)
                      PopupMenuItem(value: c, child: Text(c.displayName)),
                  ],
              onSelected: (c) {
                if (c == campus) return;
                campus = c;
                data = null;
                selected.clear();
                search.clear();
                activeCode = null;
                filter = 'All';
                lastUpload = null;
                reader = const ErpAvailability('off');
                _load();
              },
            ),
          IconButton(
            tooltip: 'Reload coverage',
            onPressed: locked ? null : _load,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      bottomNavigationBar:
          expired
              ? SafeArea(
                child: Semantics(
                  liveRegion: true,
                  child: const AppNotice(
                    'Assignment expired. Ask an admin to renew access, then reload.',
                    tone: NoticeTone.warning,
                  ),
                ),
              )
              : !wide && admin
              ? SafeArea(
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: _selection(),
                ),
              )
              : null,
      body: SafeArea(
        child: AdminWorkspace(
          child:
              wide
                  ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: list),
                      const VerticalDivider(width: 32),
                      Expanded(child: ListView(children: [stack(side)])),
                    ],
                  )
                  : list,
        ),
      ),
    );
  }
}

class _ObservationForm extends StatefulWidget {
  const _ObservationForm(this.code, this.id);
  final String code, id;
  @override
  State<_ObservationForm> createState() => _ObservationState();
}

class _ObservationState extends State<_ObservationForm> {
  String? status;
  String seats = '', capacity = '';
  @override
  Widget build(BuildContext context) {
    final n = int.tryParse(seats), max = int.tryParse(capacity);
    String? error(String raw, int? value) {
      if (seats.isEmpty && capacity.isEmpty) return null;
      if (raw.isEmpty) return 'Enter both counts or clear both.';
      if (value == null ||
          value < 0 ||
          value > 100000 ||
          !RegExp(r'^\d+$').hasMatch(raw)) {
        return 'Enter a whole number from 0 to 100,000.';
      }
      return null;
    }

    final capacityError = error(capacity, max);
    final seatsError =
        error(seats, n) ??
        (capacityError == null && max != null && n != null && n > max
            ? 'Available seats exceed capacity.'
            : null);
    final valid = status != null && seatsError == null && capacityError == null;
    return AppDialogFrame(
      title: '${widget.code} ${widget.id}',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Publish only a status you just verified. Leave both counts empty if unknown.',
          ),
          Wrap(
            spacing: 8,
            children: [
              for (final s in ['Open', 'Closed', 'Wait List'])
                ChoiceChip(
                  label: Text(s),
                  selected: status == s,
                  onSelected: (_) => setState(() => status = s),
                ),
            ],
          ),
          TextField(
            keyboardType: TextInputType.number,
            onChanged: (s) => setState(() => seats = s.trim()),
            decoration: InputDecoration(
              labelText: 'Available seats',
              errorText: seatsError,
              errorMaxLines: 3,
            ),
          ),
          const SizedBox(height: 16),
          TextField(
            keyboardType: TextInputType.number,
            onChanged: (s) => setState(() => capacity = s.trim()),
            decoration: InputDecoration(
              labelText: 'Capacity',
              errorText: capacityError,
              errorMaxLines: 3,
            ),
          ),
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed:
              valid
                  ? () => Navigator.pop(context, <String, dynamic>{
                    'id': '${widget.code} ${widget.id}',
                    'status': status,
                    if (n != null) ...{'seats': n, 'capacity': max},
                  })
                  : null,
          child: const Text('Publish'),
        ),
      ],
    );
  }
}
