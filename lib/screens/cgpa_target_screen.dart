import 'package:flutter/material.dart';
import '../services/data/device_preferences.dart';

import '../models/cgpa_data.dart';
import '../utils/design_constants.dart';
import '../widgets/common/app_tab_bar.dart';
import '../widgets/app_workspaces.dart';
import '../utils/page_info_helper.dart';
import '../widgets/cgpa/grade_plan_tab.dart';
import '../widgets/cgpa/next_semester_tab.dart';
import '../widgets/cgpa/retakes_tab.dart';

enum CgpaTargetTab {
  thisSemester('This semester'),
  nextSemester('Next semester'),
  retakes('Retakes');

  const CgpaTargetTab(this.label);
  final String label;
}

/// One target CGPA, and three ways to get there.
class CgpaTargetScreen extends StatefulWidget {
  const CgpaTargetScreen({
    super.key,
    required this.cgpaData,
    this.profileId,
    this.initialTab,
  });

  final CGPAData cgpaData;

  /// Null for the student's own record. Each profile has its own target.
  final String? profileId;

  /// Null opens on the semester being graded, or the next one if none is.
  final CgpaTargetTab? initialTab;

  /// The target last set on this device, or null if none was.
  static Future<double?> savedTarget(String? profileId) async {
    try {
      final prefs = await DevicePreferences.open();
      return prefs.target(profileId);
    } catch (_) {
      return null;
    }
  }

  @override
  State<CgpaTargetScreen> createState() => _CgpaTargetScreenState();
}

class _CgpaTargetScreenState extends State<CgpaTargetScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: CgpaTargetTab.values.length,
    initialIndex:
        (widget.initialTab ??
                (GradePlanTab.allGraded(widget.cgpaData)
                    ? CgpaTargetTab.nextSemester
                    : CgpaTargetTab.thisSemester))
            .index,
    vsync: this,
  );

  late final double _cgpa = widget.cgpaData.cgpa;

  late double _target =
      _cgpa > 0 ? ((_cgpa * 10).floor() / 10 + 0.1).clamp(0.0, 10.0) : 8;
  late final TextEditingController _typed = TextEditingController(
    text: _target.toStringAsFixed(2),
  );
  bool _touched = false;
  bool _valid = true;

  late final double _bestRetakes = RetakesTab.bestPossible(widget.cgpaData);

  @override
  void initState() {
    super.initState();
    CgpaTargetScreen.savedTarget(widget.profileId).then((saved) {
      if (saved == null || !mounted || _touched) return;
      setState(() => _target = saved);
      _typed.text = saved.toStringAsFixed(2);
    });
  }

  @override
  void dispose() {
    _tabs.dispose();
    _typed.dispose();
    super.dispose();
  }

  /// Keeps the last usable target while the box is empty or half typed.
  Future<void> _onTyped(String text) async {
    final value = double.tryParse(text.trim().replaceAll(',', '.'));
    final valid = value != null && value > 0 && value <= 10;
    _touched = true;
    setState(() {
      _valid = valid;
      if (valid) _target = value;
    });
    if (!valid) return;
    try {
      final prefs = await DevicePreferences.open();
      await prefs.saveTarget(widget.profileId, value);
    } catch (_) {
      // Only a convenience: without storage they set it again.
    }
  }

  /// Where to look when [from] can't reach the target.
  Widget _elsewhere(CgpaTargetTab from) {
    final others = [
      if (from != CgpaTargetTab.nextSemester &&
          widget.cgpaData.requiredSgpa(
                targetCgpa: _target,
                nextCredits: NextSemesterTab.usualLoad(widget.cgpaData),
              ) <=
              10)
        CgpaTargetTab.nextSemester,
      if (from != CgpaTargetTab.retakes && _bestRetakes >= _target)
        CgpaTargetTab.retakes,
    ];
    // Worth a look even when they can't get all the way.
    final partial =
        from != CgpaTargetTab.retakes &&
        _bestRetakes > _cgpa &&
        !others.contains(CgpaTargetTab.retakes);
    Widget link(String label, CgpaTargetTab tab) => ActionChip(
      label: Text(label),
      onPressed: () => _tabs.animateTo(tab.index),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            others.isEmpty
                ? 'It would take more than one semester.'
                : 'It is possible with:',
          ),
          for (final tab in others) link(tab.label, tab),
          if (partial) link('See what retakes could do', CgpaTargetTab.retakes),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppDesign.appBar(
        context,
        titleWidget: AppDesign.iconTitle(
          context,
          area: AppWorkspace.degree,
          icon: Icons.flag_outlined,
          title: 'Reach a target',
          subtitle: 'What it takes to get the CGPA you want',
        ),
        actions: [
          PageInfoHelper.infoButton(context, PageInfoHelper.cgpaTarget),
        ],
      ),
      body: Column(
        children: [
          _targetBar(context),
          if (!_valid)
            Text(
              'Showing results for ${_target.toStringAsFixed(2)}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          AppTabBar(
            fitLabels: true,
            controller: _tabs,
            tabs: [for (final t in CgpaTargetTab.values) Tab(text: t.label)],
          ),
          Expanded(
            child: TabBarView(
              controller: _tabs,
              children: [
                GradePlanTab(
                  cgpaData: widget.cgpaData,
                  target: _target,
                  elsewhere: _elsewhere(CgpaTargetTab.thisSemester),
                ),
                NextSemesterTab(
                  cgpaData: widget.cgpaData,
                  target: _target,
                  elsewhere: _elsewhere(CgpaTargetTab.nextSemester),
                ),
                RetakesTab(
                  cgpaData: widget.cgpaData,
                  target: _target,
                  elsewhere: _elsewhere(CgpaTargetTab.retakes),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _targetBar(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Wrap(
        spacing: 24,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          SizedBox(
            width: 200,
            child: TextField(
              controller: _typed,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              style: theme.textTheme.titleLarge,
              decoration: AppDesign.inputDecoration(
                context,
                label: 'Target CGPA',
                hint: 'e.g. 8.5',
              ).copyWith(
                errorText: _valid ? null : 'Type a number up to 10',
                errorMaxLines: 3,
              ),
              onChanged: _onTyped,
            ),
          ),
          Text(
            _cgpa > 0
                ? 'CGPA now: ${_cgpa.toStringAsFixed(2)}'
                : 'No grades entered yet',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}
