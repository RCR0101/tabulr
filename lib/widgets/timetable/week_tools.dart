import 'dart:async';
import '../plan_sync_status.dart';
import '../../services/core/plan_journal.dart';
import 'package:flutter/foundation.dart' show setEquals;
import 'package:flutter/material.dart';
import '../../models/calendar_event.dart';
import '../../models/course.dart';
import '../../models/timetable.dart';
import '../../services/core/registration.dart';
import '../../services/core/sample_timetable_service.dart';
import '../../services/core/timetable_editor_controller.dart';
import '../../services/core/week_options.dart';
import '../../services/core/clash_detector.dart';
import '../../services/data/auth_service.dart';
import '../../services/data/calendar_prefs_service.dart';
import '../../services/data/auto_load_cdc_service.dart';
import '../../services/data/branch_structure_service.dart';
import '../../services/data/profile_service.dart';
import 'free_hour_picker.dart';
import 'weekly_event_dialog.dart';
import '../../services/ui/toast_service.dart';
import '../../utils/datetime_utils.dart';
import '../../utils/design_constants.dart';
import '../common/app_dialog.dart';
import '../week_print.dart';
import '../../utils/course_code.dart';
import 'course_colour_scope.dart';
import 'course_palette.dart';

export 'course_colour_scope.dart' show WeekStyle;

Iterable<Widget> emptyCells(BuildContext context,List<DayOfWeek> days,List<int> hours,
    Rect Function(int day,int hour) place) sync* {
  final tools=WeekTools.of(context)!;
  final busy=WeekShape.of(tools.week.selectedSections.map((s)=>s.section));
  final avoid=WeekStyle.of(context)?.avoid;
  for(final (i,d) in days.indexed) {
    for(final (j,h) in hours.indexed) {
      if(busy.hours[d]!.contains(h))continue;
      final blocked=avoid?.contains('${d.name} $h')??false;
      final tile=place(i,j);
      yield Positioned.fromRect(rect:tile,
        child:Semantics(label:'${getDayName(d)} ${TimeSlotInfo.getHourRangeName([h])} · ${blocked?"Avoid":"Free"}',
          button:true,child:InkWell(onTap:()=>tools.slot(d,h),
            borderRadius:AppDesign.blockBorderRadius(context,height:tile.height,width:tile.width),
            child:blocked?Icon(Icons.block_rounded,size:tile.shortestSide<32?12:16):null)));
    }
  }
}

/// What the hour picker filters by. Compulsory courses are only those of one
/// semester: [picked], or else the running half of the student's [own] year.
Future<HourGroups> hourGroupsFor(List<String> branches, {required List<Course> courses,
    String? term, String? picked, String? own}) async {
  final service = BranchStructureService();
  final pools = await service.electivePoolsFor(branches);
  final semesters = await SampleTimetableService.semestersFor(courses, term: term);
  final semester = [picked, own].where(semesters.contains).firstOrNull ??
      semesters.where((s) => own != null && s.split('-').first == own.split('-').first).firstOrNull;
  if (semester == null) return (pools: pools, cdcs: pools.cdcs, semesters: semesters, semester: null);
  final slots = await service.getCoreCourseSlots(semester, branches.first, semester,
      branches.length > 1 ? branches.last : null);
  // As the timetable spells them, which is not always as the chart does.
  final offered = {for (final c in courses) c.courseCode};
  return (pools: pools, cdcs: {for (final slot in slots) for (final code in slot.options)
      AutoLoadCDCService.offeredCode(code, offered) ?? code},
      semesters: semesters, semester: semester);
}

class WeekTools extends StatefulWidget {
  const WeekTools({super.key,required this.editor,required this.child});
  final TimetableEditorController editor;
  final Widget child;
  static WeekToolsState? of(BuildContext context) => context.findAncestorStateOfType<WeekToolsState>();
  @override
  State<WeekTools> createState()=>WeekToolsState();
}

class WeekToolsState extends State<WeekTools> {
  Timetable get week=>widget.editor.currentTimetable!;
  StudentStore get store => widget.editor.journal.store;
  Registration? registration;
  final _assessed = <String, String>{};
  int _revision = -1;

