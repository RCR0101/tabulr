import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../models/export_options.dart';
import '../../models/timetable.dart';
import '../../services/core/timetable_service.dart';
import '../../services/data/auth_service.dart';
import '../../services/data/calendar_feed_service.dart';
import '../../services/data/config_service.dart';
import '../../services/ui/export_service.dart';
import '../../services/ui/secure_logger.dart';
import '../../services/ui/native_share.dart';
import '../../services/ui/theme_service.dart';
import '../../services/ui/toast_service.dart';
import '../common/app_button.dart';
import '../common/app_dialog.dart';
import '../common/guided_steps.dart';
import '../error_dialog.dart';
import '../export_options_dialog.dart';
import '../timetable_widget.dart';

Future<void> showExportComplete(BuildContext context, String filePath) async {
  final path = filePath.replaceAll('\\', '/');
  final name = path.split('/').last;
  // A browser says where it went itself.
  if (name == path) {
    ToastService.showSuccess('Downloaded $name');
    return;
  }
  await AppDialog.adaptive<void>(
    context: context,
    title: 'Export successful',
    icon: Icons.check_circle_outline,
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        SelectableText(name, style: Theme.of(context).textTheme.titleSmall),
        ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(horizontal: 10),
            title: const Text('File location'),
            children: [SelectableText(filePath)],
          ),
      ],
    ),
    actions: [AppButton(label: 'Done', onTap: () => Navigator.pop(context))],
  );
}

Future<void> exportTimetableToIcs(BuildContext context, Timetable? tt) async {
  if (tt == null || tt.selectedSections.isEmpty) {
    ToastService.showWarning(
      'Add courses to your timetable before exporting.',
    );
    return;
  }

  // Same conditional-export dialog the PNG export uses, so the calendar file
  // carries only the fields the user wants.
  final ExportOptions? exportOptions = await ExportOptionsDialog.show(
    context,
    image: false,
  );
  if (exportOptions == null) return; // User cancelled.
  if (!context.mounted) return;

  try {
    final filePath = await ExportService.exportToICS(
      tt.selectedSections,
      timetableId: tt.id,
      calendarName: tt.name,
      campusId: tt.campus.code,
      options: exportOptions,
    );

    if (!context.mounted) return;

    if (!kIsWeb) return await showExportComplete(context, filePath);
    // The file alone does nothing, and nobody knew to open it.
    await AppDialog.adaptive<void>(
      context: context,
      title: 'One more step',
      subtitle: 'Your classes aren’t in your calendar yet',
      icon: Icons.event_available_outlined,
      content: const Text(
        'Open the file you just downloaded, then choose your calendar app and press Save or Add all. '
        'You will find it in your downloads.',
      ),
      actions: [AppButton(label: 'Got it', onTap: () => Navigator.pop(context))],
    );
  } catch (e) {
    if (context.mounted) ErrorDialog.show(context, 'Export failed: $e');
  }
}

/// A link the student's calendar app subscribes to, so section changes,
/// holidays and their exam room arrive without re-exporting.
Future<void> showLiveCalendarLink(BuildContext context, Timetable? tt) async {
  final auth = AuthService();
  final owner = auth.userDocId;
  if (owner == null || !auth.isAuthenticated) {
    ToastService.showInfo('Sign in with Google to get a live calendar link.');
    return;
  }
  if (ConfigService().calendarFeedsOff) {
    ToastService.showInfo('Live calendar links are switched off right now.');
    return;
  }
  if (tt == null || tt.selectedSections.isEmpty) {
    ToastService.showWarning('Add courses to your timetable first.');
    return;
  }
  final String token;
  try {
    token = await CalendarFeedService().tokenFor(owner: owner, timetableId: tt.id);
  } catch (e) {
    if (context.mounted) ErrorDialog.show(context, 'Could not create the link: $e');
    return;
  }
  if (!context.mounted) return;

  if (auth.userDocId != owner) return;
  await showCalendarSubscription(
    context, tt, token,
    onTurnOff: () {
      if (auth.userDocId != owner) throw StateError('Account changed.');
      return CalendarFeedService().turnOff(owner: owner, timetableId: tt.id);
    },
  );
}

