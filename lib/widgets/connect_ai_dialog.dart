import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:url_launcher/url_launcher.dart';

import '../constants/app_constants.dart';
import '../services/data/admin_service.dart';
import '../services/data/auth_service.dart';
import '../services/data/config_service.dart';
import '../services/data/profile_service.dart';
import '../services/ui/toast_service.dart';
import '../utils/design_constants.dart';
import 'common/app_button.dart';
import 'common/app_dialog.dart';

/// Reads and writes the student's "Use my saved timetables" switch.
typedef SavedAccess = ({
  Future<bool> Function() load,
  Future<bool> Function(bool on) save,
});

/// Home-page button that opens [ConnectAi.show]; nothing at all for accounts
/// the MCP server would turn away.
class ConnectAiButton extends StatelessWidget {
  const ConnectAiButton({super.key});

  @override
  Widget build(BuildContext context) => ListenableBuilder(
        // Admin status arrives after the page has been built.
        listenable: AdminService(),
        builder: (context, _) => ConnectAi.isFor(
          AuthService().bitsDocId,
          off: ConfigService().mcpOff,
          admin: AdminService().isAdmin,
        )
            ? TextButton.icon(
                onPressed: () => ConnectAi.show(context),
                icon: const Icon(Icons.smart_toy_outlined, size: 18),
                label: const Text('Connect AI'),
              )
            : const SizedBox.shrink(),
      );
}

/// Connects the student's own AI assistant to Tabulr's MCP server
/// (workers/tabulr-mcp). Link and command formats are each vendor's own.
abstract final class ConnectAi {
  static const _address = AppUrls.mcpServer;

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
    'connectorUrl': _address,
  });

  /// ChatGPT has no link that fills in the address, hence the steps.
  static final Uri chatGptUrl = Uri.https('chatgpt.com', '/plugins');

  static final Uri vsCodeUrl = Uri.parse(
    'vscode:mcp/install?${Uri.encodeComponent(jsonEncode({'name': 'tabulr', 'type': 'http', 'url': _address}))}',
  );

  static final Uri cursorUrl = Uri.parse(
    'cursor://anysphere.cursor-deeplink/mcp/install?name=tabulr'
    '&config=${Uri.encodeComponent(base64Encode(utf8.encode(jsonEncode({'url': _address}))))}',
  );

  static final String configJson = const JsonEncoder.withIndent('  ').convert({
    'mcpServers': {
      'tabulr': {'type': 'http', 'url': _address},
    },
  });

  /// Assistant, the command that adds Tabulr, and how to sign in after it.
  static const commands = [
    (
      'Claude Code',
      'claude mcp add --transport http --scope user tabulr $_address',
      'Then type /mcp in Claude Code and choose tabulr to sign in.',
    ),
    (
      'Codex',
      'codex mcp add tabulr --url $_address',
      'Then run: codex mcp login tabulr',
    ),
    (
      'Gemini CLI',
      'gemini mcp add --transport http --scope user tabulr $_address',
      'Then type /mcp auth tabulr in Gemini CLI to sign in.',
    ),
  ];

  /// What it's good for, in words to paste into the chat.
  static const examples = [
    'Use Tabulr to build my 2-1 timetable with Fridays free',
    'Use Tabulr to find last year\'s DBMS midsem with solutions',
    'Use Tabulr to see which of my electives usually run next semester',
  ];

  static Future<void> _open(Uri url) async {
    final web = url.isScheme('https');
    try {
      if (await launchUrl(
        url,
        mode: LaunchMode.externalApplication,
        // An app link in a new tab would leave an empty tab behind.
        webOnlyWindowName: web ? '_blank' : '_self',
      )) {
        return;
      }
    } catch (_) {}
    ToastService.showError(
      web ? 'Could not open ${url.host}' : 'Could not open the app. Paste the address into its MCP settings.',
    );
  }

  static Future<void> _copy(String text, String what) async {
    await Clipboard.setData(ClipboardData(text: text));
    ToastService.showSuccess('$what copied');
  }

  static final SavedAccess _savedAccess = (
    // Forced: another device may have switched it since.
    load: () async => (await ProfileService().load(force: true)).aiAccess,
    save: (on) => ProfileService().setAiAccess(on),
  );

  /// [open] and [access] are overridden in tests.
  static Future<void> show(
    BuildContext context, {
    Future<void> Function(Uri url) open = _open,
    SavedAccess? access,
  }) =>
      AppDialog.adaptive<void>(
        context: context,
        title: 'Connect your AI assistant',
        actions: _done(context),
        icon: Icons.smart_toy_outlined,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text(
              'Ask it to build a timetable, check for clashes or find past '
              'papers. You sign in with your BITS Google account. It can look '
              'things up but can\'t change anything in Tabulr.',
            ),
            const SizedBox(height: AppDesign.spacingSm),
            _choice('Claude', 'Opens Claude with Tabulr filled in', Icons.open_in_new, () => open(claudeUrl)),
            _choice('ChatGPT', 'Four steps on the web', Icons.chevron_right, () => _showChatGpt(context, open)),
            _choice('Other assistants', 'Claude Code, Codex, Gemini, Cursor, VS Code and more', Icons.chevron_right,
                () => _showOthers(context, open)),
            const Divider(),
            Text('Try asking', style: Theme.of(context).textTheme.titleSmall),
            for (final question in examples)
              Material(
                type: MaterialType.transparency,
                child: ListTile(
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: Text(question),
                  trailing: const Icon(Icons.copy, size: 18),
                  onTap: () => _copy(question, 'Question'),
                ),
              ),
            const Divider(),
            _SavedAccessSwitch(access ?? _savedAccess),
          ],
        ),
      );

  static Widget _choice(String title, String subtitle, IconData trailing, VoidCallback onTap) => Material(
        type: MaterialType.transparency,
        child: ListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(title),
          subtitle: Text(subtitle),
          trailing: Icon(trailing, size: 20),
          onTap: onTap,
        ),
      );

  static List<Widget> _done(BuildContext context) => [
        AppButton(
          label: 'Done',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.of(context).pop(),
        ),
      ];

  static Future<void> _showChatGpt(BuildContext context, Future<void> Function(Uri) open) {
    const steps = [
      'Copy the Tabulr address below.',
      'In ChatGPT, open Plugins, press the plus button and choose "Add custom MCP server".',
      'Name it Tabulr, paste the address as the Server URL and choose OAuth.',
      'Finish the setup, then sign in with your BITS Google account.',
    ];
    return AppDialog.adaptive<void>(
      context: context,
      title: 'Connect to ChatGPT',
      actions: _done(context),
      content: Column(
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
          const _CopyBox(text: _address, what: 'Address'),
          const SizedBox(height: AppDesign.spacingMd),
          AppButton(label: 'Open ChatGPT', icon: Icons.open_in_new, onTap: () => open(chatGptUrl)),
          const SizedBox(height: AppDesign.spacingMd),
          Text(
            'Use ChatGPT on the web. OpenAI lists this for Business, Enterprise '
            'and Edu plans, so you may not see the option on others.',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }

  static Future<void> _showOthers(BuildContext context, Future<void> Function(Uri) open) {
    final text = Theme.of(context).textTheme;
    Widget heading(String s) => Padding(
          padding: const EdgeInsets.only(top: AppDesign.spacingLg, bottom: AppDesign.spacingXs),
          child: Text(s, style: text.titleSmall),
        );
    return AppDialog.adaptive<void>(
      context: context,
      title: 'Connect another assistant',
      actions: _done(context),
      content: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text(
            'Any assistant that can add a remote MCP server works. Give it this '
            'address and sign in with your BITS Google account. If it asks, '
            'choose HTTP and OAuth, and leave the client ID and secret empty.',
          ),
          const SizedBox(height: AppDesign.spacingSm),
          const _CopyBox(text: _address, what: 'Address'),
          heading('Add it to an editor'),
          Wrap(
            spacing: AppDesign.spacingSm,
            runSpacing: AppDesign.spacingSm,
            children: [
              AppButton(
                label: 'VS Code',
                icon: Icons.open_in_new,
                variant: AppButtonVariant.secondary,
                onTap: () => open(vsCodeUrl),
              ),
              AppButton(
                label: 'Cursor',
                icon: Icons.open_in_new,
                variant: AppButtonVariant.secondary,
                onTap: () => open(cursorUrl),
              ),
            ],
          ),
          for (final (name, command, signIn) in commands) ...[
            heading(name),
            _CopyBox(text: command, what: 'Command'),
            const SizedBox(height: AppDesign.spacingXs),
            Text(signIn, style: text.bodySmall),
          ],
          heading('Config file (mcp.json)'),
          _CopyBox(text: configJson, what: 'Config'),
        ],
      ),
    );
  }
}