  // Only solve for the hovered target. Every meeting of that section
  // participates, including meetings on other days.
  String? assess(String code, String from, String to) {
    final reg = registration;
    if (reg == null || reg.week != week) return null;
    final revision = widget.editor.selectionRevision.value;
    if (revision != _revision) {
      _revision = revision;
      _assessed.clear();
    }
    return _assessed.putIfAbsent('$code $from $to', () {
      final key = '$code $from';
      if (reg.closed.contains('$code $to')) return 'Full';
      final plan = reg.targetedRepair(key, to);
      if (plan == null) return 'No fit';
      return plan.isDirect ? 'Fits' : 'Repair';
    });
  }
  final colors=<String,int>{};
  final avoided=<String>{};
  @override
  void initState(){
    super.initState();
    reload();
  }
  final _watches = <StreamSubscription<List<String>>>[];
  int _load = 0;
  void _stopWatching() {
    for (final sub in _watches) {
      sub.cancel();
    }
    _watches.clear();
  }

  void _applyAvoid(List<String> rows) {
    avoided..clear()..addAll(rows);
    if (!setEquals(widget.editor.avoidHours.value, avoided)) {
      widget.editor.avoidHours.value = Set.of(avoided);
    }
  }

  void _applyColors(List<String> rows) {
    colors..clear()..addAll(decodeCourseColours(rows));
  }

  @override
  void dispose() {
    _stopWatching();
    super.dispose();
  }

  Future<void> reload() async {
    final reg = Registration(week);
    final turn = ++_load;
    _stopWatching();
    bool active() => mounted && turn == _load && reg.week == widget.editor.currentTimetable;
    void watch(String key, void Function(List<String>) apply) {
      final record = store.synced(key);
      if (record != null) {
        _watches.add(record.watch((rows) {
          if (active()) setState(() => apply(rows));
        }));
      }
    }
    void applyMarks(List<String> rows) {
      registration = reg..apply(rows);
      _assessed.clear();
    }
    void applySetup(List<String> rows) {
      reg.applySetup(rows);
      _assessed.clear();
    }
    watch(reg.key, applyMarks);
    watch(reg.setupKey, applySetup);
    watch('avoid', _applyAvoid);
    // Standalone editors and weeks from another campus use their own store.
    final localColors = context.getInheritedWidgetOfExactType<WeekStyle>()?.scope != store.scope;
    if (localColors) watch('colors', _applyColors);
    // Initialise each record independently. A slow colours read must never
    // overwrite a newer registration event from the live listener.
    Future<void> load(String key, void Function(List<String>) apply) async {
      final rows = await store.list(key);
      if (active()) setState(() => apply(rows));
    }
    await Future.wait([
      load(reg.key, applyMarks),
      load(reg.setupKey, applySetup),
      load('avoid', _applyAvoid),
      if (localColors) load('colors', _applyColors),
    ]);
  }
  @override
  Widget build(BuildContext context) {
    final shared = WeekStyle.of(context);
    return WeekStyle(
      colors: shared != null && shared.scope == store.scope ? shared.colors : Map.of(colors),
      avoid: Set.of(avoided),
      child: widget.child,
    );
  }

