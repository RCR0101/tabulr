import 'dart:async';
import 'package:flutter/material.dart';
import '../../services/ui/responsive_service.dart';
import '../../utils/design_constants.dart';
import '../../widgets/common/app_tappable.dart';
import 'calendar_item.dart';

class SlotBlock extends StatelessWidget {
  final CalendarItem item;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  /// Larger text, for a list with the width to spare.
  final bool roomy;

  /// Its height on the week, which decides what fits. Null in a list.
  final double? height;

  const SlotBlock({super.key,
    required this.item,
    required this.onTap,
    required this.onLongPress,
    this.roomy = false,
    this.height,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final isScrapped = item.scrapped;
    final height = this.height ?? double.infinity;
    final tall = roomy || item.spanHours > 1 && height >= 90;
    // Classes are solid tiles, as on the timetable. Exams and events stay
    // tinted, so they don't pass for one.
    final solid =
        roomy && !isScrapped && item.type == CalendarItemType.classSlot;
    final ink = solid ? scheme.surface : scheme.onSurface;
    final quiet = solid ? scheme.surface : scheme.onSurfaceVariant;

    return AppTappable(
      onTap: onTap,
      onLongPress: onLongPress,
      child: AnimatedOpacity(
        duration: AppDesign.motionFast,
        opacity: isScrapped ? .38 : 1,
        child: Container(
          constraints: const BoxConstraints(minHeight: 44),
          decoration: BoxDecoration(
            color:
                solid
                    ? item.color
                    : Color.alphaBlend(
                      item.color.withValues(alpha: isScrapped ? .06 : .16),
                      AppDesign.cardColor(context),
                    ),
            borderRadius: AppDesign.innerBorderRadius(context),
          ),
          clipBehavior: Clip.antiAlias,
          // The phone's day list gives no height to stretch to.
          child: IntrinsicHeight(child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                width: 3,
                color:
                    isScrapped ? item.color.withValues(alpha: .35) : item.color,
              ),
              Expanded(
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    7,
                    tall ? 7 : 4,
                    6,
                    tall ? 7 : 4,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        item.title,
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: ink,
                          decoration:
                              isScrapped ? TextDecoration.lineThrough : null,
                        ),
                        // Beside something else, an exam's name needs a second line.
                        maxLines:
                            item.type == CalendarItemType.exam && height >= 62
                                ? 2
                                : 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (item.examRoom != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          item.examRoom!,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: item.color,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      if (item.subtitle.isNotEmpty) ...[
                        SizedBox(height: tall ? 2 : 0),
                        Text(
                          item.subtitle,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: roomy ? 12 : tall ? 10 : 9,
                            color: quiet,
                          ),
                          maxLines: tall ? 2 : 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                      if (item.instructor != null && height >= 56) ...[
                        const SizedBox(height: 2),
                        Text(
                          item.instructor!,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: ResponsiveService.clampedFontSize(
                              context,
                              roomy ? 12 : 9,
                            ),
                            color: quiet,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          )),
        ),
      ),
    );
  }
}

class TimeTile extends StatelessWidget {
  final String label;
  final TimeOfDay time;
  final VoidCallback onTap;

  const TimeTile({super.key,
    required this.label,
    required this.time,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final h = time.hourOfPeriod == 0 ? 12 : time.hourOfPeriod;
    final m = time.minute.toString().padLeft(2, '0');
    final p = time.hour < 12 ? 'AM' : 'PM';

    return AppTappable(
      onTap: onTap,
      borderRadius: AppDesign.inputBorderRadius(context, dense: true),
      child: InputDecorator(
        decoration: AppDesign.inputDecoration(context, label: label, dense: true),
        child: Text('$h:$m $p', style: theme.textTheme.bodyMedium),
      ),
    );
  }
}

class TimeIndicatorLine extends StatefulWidget {
  final int startHour;
  final int endHour;
  final double hourHeight;

  const TimeIndicatorLine({super.key,
    required this.startHour,
    required this.endHour,
    required this.hourHeight,
  });

  @override
  State<TimeIndicatorLine> createState() => _TimeIndicatorLineState();
}

class _TimeIndicatorLineState extends State<TimeIndicatorLine> {
  late Timer _timer;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(minutes: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final fractional = (now.hour - 8) + now.minute / 60.0;
    final range = (widget.endHour - widget.startHour + 1).toDouble();
    if (fractional < 0 || fractional > range) return const SizedBox.shrink();

    final scheme = Theme.of(context).colorScheme;
    return Positioned(
      top: fractional * widget.hourHeight - 1,
      left: 0,
      right: 0,
      child: Row(
        children: [
          Container(
            width: 10,
            height: 10,
            decoration: BoxDecoration(
              color: scheme.error,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: scheme.error.withValues(alpha: 0.3),
                  blurRadius: 4,
                ),
              ],
            ),
          ),
          Expanded(
            child: Container(
              height: 2,
              decoration: BoxDecoration(
                color: scheme.error,
                boxShadow: [
                  BoxShadow(
                    color: scheme.error.withValues(alpha: 0.2),
                    blurRadius: 3,
                    offset: const Offset(0, 1),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
