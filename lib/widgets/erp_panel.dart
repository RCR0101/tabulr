import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';
import '../constants/app_constants.dart';
import '../services/core/erp_availability.dart';
import '../utils/design_constants.dart';
import '../utils/web_utils.dart' as web_utils;
import 'common/app_button.dart';
import 'common/app_dialog.dart';

/// Describes whether the current desktop browser can run a `tabulr-erp-reader`
/// extension package, which download archive matches it, and which internal
/// extensions URL to copy.
typedef ErpBrowserInfo =
    ({
      bool supported,
      bool isFirefox,
      String name,
      String extensionsUrl,
      String downloadUrl,
    });

ErpBrowserInfo detectErpBrowser(String? userAgent) {
  final ua = userAgent ?? '';
  if (RegExp('Android|iPhone|iPad|Mobile', caseSensitive: false).hasMatch(ua)) {
    return (
      supported: false,
      isFirefox: false,
      name: 'Mobile browsers',
      extensionsUrl: '',
      downloadUrl: '',
    );
  }
  if (ua.contains('Edg/')) {
    return (
      supported: true,
      isFirefox: false,
      name: 'Edge',
      extensionsUrl: 'edge://extensions',
      downloadUrl: AppUrls.erpReaderDownload,
    );
  }
  if (ua.contains('OPR/') || ua.contains('Opera')) {
    return (
      supported: true,
      isFirefox: false,
      name: 'Opera',
      extensionsUrl: 'opera://extensions',
      downloadUrl: AppUrls.erpReaderDownload,
    );
  }
  if (ua.contains('Vivaldi')) {
    return (
      supported: true,
      isFirefox: false,
      name: 'Vivaldi',
      extensionsUrl: 'vivaldi://extensions',
      downloadUrl: AppUrls.erpReaderDownload,
    );
  }
  if (ua.contains('Firefox/') && !ua.contains('FxiOS')) {
    return (
      supported: true,
      isFirefox: true,
      name: 'Firefox',
      extensionsUrl: 'about:debugging#/runtime/this-firefox',
      downloadUrl: AppUrls.erpReaderFirefoxDownload,
    );
  }
  final isSafari =
      ua.contains('Safari/') &&
      !ua.contains('Chrome/') &&
      !ua.contains('Chromium/') &&
      !ua.contains('FxiOS') &&
      !ua.contains('Android');
  if (isSafari || ua.contains('FxiOS')) {
    return (
      supported: false,
      isFirefox: false,
      name: ua.contains('FxiOS') ? 'Firefox on iOS' : 'Safari',
      extensionsUrl: 'chrome://extensions',
      downloadUrl: AppUrls.erpReaderDownload,
    );
  }
  // Chrome, Brave, Arc, Chromium, etc. all accept chrome://extensions.
  return (
    supported: true,
    isFirefox: false,
    name: 'your browser',
    extensionsUrl: 'chrome://extensions',
    downloadUrl: AppUrls.erpReaderDownload,
  );
}

TextStyle _readableNote(BuildContext context, {Color? color}) {
  final theme = Theme.of(context);
  return (theme.textTheme.bodyMedium ?? const TextStyle()).copyWith(
    fontSize: 13,
    height: 1.45,
    letterSpacing: 0,
    color: color ?? theme.colorScheme.onSurfaceVariant,
  );
}

/// True opens a new sign-in tab. False uses the updater’s existing ERP tab.
/// Dismissing the dialog cancels pairing.
Future<bool?> showErpSetup(
  BuildContext context, {
  required String campus,
  required String semester,
  required int courses,
}) {
  final nav = Navigator.of(context);
  final noteStyle = _readableNote(context);
  return AppDialog.adaptive<bool>(
    context: context,
    title: 'Connect reader',
    subtitle: '$campus · $semester',
    icon: Icons.link_rounded,
    content: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          'Connecting publishes section status, optional seat counts and observation times '
          'for $courses ${courses == 1 ? 'course' : 'courses'} to campus students for up to one hour.',
          style: Theme.of(context).textTheme.bodyMedium?.copyWith(height: 1.45, letterSpacing: 0),
        ),
        const SizedBox(height: 10),
        Text(
          'Your account is recorded in the private audit log. Only proceed if authorised to share this data. '
          'The Tabulr ERP reader extension receives only course codes, campus and semester. It checks every 15 minutes.',
          style: noteStyle,
        ),
        const SizedBox(height: 14),
        const _StepList([
          'Sign in to ERP and open Browse Course Catalog in a separate tab.',
          'At the subject list, click Tabulr ERP reader in your browser’s Extensions menu.',
        ]),
      ],
    ),
    actions: [
      AppButton(
        label: 'Cancel',
        variant: AppButtonVariant.ghost,
        onTap: () => nav.pop(),
      ),
      AppButton(
        label: 'Use open tab',
        variant: AppButtonVariant.secondary,
        onTap: () => nav.pop(false),
      ),
      AppButton(
        label: 'Open ERP',
        icon: Icons.open_in_new,
        onTap: () => nav.pop(true),
      ),
    ],
  );
}

