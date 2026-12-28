import 'package:flutter/material.dart';

import '../models/cdc_slot.dart';
import '../services/core/plan_journal.dart';
import '../services/core/semester_plan.dart';
import '../services/data/config_service.dart';
import '../services/data/student_batch.dart';
import '../services/ui/toast_service.dart';
import 'common/app_dialog.dart';

int plannerStart() => SemesterPlan.firstTerm(
  ConfigService().currentTerm,
  currentStudentBatch(),
  DateTime.now(),
);

Future<({int index, String code})?> pickDestination(
  BuildContext context,
  SemesterPlan plan,
  List<List<String>> terms,
  CdcSlot slot, {
  int? suggested,
  List<String> Function(String, int)? preview,
}) async {
  final batch = currentStudentBatch();
  final at = SemesterPlan.position(terms, slot.options);
  if (at != null) {
    ToastService.showInfo('Already planned in ${plan.label(at, batch)}');
    return null;
  }
  final code =
      slot.options.length == 1
          ? slot.options.first
          : await AppDialog.adaptive<String>(
            context: context,
            title: 'Choose one course',
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final option in slot.options)
                  ListTile(
                    title: Text(option),
                    onTap: () => Navigator.pop(context, option),
                  ),
              ],
            ),
          );
  if (code == null || !context.mounted) return null;
  final index = await AppDialog.adaptive<int>(
    context: context,
    title: 'Plan $code',
    subtitle: plan.name,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < terms.length; i++)
          ListTile(
            title: Text(plan.label(i, batch)),
            subtitle: Text(
              [
                '${terms[i].length} courses${i == suggested ? " · Curriculum term" : ""}',
                ...?preview?.call(code, i),
              ].join('\n'),
            ),
            trailing: const Icon(Icons.add),
            onTap: () => Navigator.pop(context, i),
          ),
      ],
    ),
  );
  return index == null ? null : (index: index, code: code);
}

Future<void> planFromAudit(BuildContext context, CdcSlot slot) async {
  final store = StudentStore.current();
  final plans = SemesterPlan.decode(
    await store.list(SemesterPlan.index),
    plannerStart(),
  );
  if (!context.mounted) return;
  final plan =
      plans.length == 1
          ? plans.first
          : await AppDialog.adaptive<SemesterPlan>(
            context: context,
            title: 'Choose a plan',
            content: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (final p in plans)
                  ListTile(
                    title: Text(p.name),
                    onTap: () => Navigator.pop(context, p),
                  ),
              ],
            ),
          );
  if (plan == null || !context.mounted) return;
  final terms = SemesterPlan.unpack(await store.list(plan.key));
  if (!context.mounted) return;
  final pick = await pickDestination(context, plan, terms, slot);
  if (pick == null ||
      !context.mounted ||
      store.scope != StudentStore.current().scope) {
    return;
  }
  final before = await store.list(plan.key);
  final latest = SemesterPlan.unpack(before);
  if (pick.index >= latest.length ||
      SemesterPlan.position(latest, slot.options) != null) {
    ToastService.showInfo('Plan changed. Check the semester planner.');
    return;
  }
  latest[pick.index].add(pick.code);
  final ok =
      await plan.register(store) &&
      await store.patch(plan.key, before, SemesterPlan.pack(latest));
  if (ok) {
    ToastService.showSuccess(
      '${pick.code} added to ${plan.label(pick.index, currentStudentBatch())}',
    );
  } else {
    ToastService.showError('Couldn’t save the plan on this device.');
  }
}

