import 'package:flutter/material.dart';

import '../../models/cgpa_data.dart';
import '../../utils/design_constants.dart';
import '../common/tabulr_surface.dart';

/// The SGPA one more semester would need to average to reach [target].
class NextSemesterTab extends StatefulWidget {
  const NextSemesterTab({
    super.key,
    required this.cgpaData,
    required this.target,
    this.elsewhere,
  });

  final CGPAData cgpaData;
  final double target;

  /// Shown when the target is out of reach here.
  final Widget? elsewhere;

  /// The last semester's load, or a usual one for a new record.
  static double usualLoad(CGPAData data) {
    final points = data.trajectory();
    if (points.isNotEmpty) return points.last.credits;
    return data.isInCreditHours == true ? 57 : 20;
  }

  @override
  State<NextSemesterTab> createState() => _NextSemesterTabState();
}

class _NextSemesterTabState extends State<NextSemesterTab>
    with AutomaticKeepAliveClientMixin {
  late final TextEditingController _load;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    final n = NextSemesterTab.usualLoad(widget.cgpaData);
    _load = TextEditingController(text: n % 1 == 0 ? '${n.toInt()}' : '$n');
  }

  @override
  void dispose() {
    _load.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final quiet = theme.textTheme.bodyMedium?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    final unit =
        widget.cgpaData.isInCreditHours == true ? 'credit hours' : 'units';
    final credits = double.tryParse(_load.text.trim()) ?? 0;
    final needed =
        credits > 0
            ? widget.cgpaData.requiredSgpa(
              targetCgpa: widget.target,
              nextCredits: credits,
            )
            : null;
    // Rounded up: averaging the rounded-down figure would just miss.
    final sgpa = needed == null ? 0.0 : (needed * 100 - 1e-6).ceil() / 100;
    final target = widget.target.toStringAsFixed(2);
    final outOfReach = needed != null && sgpa > 10;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: TabulrSurface(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const SizedBox(width: double.infinity),
                Text(
                  'How many $unit will you take?',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: 160,
                  child: TextField(
                    controller: _load,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: AppDesign.inputDecoration(
                      context,
                      label: unit[0].toUpperCase() + unit.substring(1),
                    ),
                    onChanged: (_) => setState(() {}),
                  ),
                ),
                const SizedBox(height: 24),
                if (needed == null)
                  Text('Enter the $unit to see the SGPA you need.', style: quiet)
                else if (outOfReach) ...[
                  Text(
                    'Not possible in one semester. Even a perfect 10 would '
                    'leave you below $target.',
                    style: theme.textTheme.bodyLarge,
                  ),
                  if (widget.elsewhere case final other?) other,
                ] else if (sgpa <= 0)
                  Text(
                    'Any passing semester keeps you at $target or above.',
                    style: theme.textTheme.bodyLarge,
                  )
                else ...[
                  Text('SGPA you need', style: quiet),
                  Text(
                    sgpa.toStringAsFixed(2),
                    style: theme.textTheme.displaySmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                Text(
                  'Counts only the grades you have entered so far.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