  /// Switches at once: Undo takes it back. Only asks when other courses would
  /// have to move too, which the student hasn't seen.
  Future<void> swap(String code, String from, String to) async {
    final tt = week;
    final reg = Registration(tt);
    await reg.load();
    if (!mounted || tt != week) return;
    final revision = widget.editor.selectionRevision.value;
    final plan = reg.targetedRepair('$code $from', to);
    if (plan == null) {
      final target = tt.availableCourses
          .where((c) => c.courseCode == code)
          .expand((c) => c.sections)
          .where((s) => s.sectionId == to)
          .firstOrNull;
      final inTheWay = [
        for (final s in tt.selectedSections)
          if (target != null &&
              !(s.courseCode == code && s.sectionId == from) &&
              WeekShape.slotsOf(s.section).toSet().intersection(WeekShape.slotsOf(target).toSet()).isNotEmpty)
            '${s.courseCode} ${s.sectionId}',
      ];
      ToastService.showWarning(
        inTheWay.isEmpty
            ? 'There is no way to take $code $to without a clash.'
            : '$to clashes with ${inTheWay.join(' and ')}, and nothing else can move to fit it.',
      );
      return;
    }
    if (!plan.isDirect) {
      final ok = await AppDialog.adaptive<bool>(
        context: context,
        title: 'Move ${plan.collateralChanges.length == 1 ? 'another class' : '${plan.collateralChanges.length} more classes'} too?',
        subtitle: 'To fit $code $to',
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            WeekPrint(sections: plan.newSections, compareWith: tt.selectedSections, dayLetters: true),
            for (final change in plan.collateralChanges) Text(change.summary),
            if (plan.lostFreeDays.isNotEmpty)
              Text('Loses ${plan.lostFreeDays.map((d) => getDayName(d)).join(', ')} off'),
          ],
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, true), child: const Text('Switch')),
        ],
      );
      // Once the question has gone, or the class slides over behind it.
      if (ok == true && mounted && !MediaQuery.disableAnimationsOf(context)) {
        await Future<void>.delayed(AppDesign.motionStandard);
      }
      if (ok != true || !mounted || tt != week ||
          revision != widget.editor.selectionRevision.value) {
        return;
      }
    }
    final full = reg.closed.contains('$code $to');
    widget.editor.sectionShuffle(
      plan.newSections,
      done: full ? 'Switched to $code $to, which you marked full' : 'Switched to $code $to',
    );
  }

  /// A change is never refused because of a lock: the student is told. The mark
  /// stays with its section, so Undo brings the lock back with it.
  void tellLocks(List<SelectedSection> before, List<SelectedSection> after) {
    final marks = registration?.registered ?? const <String>{};
    final now = after.map(Registration.id).toSet();
    final lost = [
      for (final s in before)
        if (marks.contains(Registration.id(s)) && !now.contains(Registration.id(s))) s,
    ];
    if (lost.isEmpty) return;
    final first = lost.first;
    final instead = after
        .where((s) => s.courseCode == first.courseCode && s.section.type == first.section.type)
        .firstOrNull;
    final message = lost.length > 1
        ? 'You had marked ${lost.length} of those as got on ERP. They are off this timetable now.'
        : 'You had marked ${Registration.id(first)} as got on ERP. '
            '${instead == null ? 'It is off this timetable now.' : '${instead.sectionId} isn’t marked yet.'}';
    // After the edit's own message, which this one stands in for.
    scheduleMicrotask(() {
      if (!mounted) return;
      ToastService.showWarning(
        message,
        actionLabel: 'Undo',
        onAction: widget.editor.undoFrom(widget.editor.selectionRevision.value),
      );
    });
  }

  Future<void> slot(DayOfWeek day,int hour) async {
    final tt=week;
    if(WeekShape.of(tt.selectedSections.map((s)=>s.section)).hours[day]!.contains(hour)) return;
    final key='${day.name} $hour';
    final reg = Registration(tt);
    await reg.loadMarks();
    if (!mounted || tt != week) return;
    final search = <HourMatch>[];
    for(final c in tt.availableCourses){
      if(!c.offersBasis(tt.creditBasis))continue;
      for(final s in c.sections){
        if(!s.schedule.any((e)=>e.days.contains(day)&&e.hours.contains(hour))) continue;
        final proposed=[
          for(final old in tt.selectedSections)
            if(old.courseCode!=c.courseCode||old.section.type!=s.type) old,
          SelectedSection(courseCode:c.courseCode,sectionId:s.sectionId,section:s),
        ];
        if(reg.allows(proposed) && !ClashDetector.detectClashes(proposed,tt.availableCourses).any((w)=>w.severity==ClashSeverity.error)){
          search.add((course:c,section:s));
        }
      }
    }
    final profile = ProfileService().cached;
    final profileBranches = [profile.primaryBranch, profile.secondaryBranch]
        .whereType<String>().where((code) => code.isNotEmpty).toSet().toList();
    final owner = AuthService().userDocId;
    final revision = widget.editor.selectionRevision.value;
    await AppDialog.open<void>(context: context, maxWidth: 600, builder: (ctx) => FreeHourPicker(
      day: day, hour: hour, matches: search, selections: tt.selectedSections,
      avoided: avoided.contains(key),
      branches: profileBranches.isEmpty ? _slotBranches ?? const [] : profileBranches,
      loadGroups: (branches, semester) async {
        if (profileBranches.isEmpty) _slotBranches = branches;
        final groups = await hourGroupsFor(branches, courses: tt.availableCourses, term: tt.term,
            picked: semester ?? _slotSemester, own: profile.currentSemester);
        if (semester != null) _slotSemester = semester;
        return groups;
      },
      onPreference: () async {
        Navigator.pop(ctx);
        if (!mounted || tt != widget.editor.currentTimetable) return;
        final before = {...avoided};
        if (!avoided.remove(key)) avoided.add(key);
        final saved = await store.patch('avoid', before, avoided);
        if (mounted) {
          if (!saved) ToastService.showError('Could not save the time preference.');
          await reload();
        }
      },
      onEvent: owner == null ? null : () async {
        Navigator.pop(ctx);
        final range = FreeSlotRange(hour, hour);
        final title = await showWeeklyEventDialog(context,
            title: 'Weekly event', dayLabel: getDayName(day), range: range);
        if (title == null || title.trim().isEmpty || !mounted || AuthService().userDocId != owner) return;
        try {
          await CalendarPrefsService().addEvent(owner, CalendarEvent(
            id: DateTime.now().microsecondsSinceEpoch.toString(), title: title.trim(),
            day: day, hour: hour, durationHours: 1, type: 'custom',
            startTime: range.start, endTime: range.end));
          ToastService.showSuccess('Added. See it in Week & Exams, under Calendar.');
        } catch (_) {
          ToastService.showError('Could not save event. Try again.');
        }
      },
      onPick: (row) {
        Navigator.pop(ctx);
        if (!mounted || tt != widget.editor.currentTimetable ||
            revision != widget.editor.selectionRevision.value) {
          ToastService.showInfo('The week changed. Reopen this hour to see updated sections.');
          return;
        }
        final code = row.course.courseCode;
        final id = row.section.sectionId;
        if (registration?.closed.contains('$code $id') == true) {
          ToastService.showInfo('This section was just marked full.');
          return;
        }
        final old = tt.selectedSections.where((s) =>
            s.courseCode == code && s.section.type == row.section.type).firstOrNull;
        if (old == null) {
          widget.editor.addSection(code, id);
        } else {
          swap(code, old.sectionId, id);
        }
      },
    ));
  }

  List<String>? _slotBranches;
  String? _slotSemester;

  Future<void> customize()async{
    final prefs = store;
    final originalHours = {...avoided};
    final parent = context.getInheritedWidgetOfExactType<WeekStyle>();
    final shared = parent?.scope == prefs.scope ? parent : null;
    final originalColors = Map.of(shared?.colors ?? colors);
    final next = {...originalHours};
    final picks = {...originalColors};
    final storedKeys = {for (final code in picks.keys) normalizeCourseCode(code): code};
    String keyFor(String code) => storedKeys[normalizeCourseCode(code)] ?? code;
    final codes = {
      for (final s in week.selectedSections) normalizeCourseCode(s.courseCode): s.courseCode,
    }.values;
    bool erase=false;
    final ok=await AppDialog.open<bool>(context:context,maxWidth:580,builder:(ctx)=>StatefulBuilder(builder:(ctx,update){
      final palette = AppDesign.timetableColors(ctx);
      final resolved = CoursePalette.forSections(ctx, week.selectedSections, choices: picks);
      final owners = <int, String>{
        for (final code in codes)
          if (picks[keyFor(code)] == resolved.slotFor(code)) resolved.slotFor(code): code,
      };
      Widget swatch(String code, int index) {
        final owner = owners[index];
        final locked = owner != null && owner != code;
        final color = palette[index];
        return IconButton(
          tooltip: locked ? 'Reserved for $owner' : '$code colour ${index + 1}',
          isSelected: resolved.slotFor(code) == index,
          onPressed: locked ? null : () => update(() => picks[keyFor(code)] = index),
          icon: locked
              ? Icon(Icons.lock_outline, color: color, size: 16)
              : Icon(Icons.circle_outlined, color: color),
          selectedIcon: Icon(Icons.check_circle, color: color),
        );
      }

      return SizedBox(height:610,child:Column(children:[
        Padding(padding:const EdgeInsets.all(12),child:Row(children:[
          Expanded(child:Text('Week preferences',style:Theme.of(ctx).textTheme.titleLarge)),
          FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Save')),
        ])),
        Expanded(child:ListView(padding:const EdgeInsets.all(16),children:[
          if (prefs.sync != null) ...[
            PlanSyncStatus(prefs.synced('avoid'), label: 'Hours'),
            PlanSyncStatus(prefs.synced('colors'), label: 'Colours'),
            const SizedBox(height: 10),
          ],
          const Text('Tap or drag across hours to avoid in the generator. These are preferences, not hard limits.'),
          const SizedBox(height:10),
          Row(children:[const SizedBox(width:48),for(final d in DayOfWeek.values) Expanded(child:Center(child:Text(d.name)))]),
          Row(children:[
            Column(children:[for(int h=1;h<=12;h++)SizedBox(width:48,height:32,child:Center(child:Text('${(h+6)%12+1} ${h<5?"am":"pm"}')))]),
            Expanded(child:LayoutBuilder(builder:(_,box){
              void mark(Offset p,bool start){
                final x=(p.dx/box.maxWidth*6).floor(), y=p.dy~/32;
                if(x<0||x>=6||p.dy<0||y>=12)return;
                final k='${DayOfWeek.values[x].name} ${y+1}';
                if(start)erase=next.contains(k);
                update((){if(erase){next.remove(k);}else{next.add(k);}});
              }
              return GestureDetector(onPanStart:(d)=>mark(d.localPosition,true),onPanUpdate:(d)=>mark(d.localPosition,false),
                child:Column(children:[
                  for(int h=1;h<=12;h++)
                    Row(children:[for(final d in DayOfWeek.values)Expanded(child:Semantics(
                      label:'${getDayName(d)} ${TimeSlotInfo.getHourRangeName([h])}',selected:next.contains('${d.name} $h'),
                      child:InkWell(onTap:()=>mark(Offset((d.index+.5)*box.maxWidth/6,(h-.5)*32),true),
                        child:Container(height:32,alignment:Alignment.center,decoration:BoxDecoration(border:Border.all(color:Theme.of(ctx).dividerColor),
                          color:next.contains('${d.name} $h')?Theme.of(ctx).colorScheme.primaryContainer:null),
                          child:next.contains('${d.name} $h')?const Icon(Icons.block,size:17):null))))]),
                ]));
            })),
          ]),
          Wrap(children:[
            TextButton(onPressed:()=>update(next.clear),child:const Text('Clear hours')),
          ]),
          Text('Course colours',style:Theme.of(ctx).textTheme.titleMedium),
          const Text('Each course gets its own colour. Reset a custom colour to free it up.'),
          for (final code in codes) ...[
            const SizedBox(height: 10),
            Row(children: [
              Icon(Icons.circle, size: 12, color: resolved.colorFor(code)),
              const SizedBox(width: 8),
              Expanded(child: Text(code)),
              Text(
                !picks.containsKey(keyFor(code)) ? 'Automatic'
                    : owners[resolved.slotFor(code)] == code ? 'Custom' : 'Adjusted for this week',
                style: Theme.of(ctx).textTheme.labelSmall,
              ),
              if (picks.containsKey(keyFor(code)))
                IconButton(
                  tooltip: 'Default colour',
                  icon: const Icon(Icons.restart_alt),
                  onPressed: () => update(() => picks.remove(keyFor(code))),
                ),
            ]),
            LayoutBuilder(builder: (_, box) {
              final columns = box.maxWidth >= palette.length * 48
                  ? palette.length : (palette.length / 2).ceil();
              return Wrap(children: [
                for (var i = 0; i < palette.length; i++)
                  SizedBox(width: box.maxWidth / columns, child: swatch(code, i)),
              ]);
            }),
          ],
        ])),
      ]));
    }));
    if(ok==true) {
      Iterable<String> encode(Map<String,int> map) =>
          map.entries.map((e) => '${e.key}|${e.value}');
      final results = await Future.wait([
        prefs.patch('avoid', originalHours, next),
        prefs.patch('colors', encode(originalColors), encode(picks)),
      ]);
      if (results.contains(false)) ToastService.showWarning('Some preferences could not be saved.');
      if (mounted && prefs.sync == null) {
        await shared?.refresh?.call();
        if (mounted) await reload();
      }
    }
  }
}
