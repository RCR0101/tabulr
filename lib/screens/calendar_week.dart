part of 'calendar_screen.dart';

extension _CalendarWeek on _CalendarScreenState {
  Widget _buildWeekView(ThemeData theme) {
    final scheme = theme.colorScheme;
    final days = List.generate(7, (i) => _calendar.weekStart.add(Duration(days: i)));
    final dayLabels = DayConstants.weekDays;
    final today = DateTime.now();
    final bitsDays = [for (var i = 0; i < 7; i++) calendarDayForIndex(i)];
    final bannersByDay = [for (final day in days) _dayItems.bannersFor(day)];

    const startHour = 1;
    const endHour = 12;
    const hours = endHour - startHour + 1;
    const headerHeight = 58.0;
    const timeColWidth = 60.0;

    return LayoutBuilder(
      builder: (context, constraints) {
        final dayWidth = (constraints.maxWidth - timeColWidth) / 7;

        return Column(
          children: [
            // Day headings stay visually quiet so events remain the focus.
            Container(
              height: headerHeight,
              color: scheme.surface,
              child: Row(
                children: [
                  SizedBox(width: timeColWidth),
                  ...List.generate(7, (index) {
                    final isDayToday = _sameDay(days[index], today);
                    final banners = bannersByDay[index];
                    final hasExam = banners.any(
                      (banner) => banner.type == CalendarItemType.exam,
                    );
                    final hasAnnouncement = banners.any(
                      (banner) => banner.type == CalendarItemType.announcement,
                    );
                    final bitsDay = bitsDays[index];

                    return GestureDetector(
                      onLongPress:
                          bitsDay == null ? null : () => _showDayMenu(bitsDay),
                      child: Container(
                        width: dayWidth.clamp(44.0, double.infinity),
                        decoration: BoxDecoration(
                          color:
                              isDayToday
                                  ? scheme.primary.withValues(alpha: .025)
                                  : null,
                          border: Border(
                            left: BorderSide(
                              color: scheme.outlineVariant.withValues(
                                alpha: .55,
                              ),
                            ),
                            bottom: BorderSide(
                              color:
                                  isDayToday
                                      ? scheme.primary
                                      : scheme.outlineVariant.withValues(
                                        alpha: .7,
                                      ),
                              width: isDayToday ? 2 : 1,
                            ),
                          ),
                        ),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              dayLabels[index],
                              style: theme.textTheme.labelSmall?.copyWith(
                                color:
                                    isDayToday
                                        ? scheme.primary
                                        : scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 3),
                            Text(
                              '${days[index].day}',
                              style: theme.textTheme.titleMedium?.copyWith(
                                color:
                                    isDayToday
                                        ? scheme.primary
                                        : scheme.onSurface,
                                fontWeight:
                                    isDayToday
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (hasExam)
                                  Container(
                                    width: 4,
                                    height: 4,
                                    margin: const EdgeInsets.only(right: 4),
                                    decoration: BoxDecoration(
                                      color: scheme.error,
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                if (hasAnnouncement)
                                  Container(
                                    width: 4,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: AppDesign.warning(context),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),

            _buildBannerRow(bannersByDay, dayWidth, timeColWidth, theme),

            const Divider(height: 1),

            // Scrollable time grid
            Expanded(
              child: LayoutBuilder(builder: (context, room) {
                // The whole day on screen, unless that leaves tiles too short
                // to read and press.
                final hourHeight = (room.maxHeight / hours).clamp(44.0, 64.0);
                return SingleChildScrollView(
                child: SizedBox(
                  height: hours * hourHeight,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Time labels
                      SizedBox(
                        width: timeColWidth,
                        child: Column(
                          children: List.generate(hours, (i) {
                            final hour = startHour + i;
                            final label =
                                TimeSlotInfo.hourSlotNames[hour]
                                    ?.split('-')[0]
                                    .trim() ??
                                '$hour';
                            return SizedBox(
                              height: hourHeight,
                              child: Align(
                                alignment: Alignment.topRight,
                                child: Padding(
                                  padding: const EdgeInsets.only(
                                    right: 8,
                                    top: 2,
                                  ),
                                  child: Text(
                                    label,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontSize:
                                          ResponsiveService.clampedFontSize(
                                            context,
                                            10,
                                          ),
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                              ),
                            );
                          }),
                        ),
                      ),

                      // Day columns
                      ...List.generate(7, (dayIdx) {
                        final dayItems = _dayItems.forDay(
                          bitsDays[dayIdx],
                          date: days[dayIdx],
                        );
                        final isToday = _sameDay(days[dayIdx], today);

                        return SizedBox(
                          width: dayWidth,
                          child: Stack(
                            children: [
                              // Today column tint
                              if (isToday)
                                Positioned.fill(
                                  child: Container(
                                    color: scheme.primary.withValues(
                                      alpha: 0.03,
                                    ),
                                  ),
                                ),
                              // An hour is a tile
                              ...List.generate(hours, (i) {
                                return Positioned(
                                  top: i * hourHeight,
                                  left: 0,
                                  right: 0,
                                  height: hourHeight,
                                  child: Container(
                                    margin: const EdgeInsets.all(1.5),
                                    decoration: BoxDecoration(
                                      color: scheme.onSurface.withValues(
                                        alpha: 0.022,
                                      ),
                                      borderRadius: AppDesign.borderRadiusSm,
                                    ),
                                  ),
                                );
                              }),
                              ...sideBySide(dayItems).map((placed) {
                                final item = placed.item;
                                final top =
                                    (item.effectiveHour - startHour) *
                                    hourHeight;
                                final height =
                                    item.effectiveSpan * hourHeight - 2;
                                return Positioned(
                                  top: top + 1,
                                  left: 2 + placed.left * (dayWidth - 2),
                                  width: placed.width * (dayWidth - 2) - 2,
                                  height: height,
                                  child: SlotBlock(
                                    item: item,
                                    height: height,
                                    onTap: () => _showItemDetail(context, item),
                                    onLongPress: () => _showSlotMenu(item),
                                  ),
                                );
                              }),
                              if (isToday)
                                TimeIndicatorLine(
                                  startHour: startHour,
                                  endHour: endHour,
                                  hourHeight: hourHeight,
                                ),
                            ],
                          ),
                        );
                      }),
                    ],
                  ),
                ),
              );
              }),
            ),
          ],
        );
      },
    );
  }

  Widget _buildBannerRow(
    List<List<CalendarItem>> bannersByDay,
    double dayWidth,
    double timeColWidth,
    ThemeData theme,
  ) {
    if (bannersByDay.every((banners) => banners.isEmpty)) {
      return const SizedBox.shrink();
    }

    return Container(
      color: theme.colorScheme.surfaceContainerLow,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: timeColWidth),
          ...List.generate(7, (i) {
            final banners = bannersByDay[i];
            if (banners.isEmpty) return SizedBox(width: dayWidth);
            return SizedBox(
              width: dayWidth,
              child: Padding(
                padding: const EdgeInsets.all(2),
                child: Column(
                  children:
                      banners.map((item) {
                        return AppTappable(
                          borderRadius: AppDesign.innerBorderRadius(context),
                          onTap: () => _showItemDetail(context, item),
                          child: Container(
                            width: double.infinity,
                            margin: const EdgeInsets.only(bottom: 2),
                            padding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: item.color.withValues(alpha: 0.15),
                              borderRadius: AppDesign.innerBorderRadius(
                                context,
                              ),
                              border: Border(
                                left: BorderSide(color: item.color, width: 3),
                              ),
                            ),
                            child: Text(
                              item.title,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: item.color,
                                fontWeight: FontWeight.w600,
                                fontSize: ResponsiveService.clampedFontSize(
                                  context,
                                  9,
                                ),
                              ),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        );
                      }).toList(),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