/// Off until the student turns it on: connecting an assistant is not consent
/// to show it their account.
class _SavedAccessSwitch extends StatefulWidget {
  const _SavedAccessSwitch(this.access);

  final SavedAccess access;

  @override
  State<_SavedAccessSwitch> createState() => _SavedAccessSwitchState();
}

class _SavedAccessSwitchState extends State<_SavedAccessSwitch> {
  /// Null until loaded, and while saving.
  bool? _on;

  @override
  void initState() {
    super.initState();
    widget.access.load().then((on) {
      if (mounted) setState(() => _on = on);
    });
  }

  Future<void> _set(bool on) async {
    setState(() => _on = null);
    final ok = await widget.access.save(on);
    if (!ok) ToastService.showError('Could not save that. Check your connection and try again.');
    if (mounted) setState(() => _on = ok ? on : !on);
  }

  @override
  Widget build(BuildContext context) => Material(
        type: MaterialType.transparency,
        child: SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Use my saved timetables'),
          subtitle: const Text(
            'Assistants you connect can read your saved timetables, branch and '
            'BITS ID. Never your grades or CGPA. Turning it off takes up to '
            'five minutes.',
          ),
          value: _on ?? false,
          onChanged: _on == null ? null : _set,
        ),
      );
}

/// Text to paste elsewhere: shown whole, selectable, with a copy button.
class _CopyBox extends StatelessWidget {
  const _CopyBox({required this.text, required this.what});

  final String text;
  final String what;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.only(left: AppDesign.spacingSm + 4),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: AppDesign.cardBorderRadius(context),
      ),
      child: Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: AppDesign.spacingSm),
              child: SelectableText(
                text,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Copy ${what.toLowerCase()}',
            icon: const Icon(Icons.copy, size: 18),
            onPressed: () => ConnectAi._copy(text, what),
          ),
        ],
      ),
    );
  }
}
