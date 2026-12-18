import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants/app_constants.dart';
import '../services/ui/toast_service.dart';
import '../utils/design_constants.dart';
import 'common/app_button.dart';
import 'common/tabulr_surface.dart';

/// Connects the student's own Claude or ChatGPT to Tabulr's MCP server.
class ConnectAiCard extends StatelessWidget {
  const ConnectAiCard({super.key, this.openUrl});

  /// Overridden in tests.
  final Future<void> Function(Uri url)? openUrl;

  /// The server signs in these campuses' accounts only (userFromEmail in
  /// workers/tabulr-mcp): Dubai has no timetable in Tabulr.
  /// An admin's switch ([off]) hides it from everyone but admins, who may also
  /// connect with any Google account.
  static bool isFor(String? bitsDocId, {bool off = false, bool admin = false}) =>
      admin ||
      (!off && bitsDocId != null && RegExp(r'[HPG]$').hasMatch(bitsDocId));

  /// Opens Claude's "add custom connector" window with the name and address
  /// filled in; the student still confirms there.
  static final Uri claudeUrl = Uri.https('claude.ai', '/customize/connectors', {
    'modal': 'add-custom-connector',
    'connectorName': 'Tabulr',
    'connectorUrl': AppUrls.mcpServer,
  });

  /// ChatGPT has no link that fills in the address, hence the steps.
  static final Uri chatGptUrl = Uri.https('chatgpt.com', '/plugins');

  Future<void> _open(Uri url) async {
    try {
      if (openUrl != null) return await openUrl!(url);
      if (await launchUrl(url, mode: LaunchMode.externalApplication)) return;
    } catch (_) {}
    ToastService.showError('Could not open ${url.host}');
  }

  static Future<void> _copyAddress() async {
    await Clipboard.setData(const ClipboardData(text: AppUrls.mcpServer));
    ToastService.showSuccess('Address copied');
  }

  Future<void> _showChatGptSteps(BuildContext context) => showDialog<void>(
        context: context,
        builder: (context) {
          const steps = [
            'Copy the Tabulr address below.',
            'In ChatGPT, open Plugins, press the plus button and choose "Add custom MCP server".',
            'Name it Tabulr, paste the address as the Server URL and choose OAuth.',
            'Finish the setup, then sign in with your BITS Google account.',
          ];
          return AlertDialog(
            title: const Text('Connect to ChatGPT'),
            scrollable: true,
            content: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (i, step) in steps.indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: AppDesign.spacingSm),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          SizedBox(width: 24, child: Text('${i + 1}.')),
                          Expanded(child: Text(step)),
                        ],
                      ),
                    ),
                  const SizedBox(height: AppDesign.spacingXs),
                  Text(
                    'Use ChatGPT on the web. OpenAI lists this for Business, '
                    'Enterprise and Edu plans, so you may not see the option '
                    'on others.',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: AppDesign.spacingMd),
                  const SelectableText(AppUrls.mcpServer),
                  const SizedBox(height: AppDesign.spacingMd),
                  Wrap(
                    spacing: AppDesign.spacingSm,
                    runSpacing: AppDesign.spacingSm,
                    children: [
                      const AppButton(
                        label: 'Copy address',
                        icon: Icons.copy,
                        onTap: _copyAddress,
                      ),
                      AppButton(
                        label: 'Open ChatGPT',
                        icon: Icons.open_in_new,
                        variant: AppButtonVariant.secondary,
                        onTap: () => _open(chatGptUrl),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Done'),
              ),
            ],
          );
        },
      );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return TabulrSurface(
      level: TabulrSurfaceLevel.panel,
      padding: const EdgeInsets.all(AppDesign.spacingLg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Use Tabulr with your AI assistant', style: theme.textTheme.titleMedium),
          const SizedBox(height: AppDesign.spacingXs),
          Text(
            'Ask Claude or ChatGPT to build a timetable, check for clashes or '
            'find past papers. You sign in with your BITS Google account. It '
            'can look things up but can\'t change anything in Tabulr.',
            style: theme.textTheme.bodyMedium,
          ),
          const SizedBox(height: AppDesign.spacingMd),
          Wrap(
            spacing: AppDesign.spacingSm,
            runSpacing: AppDesign.spacingSm,
            children: [
              AppButton(
                label: 'Connect to Claude',
                icon: Icons.open_in_new,
                onTap: () => _open(claudeUrl),
              ),
              AppButton(
                label: 'Connect to ChatGPT',
                icon: Icons.list_alt,
                variant: AppButtonVariant.secondary,
                onTap: () => _showChatGptSteps(context),
              ),
              const AppButton(
                label: 'Copy address',
                icon: Icons.copy,
                variant: AppButtonVariant.ghost,
                onTap: _copyAddress,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
