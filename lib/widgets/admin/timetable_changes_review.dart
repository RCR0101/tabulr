import '../common/app_button_styles.dart';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../services/data/admin_service.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/design_constants.dart';
import '../common/app_dialog.dart';
import '../common/tabulr_mark.dart';

/// The edits a "Timetable changes-N" PDF proposes, checked against the live
/// timetable, with a tick per row. Rows needing a human start unticked with
/// their PDF snippet open. The server checks again when applying.
class TimetableChangesReview extends StatefulWidget {
  const TimetableChangesReview({super.key, required this.noticeId, this.preview});

  final String noticeId;

  /// A preview_changes_notice result to show instead of calling it (tests).
  final Map? preview;

  @override
  State<TimetableChangesReview> createState() => _TimetableChangesReviewState();
}

class _TimetableChangesReviewState extends State<TimetableChangesReview> {
  static const _order = ['check', 'apply', 'manual', 'missing', 'done'];
  static const _kinds = {
    'instructor': 'Instructor',
    'schedule': 'Room / hours',
    'exam': 'Exam dates',
    'new_course': 'New course',
  };

  List<Map<String, dynamic>>? _changes;
  String? _error;
  String _summary = '';
  final Set<String> _selected = {};
  // Kept across applies: the apply result re-judges rows but sends no images.
  final Map<String, Uint8List> _shots = {};
  final Set<String> _open = {};
  bool _applying = false;

  @override
  void initState() {
    super.initState();
    if (widget.preview != null) {
      _take(widget.preview!);
    } else {
      _load();
    }
  }

  void _take(Map data) {
    final list = [for (final c in (data['changes'] as List)) Map<String, dynamic>.from(c as Map)]
      ..sort((a, b) => _order.indexOf(a['status']).compareTo(_order.indexOf(b['status'])));
    _changes = list;
    _summary = '${data['summary'] ?? ''}';
    for (final c in list) {
      final shot = c['snippet'];
      if (shot is String && !_shots.containsKey(c['key'])) {
        _shots[c['key'] as String] = base64Decode(shot);
        if (const {'check', 'manual', 'missing'}.contains(c['status'])) {
          _open.add(c['key'] as String);
        }
      }
    }
    _selected
      ..clear()
      ..addAll(list.where((c) => c['status'] == 'apply').map((c) => c['key'] as String));
  }

  Future<void> _load() async {
    try {
      final data = await AdminService.previewChangesNotice(widget.noticeId);
      if (mounted) setState(() => _take(data));
    } catch (e) {
      if (mounted) setState(() => _error = AdminService.describeNoticeError(e));
    }
  }

  Future<void> _apply() async {
    setState(() => _applying = true);
    try {
      final data = await AdminService.applyChangesNotice(widget.noticeId, _selected.toList());
      ToastService.showSuccess('${data['applied']} changes applied to the timetable');
      if (mounted) setState(() => _take(data));
    } catch (e) {
      ToastService.showError('Could not apply: ${AdminService.describeNoticeError(e)}');
    } finally {
      if (mounted) setState(() => _applying = false);
    }
  }

  (Color, String) _status(BuildContext context, String status) => switch (status) {
    'apply' => (AppDesign.info(context), 'Ready'),
    'check' => (AppDesign.warning(context), 'Check'),
    'done' => (AppDesign.success(context), 'Already in'),
    'manual' => (AppDesign.danger(context), 'Add by hand'),
    _ => (AppDesign.danger(context), 'Not found'),
  };