Future<void> showCalendarSubscription(
  BuildContext context,
  Timetable tt,
  String token, {
  required Future<void> Function() onTurnOff,
}) async {
  Future<void> open(String url) =>
      launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);

  var turningOff = false;
  final onAndroid = defaultTargetPlatform == TargetPlatform.android;
  final onPhone = onAndroid || defaultTargetPlatform == TargetPlatform.iOS;
  final onApple = defaultTargetPlatform == TargetPlatform.iOS ||
      defaultTargetPlatform == TargetPlatform.macOS;
  await AppDialog.adaptive<void>(
    context: context,
    title: 'Sync to my calendar',
    icon: Icons.event_repeat_rounded,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Rooms, timings, holidays and your exam rooms stay up to date by themselves.',
        ),
        const SizedBox(height: 16),
        // Google's phone app can't add a live calendar, only show one.
        if (onAndroid) ...[
          ChoiceCard(
            title: 'Send the link to a computer',
            detail: 'Google Calendar only adds live calendars from a computer. '
                'Open the link there once, and it shows on this phone too.',
            leading: const Icon(Icons.computer_rounded),
            strong: true,
            onTap: () => shareText(CalendarFeedService.googleCalendarUrl(token)),
          ),
          ChoiceCard(
            title: 'Add to this phone now',
            detail: 'Works straight away, but later changes will not show',
            leading: const Icon(Icons.event_available_outlined),
            onTap: () {
              Navigator.pop(context);
              exportTimetableToIcs(context, tt);
            },
          ),
        ] else ...[
          ChoiceCard(
            title: onApple ? 'Apple Calendar' : 'Apple Calendar or Outlook',
            detail: onPhone ? 'Tap, then Subscribe' : '',
            leading: const Icon(Icons.event_repeat_rounded),
            strong: onApple,
            onTap: () => open(CalendarFeedService.webcalUrl(token)),
          ),
          ChoiceCard(
            title: 'Google Calendar',
            detail: onPhone
                ? 'Needs a computer: send the link there and open it once'
                : 'Shows on your phone too. Google checks for changes every few hours',
            leading: const Icon(Icons.calendar_month_outlined),
            strong: !onApple,
            onTap: () => onPhone
                ? shareText(CalendarFeedService.googleCalendarUrl(token))
                : open(CalendarFeedService.googleCalendarUrl(token)),
          ),
        ],
        AppButton(
          label: 'Copy link',
          variant: AppButtonVariant.ghost,
          onTap: () => ToastService.copy(CalendarFeedService.httpsUrl(token), 'Link copied'),
        ),
        Text(
          'It shows this timetable as last saved. Anyone with the link can see it.',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
      ],
    ),
    actions: [
      StatefulBuilder(builder: (dialogContext, refresh) => AppButton(
        label: 'Turn off link',
        variant: AppButtonVariant.ghost,
        isLoading: turningOff,
        onTap: turningOff ? null : () async {
          refresh(() => turningOff = true);
          try {
            await onTurnOff();
            ToastService.showSuccess('Link turned off. Calendars using it stop updating.');
            if (dialogContext.mounted) AppDialog.closeIfOpen(dialogContext);
          } catch (e) {
            if (dialogContext.mounted) refresh(() => turningOff = false);
            SecureLogger.error('UI', 'Could not turn the link off', e);
            ToastService.showError(
              'Couldn\'t turn the link off. Check your connection and try again.',
            );
          }
        },
      )),
      AppButton(label: 'Done', onTap: () => Navigator.pop(context)),
    ],
  );
}

Future<void> exportTimetableToPng(
  BuildContext context,
  Timetable? tt,
  TimetableService timetableService,
) async {
  if (tt == null || tt.selectedSections.isEmpty) {
    ToastService.showWarning(
      'Add courses to your timetable before exporting.',
    );
    return;
  }

  final warnings = timetableService.getIncompleteSelectionWarnings(
    tt.selectedSections,
    tt.availableCourses,
  );
  if (warnings.isNotEmpty) {
    ToastService.showWarning(
      '${warnings.first}${warnings.length > 1 ? ', and ${warnings.length - 1} more' : ''}. The image shows what you have so far.',
    );
  }

  final slots = timetableService.generateTimetableSlots(tt.selectedSections, tt.availableCourses);
  final ExportOptions? exportOptions = await ExportOptionsDialog.show(
    context,
    example: slots.firstOrNull,
  );

  if (exportOptions == null) return; // User cancelled
  if (!context.mounted) return;

  try {
    GlobalKey tableExportKey = GlobalKey();

    final overlay = Overlay.of(context);
    late OverlayEntry overlayEntry;

    // The capture follows the option, not the app's current brightness, so a
    // user in light mode can still export the dark PNG (the default).
    final themeService = ThemeService();
    final exportTheme =
        exportOptions.darkBackground
            ? themeService.getDarkThemeData(themeService.currentTheme)
            : themeService.getLightThemeData(themeService.currentTheme);

    overlayEntry = OverlayEntry(
      builder:
          (context) => Positioned(
            left: -10000,
            top: -10000,
            child: Theme(
              data: exportTheme,
              child: Material(
                // Unbounded on both axes so the grid and the exam table size
                // to their content.
                child: UnconstrainedBox(
                  child: TimetableWidget(
                    timetableSlots: slots,
                    incompleteSelectionWarnings: timetableService
                        .getIncompleteSelectionWarnings(
                          tt.selectedSections,
                          tt.availableCourses,
                        ),
                    selectedSections: tt.selectedSections,
                    availableCourses: tt.availableCourses,
                    size: TimetableSize.extraLarge,
                    isForExport: true,
                    tableKey: tableExportKey,
                    exportOptions: exportOptions,
                  ),
                ),
              ),
            ),
          ),
    );

    overlay.insert(overlayEntry);

    final String filePath;
    try {
      // Wait for the offscreen widget to lay out and paint before capturing.
      await WidgetsBinding.instance.endOfFrame;
      await WidgetsBinding.instance.endOfFrame;
      filePath = await ExportService.exportToPNG(tableExportKey);
    } finally {
      // Always tear down the offscreen overlay — leaving it inserted on a
      // failed capture leaks a mounted timetable subtree.
      overlayEntry.remove();
    }

    if (!context.mounted) return;

    await showExportComplete(context, filePath);
  } catch (e) {
    SecureLogger.error('EXPORT', 'PNG export failed', e);
    if (context.mounted) ErrorDialog.show(context, 'Export failed: $e');
  }
}

Future<void> exportTimetableToFile(BuildContext context, Timetable? tt) async {
  if (tt == null || tt.selectedSections.isEmpty) {
    ToastService.showWarning(
      'Add courses to your timetable before exporting.',
    );
    return;
  }

  try {
    final filePath = await ExportService.exportToTTWithFilePicker(tt);
    if (!context.mounted) return;
    await showExportComplete(context, filePath);
  } catch (e) {
    if (context.mounted) ErrorDialog.show(context, 'Export failed: $e');
  }
}