class ErpPanel extends StatelessWidget {
  const ErpPanel({
    super.key,
    required this.data,
    required this.toggle,
    this.userAgent,
    this.onDownload,
    this.onCopyExtensionsUrl,
  });

  final ErpAvailability data;
  final VoidCallback toggle;
  final String? userAgent;
  final VoidCallback? onDownload;
  final ValueChanged<String>? onCopyExtensionsUrl;

  void _defaultDownload(String url) {
    launchUrl(Uri.parse(url), mode: LaunchMode.externalApplication);
  }

  void _defaultCopy(String url) {
    Clipboard.setData(ClipboardData(text: url));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final browser = detectErpBrowser(userAgent ?? web_utils.userAgent);
    final checking = data.state == 'checking';
    final connected = data.state == 'connected';
    final missing = data.state == 'missing';
    final unsupported = !browser.supported && !data.active;
    if (unsupported) {
      return const Text(
        'Use Record status on this browser. Automatic publishing requires a supported desktop browser.',
      );
    }
    final off = data.state == 'off';
    final warning =
        missing ||
        data.state == 'busy' ||
        data.state == 'invalid' ||
        data.state == 'ended';

    final byCourse = <String, List<MapEntry<String, String>>>{};
    for (final entry in data.sections.entries) {
      final split = entry.key.lastIndexOf(' ');
      if (split < 1) continue;
      final course = entry.key.substring(0, split);
      (byCourse[course] ??= []).add(
        MapEntry(entry.key.substring(split + 1), entry.value),
      );
    }

    final (Color accent, IconData icon) = switch (data.state) {
      'connected' => (
        AppDesign.success(context),
        Icons.check_circle_outline_rounded,
      ),
      'waiting' || 'wrongTab' => (scheme.primary, Icons.schedule_rounded),
      'checking' => (scheme.primary, Icons.sync_rounded),
      'missing' => (AppDesign.warning(context), Icons.extension_off_outlined),
      'busy' ||
      'invalid' ||
      'ended' => (AppDesign.warning(context), Icons.info_outline_rounded),
      _ => (scheme.onSurfaceVariant, Icons.extension_outlined),
    };

    final (String button, IconData buttonIcon) = switch (data.state) {
      'missing' => ('Check again', Icons.refresh_rounded),
      'ended' => ('Reconnect reader', Icons.link_rounded),
      'waiting' || 'wrongTab' => ('Cancel setup', Icons.close_rounded),
      _ =>
        data.active
            ? ('Disconnect', Icons.link_off_rounded)
            : ('Connect reader', Icons.link_rounded),
    };

    final heading = switch (data.state) {
      'missing' => 'ERP reader extension not found',
      'busy' => 'Connected in another tab',
      'invalid' => 'Check your timetable',
      'ended' => 'ERP disconnected',
      'wrongTab' => 'Open the subject list',
      'waiting' => 'Waiting for the extension',
      'checking' => 'Checking ${data.current ?? 'sections'}…',
      'connected' => 'ERP connected',
      _ => 'Live seat check',
    };

    final note = switch (data.state) {
      'missing' =>
        browser.isFirefox
            ? 'Optional Firefox add-on (no unzip needed). Until signed on Mozilla Add-ons, Firefox removes temporary add-ons on quit.'
            : 'Optional extension for Chrome, Edge, Brave, Arc, Vivaldi & Opera. You can also record status manually.',
      'busy' => 'Disconnect from your other publishing tab first.',
      'invalid' => 'Choose up to 40 current course codes.',
      'ended' =>
        'Check your ERP sign-in, then reconnect from the Browse Course Catalog subject list.',
      'connected' => 'Keep the catalog tab open. Use another tab to register.',
      'off' =>
        'Uses the Tabulr reader to publish section status to campus students.',
      _ => null,
    };

    final steps = switch (data.state) {
      'missing' when browser.isFirefox => [
        'Download tabulr-erp-reader-firefox.zip.',
        'Paste ${browser.extensionsUrl} into a new tab.',
        'Click Load Temporary Add-on… and select the .zip file.',
      ],
      'missing' => [
        'Download and unzip the reader.',
        'Paste ${browser.extensionsUrl} into a new tab.',
        'Enable Developer mode → Load unpacked → pick tabulr-erp-reader.',
      ],
      'waiting' || 'wrongTab' => const [
        'In ERP, go to NavBar → Navigator → Self Service.',
        'Open Class Search / Browse Catalog → Browse Course Catalog.',
        'Select Birla Institute of Tech & Sci. At the subject list, click Extensions → Tabulr ERP reader within 10 minutes.',
      ],
      _ => const <String>[],
    };

    final noteStyle = _readableNote(context);
    final bg =
        off
            ? scheme.onSurface.withValues(alpha: 0.04)
            : accent.withValues(alpha: 0.09);
    final borderColor =
        off
            ? scheme.outlineVariant.withValues(alpha: 0.55)
            : accent.withValues(alpha: warning ? 0.32 : 0.28);

    String time(DateTime date) => TimeOfDay.fromDateTime(date).format(context);

    return Material(
      color: bg,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: AppDesign.innerBorderRadius(context),
        side: BorderSide(color: borderColor),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(icon, size: 18, color: accent),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    heading,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      height: 1.3,
                      letterSpacing: 0,
                      color: scheme.onSurface,
                    ),
                  ),
                ),
                if (off) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.onSurface.withValues(alpha: 0.07),
                      borderRadius: AppDesign.pillBorderRadius,
                    ),
                    child: Text(
                      'Optional',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 11,
                        letterSpacing: 0,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (checking && data.total > 0) ...[
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: data.processed / data.total,
                minHeight: 6,
                borderRadius: AppDesign.pillBorderRadius,
                color: accent,
                backgroundColor: scheme.onSurface.withValues(alpha: 0.12),
              ),
              const SizedBox(height: 6),
              Text(
                '${data.processed} of ${data.total} checked',
                style: AppDesign.tabular(noteStyle),
              ),
            ],
            if (note != null) ...[
              const SizedBox(height: 6),
              Text(note, style: noteStyle),
            ],
            if (steps.isNotEmpty) ...[
              const SizedBox(height: 10),
              _StepList(
                steps,
                actions:
                    missing
                        ? [
                          FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 38),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 8,
                              ),
                            ),
                            icon: const Icon(Icons.download_rounded, size: 18),
                            onPressed:
                                onDownload ??
                                () => _defaultDownload(browser.downloadUrl),
                            label: Text(
                              browser.isFirefox
                                  ? 'Download Firefox add-on (.zip)'
                                  : 'Download extension (.zip)',
                            ),
                          ),

                          _CopyExtensionsButton(
                            url: browser.extensionsUrl,
                            onCopy: onCopyExtensionsUrl ?? _defaultCopy,
                          ),
                        ]
                        : const [],
              ),
            ],
            if (missing && Uri.base.host == 'localhost') ...[
              const SizedBox(height: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: scheme.onSurface.withValues(alpha: 0.06),
                  borderRadius: AppDesign.borderRadiusSm,
                ),
                child: Text(
                  browser.isFirefox
                      ? 'Local dev: node tool/build_local_erp_reader.mjs --firefox → load build/erp-reader-firefox-local/manifest.json (localhost:8080).'
                      : 'Local dev: node tool/build_local_erp_reader.mjs → load build/erp-reader-local (localhost:8080).',
                  style: noteStyle.copyWith(
                    fontSize: 12,
                    color: scheme.onSurface,
                    fontFamily: 'monospace',
                    height: 1.4,
                  ),
                ),
              ),
            ],
            if (connected && (data.checked != null || data.next != null)) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.schedule_rounded,
                    size: 14,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      [
                        if (data.checked case final stamp?)
                          'Checked ${time(stamp)}',
                        if (data.next case final next?) 'Next ${time(next)}',
                      ].join(' · '),
                      style: AppDesign.tabular(
                        noteStyle.copyWith(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
            if (data.skipped.isNotEmpty) ...[
              const SizedBox(height: 8),
              Text(
                'Unverified · ${data.skipped.join(', ')}',
                style: noteStyle.copyWith(
                  fontSize: 12,
                  color: AppDesign.warning(context),
                  fontWeight: FontWeight.w500,
                ),
              ),
            ],
            const SizedBox(height: 10),
            OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                minimumSize: const Size(0, 38),
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                side: BorderSide(
                  color:
                      off
                          ? scheme.outline.withValues(alpha: 0.45)
                          : accent.withValues(alpha: 0.45),
                ),
                foregroundColor: scheme.onSurface,
              ),
              icon: Icon(buttonIcon, size: 18),
              onPressed: toggle,
              label: Text(button),
            ),
            if (data.sections.isNotEmpty) ...[
              const SizedBox(height: 4),
              Theme(
                data: theme.copyWith(dividerColor: Colors.transparent),
                child: ExpansionTile(
                  tilePadding: const EdgeInsets.symmetric(horizontal: 10),
                  childrenPadding: const EdgeInsets.only(top: 4),
                  dense: true,
                  title: Text(
                    'Sections (${data.sections.length})',
                    style: theme.textTheme.labelLarge?.copyWith(
                      letterSpacing: 0,
                    ),
                  ),
                  children: [
                    for (final course in byCourse.entries) ...[
                      Align(
                        alignment: Alignment.centerLeft,
                        child: Padding(
                          padding: const EdgeInsets.only(top: 8, bottom: 4),
                          child: Text(
                            course.key,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              letterSpacing: 0,
                            ),
                          ),
                        ),
                      ),
                      for (final row in course.value)
                        _SectionStatusRow(section: row.key, status: row.value),
                    ],
                    const SizedBox(height: 8),
                    Text(
                      'For exact seat counts, open Class Details in another ERP tab and click the extension there.',
                      style: noteStyle.copyWith(fontSize: 12),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CopyExtensionsButton extends StatefulWidget {
  const _CopyExtensionsButton({required this.url, required this.onCopy});
  final String url;
  final ValueChanged<String> onCopy;

  @override
  State<_CopyExtensionsButton> createState() => _CopyExtensionsButtonState();
}

class _CopyExtensionsButtonState extends State<_CopyExtensionsButton> {
  bool _copied = false;
  Timer? _reset;

  @override
  void dispose() {
    _reset?.cancel();
    super.dispose();
  }

  void _handleCopy() {
    widget.onCopy(widget.url);
    if (!mounted) return;
    _reset?.cancel();
    setState(() => _copied = true);
    _reset = Timer(const Duration(seconds: 2), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return TextButton.icon(
      style: TextButton.styleFrom(
        minimumSize: const Size(0, 36),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        foregroundColor: _copied ? AppDesign.success(context) : scheme.primary,
      ),
      onPressed: _handleCopy,
      icon: Icon(_copied ? Icons.check_rounded : Icons.copy_rounded, size: 16),
      label: Text(
        _copied ? 'Copied ${widget.url}' : 'Copy ${widget.url}',
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

class _StepList extends StatelessWidget {
  const _StepList(this.steps, {this.actions = const []});
  final List<Widget> actions;
  final List<String> steps;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = _readableNote(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < steps.length; i++) ...[
          if (i > 0) const SizedBox(height: 7),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 18,
                height: 18,
                margin: const EdgeInsets.only(top: 1),
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.onSurface.withValues(alpha: 0.09),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  '${i + 1}',
                  style: AppDesign.tabular(
                    TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: scheme.onSurface,
                      height: 1,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(child: Text(steps[i], style: style)),
            ],
          ),
          if (i < actions.length) actions[i],
        ],
      ],
    );
  }
}

class _SectionStatusRow extends StatelessWidget {
  const _SectionStatusRow({required this.section, required this.status});
  final String section;
  final String status;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final dotColor =
        status.startsWith('Open')
            ? AppDesign.success(context)
            : status.startsWith('Closed')
            ? scheme.error
            : AppDesign.warning(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 44,
            child: Text(
              section,
              style: AppDesign.tabular(
                theme.textTheme.labelLarge?.copyWith(
                      fontSize: 13,
                      letterSpacing: 0,
                      color: scheme.onSurface,
                    ) ??
                    const TextStyle(),
              ),
            ),
          ),
          Container(
            width: 7,
            height: 7,
            margin: const EdgeInsets.only(top: 6, right: 7),
            decoration: BoxDecoration(color: dotColor, shape: BoxShape.circle),
          ),
          Expanded(
            child: Text(
              status,
              style: AppDesign.tabular(
                _readableNote(context, color: scheme.onSurface),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