Future<SemesterPlan?> chooseSemesterPlan(
  BuildContext context,
  StudentStore store,
  SemesterPlan active,
  List<List<String>> terms,
) async {
  final rows = await store.list(SemesterPlan.index);
  if (!context.mounted) return null;
  final plans = SemesterPlan.decode(
    rows,
    active.key == SemesterPlan.main ? active.start : plannerStart(),
  );
  final action = await AppDialog.adaptive<String>(
    context: context,
    title: 'Semester plans',
    content: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final p in plans)
          ListTile(
            title: Text(p.name),
            subtitle: Text(p.label(0, currentStudentBatch())),
            trailing: p.key == active.key ? const Icon(Icons.check) : null,
            onTap: () => Navigator.pop(context, p.key),
          ),
        const Divider(),
        for (final (id, icon, text) in [
          ('new', Icons.add, 'New plan'),
          ('copy', Icons.copy, 'Duplicate current plan'),
          ('rename', Icons.edit_outlined, 'Rename current plan'),
          ('start', Icons.event, 'Change first semester'),
          if (active.key != SemesterPlan.main)
            ('delete', Icons.delete_outline, 'Delete current plan'),
        ])
          ListTile(
            leading: Icon(icon),
            title: Text(text),
            onTap: () => Navigator.pop(context, id),
          ),
      ],
    ),
  );
  if (action == null || !context.mounted) return null;
  for (final p in plans) {
    if (p.key == action) return p;
  }
  if (action == 'delete') {
    if (!await AppDialog.confirm(
      context: context,
      title: 'Delete ${active.name}?',
      message: 'This removes the alternative plan across your devices.',
      confirmLabel: 'Delete',
      isDangerous: true,
    )) {
      return null;
    }
    if (await store.patch(
      SemesterPlan.index,
      rows,
      rows.where((r) => !r.startsWith('${active.key}|')),
    )) {
      await store.put(active.key, []);
      return plans.first;
    }
    ToastService.showError('Couldn’t delete this plan.');
    return null;
  }
  final creating = action == 'new' || action == 'copy';
  var start = action == 'new' ? plannerStart() : active.start;
  var name = active.name;
  if (action == 'start') {
    final first = plannerStart();
    final batch = currentStudentBatch();
    final chosen = await AppDialog.adaptive<int>(
      context: context,
      title: 'First semester',
      subtitle:
          'All courses stay in their current columns. Dates and forecasts shift together.',
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (
            var i = batch == null ? first - 2 : batch * 2;
            i <= first + 6;
            i++
          )
            ListTile(
              title: Text(SemesterPlan('', '', i).label(0, batch)),
              trailing: i == active.start ? const Icon(Icons.check) : null,
              onTap: () => Navigator.pop(context, i),
            ),
        ],
      ),
    );
    if (chosen == null) return null;
    start = chosen;
  } else {
    final input = await AppDialog.input(
      context: context,
      title: 'Plan name',
      initialValue:
          action == 'new'
              ? ''
              : action == 'copy'
              ? '${active.name} copy'
              : name,
      confirmLabel: 'Save',
    );
    if (input == null || input.trim().isEmpty) return null;
    name = input.trim();
    if (plans.any(
      (p) =>
          (creating || p.key != active.key) &&
          p.name.toLowerCase() == name.toLowerCase(),
    )) {
      ToastService.showInfo('That plan name is already in use.');
      return null;
    }
  }
  if (creating) {
    return saveSemesterCopy(
      store,
      SemesterPlan('', name, start),
      name,
      action == 'copy' ? terms : SemesterPlan.unpack([]),
    );
  }
  final next = SemesterPlan(active.key, name, start);
  final ok = await store.patch(SemesterPlan.index, rows, [
    ...rows.where((r) => !r.startsWith('${next.key}|')),
    next.encoded,
  ]);
  if (!ok) {
    ToastService.showError('Couldn’t save the plan details.');
    return null;
  }
  return next;
}

Future<SemesterPlan?> saveSemesterCopy(
  StudentStore store,
  SemesterPlan source,
  String name,
  List<List<String>> terms,
) async {
  final rows = await store.list(SemesterPlan.index);
  if (SemesterPlan.decode(
    rows,
    source.start,
  ).any((p) => p.name.toLowerCase() == name.toLowerCase())) {
    ToastService.showInfo('That plan name is already in use.');
    return null;
  }
  final next = SemesterPlan(
    'semesters.${DateTime.now().microsecondsSinceEpoch}',
    name,
    source.start,
  );
  if (!await store.put(next.key, SemesterPlan.pack(terms)) ||
      !await store.patch(SemesterPlan.index, rows, [...rows, next.encoded])) {
    ToastService.showError('Couldn’t save the new plan.');
    return null;
  }
  return next;
}