  Widget _comparison(String label, String value, String other) {
    final words = value.split(' ');
    final reference = other.split(' ');
    var prefix = 0;
    while (prefix < words.length &&
        prefix < reference.length &&
        words[prefix] == reference[prefix]) {
      prefix++;
    }
    var end = words.length;
    var referenceEnd = reference.length;
    while (end > prefix && referenceEnd > prefix && words[end - 1] == reference[referenceEnd - 1]) {
      end--;
      referenceEnd--;
    }
    final scheme = Theme.of(context).colorScheme;
    return Text.rich(
      TextSpan(
        text: '$label: ',
        children: [
          for (final (i, word) in words.indexed)
            TextSpan(
              text: i == 0 ? word : ' $word',
              style:
                  i < prefix || i >= end || other.isEmpty
                      ? null
                      : TextStyle(
                        fontWeight: FontWeight.bold,
                        color: scheme.onSecondaryContainer,
                        backgroundColor: scheme.secondaryContainer,
                      ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    if (_error != null) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.error_outline, color: AppDesign.danger(context)),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      "Couldn't read this PDF",
                      style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 4),
                    SelectableText(_error!, style: text.bodyMedium),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          TextButton.icon(
            onPressed: () {
              setState(() => _error = null);
              _load();
            },
            icon: const Icon(Icons.refresh),
            label: const Text('Try again'),
          ),
        ],
      );
    }
    final changes = _changes;
    if (changes == null) {
      return const Padding(padding: EdgeInsets.all(24), child: Center(child: TileLoader()));
    }
    return SizedBox(
      width: 640,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(_summary, style: text.bodyMedium),
          Text(
            'Ticked rows still match what the PDF calls "existing". "Check" means '
            'the live data differs from it: tick it if the PDF is right anyway.',
            style: text.bodySmall?.copyWith(color: AppDesign.muted(context)),
          ),
          const SizedBox(height: 8),
          Flexible(
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: changes.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final c = changes[i];
                final key = c['key'] as String;
                final selectable = c['status'] == 'apply' || c['status'] == 'check';
                final (color, word) = _status(context, c['status'] as String);
                final before = '${c['before'] ?? ''}';
                final after = '${c['after'] ?? ''}';
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (i == 0 || changes[i - 1]['status'] != c['status'])
                      Padding(
                        padding: const EdgeInsets.only(top: 12, bottom: 4),
                        child: Text(
                          '$word · ${changes.where((row) => row['status'] == c['status']).length}',
                          style: text.titleSmall?.copyWith(color: color),
                        ),
                      ),
                    CheckboxListTile(
                      value: _selected.contains(key),
                      onChanged:
                          selectable && !_applying
                              ? (v) =>
                                  setState(() => v! ? _selected.add(key) : _selected.remove(key))
                              : null,
                      controlAffinity: ListTileControlAffinity.leading,
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        '${'${c['course']} ${c['section']}'.trim()} · ${_kinds[c['kind']] ?? c['kind']}',
                        style: text.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (before.isNotEmpty) _comparison('Now', before, after),
                          if (after.isNotEmpty)
                            _comparison(c['status'] == 'done' ? 'PDF' : 'New', after, before),
                          if ('${c['reason']}'.isNotEmpty)
                            Text('${c['reason']}', style: TextStyle(color: color)),
                          if (_shots[key] != null) ...[
                            Wrap(
                              spacing: 8,
                              children: [
                                TextButton.icon(
                                  style: AppButtonStyles.inline,
                                  onPressed:
                                      () => setState(
                                        () =>
                                            _open.contains(key)
                                                ? _open.remove(key)
                                                : _open.add(key),
                                      ),
                                  icon: Icon(
                                    _open.contains(key)
                                        ? Icons.expand_less
                                        : Icons.picture_as_pdf_outlined,
                                    size: 18,
                                  ),
                                  label: Text(
                                    _open.contains(key) ? 'Hide the PDF' : 'What the PDF says',
                                  ),
                                ),
                                TextButton.icon(
                                  icon: const Icon(Icons.zoom_in, size: 18),
                                  label: const Text('View source'),
                                  onPressed:
                                      () => AppDialog.panel(
                                        context: context,
                                        title: "PDF · ${c['course']} ${c['section']}",
                                        maxWidth: 1000,
                                        maxHeight: 720,
                                        builder:
                                            (_) => InteractiveViewer(
                                              maxScale: 12,
                                              child: Center(child: Image.memory(_shots[key]!)),
                                            ),
                                      ),
                                ),
                              ],
                            ),
                            if (_open.contains(key))
                              Container(
                                // The PDF is black on white in either theme.
                                color: Colors.white,
                                padding: const EdgeInsets.all(4),
                                child: Image.memory(
                                  _shots[key]!,
                                  filterQuality: FilterQuality.medium,
                                ),
                              ),
                          ],
                        ],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: FilledButton(
              onPressed: _selected.isEmpty || _applying ? null : _apply,
              child: Text(_applying ? 'Applying…' : 'Apply ${_selected.length}'),
            ),
          ),
        ],
      ),
    );
  }
}
