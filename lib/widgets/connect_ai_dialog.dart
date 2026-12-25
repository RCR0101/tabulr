import 'dart:convert';

import 'package:flutter/material.dart';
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

  /// The server only signs in campuses with a timetable in Tabulr
  /// (userFromEmail in workers/tabulr-mcp). [off] hides it from everyone but
  /// admins.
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

  static const claudeCodeCommand =
      'claude mcp add --transport http --scope user tabulr $_address';

  /// Assistant, the command that adds Tabulr, and how to sign in after it.
  static const commands = [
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

  static const _claudeColor = Color(0xFFD97757);
  static const _geminiColor = Color(0xFF4285F4);
  static const geminiCliCommand =
      'gemini mcp add --transport http --scope user tabulr $_address';

  static Widget _claudeMark(BuildContext context, {double size = 20}) =>
      Image.asset('images/mark_claude.png', width: size, height: size, color: _claudeColor);

  /// OpenAI's mark is black on light and white on dark.
  static Widget _openAiMark(BuildContext context, {double size = 20}) =>
      Image.asset('images/mark_openai.png',
          width: size, height: size, color: Theme.of(context).colorScheme.onSurface);

  /// Clean geometric Gemini mark drawn natively (no extra image asset needed).
  static Widget _geminiMark({double size = 20}) => SizedBox.square(
        dimension: size,
        child: CustomPaint(painter: _GeminiMarkPainter()),
      );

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

  static Future<void> _copy(String text, String what) =>
      ToastService.copy(text, '$what copied');

  static final SavedAccess _savedAccess = (
    // Forced: another device may have switched it since.
    load: () async => (await ProfileService().loadOrThrow(force: true)).aiAccess,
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
        maxWidth: 680,
        content: LayoutBuilder(
            builder: (context, constraints) {
              final wide = constraints.maxWidth >= 500;
              final scheme = Theme.of(context).colorScheme;
              final claude = _choice(
                context,
                'Claude',
                wide ? 'Web, desktop & Claude Code' : 'Web, desktop & Claude Code CLI',
                _claudeMark(context, size: 22),
                Icons.chevron_right_rounded,
                () => _showClaude(context, open),
                accent: _claudeColor,
                vertical: wide,
              );
              final chatGpt = _choice(
                context,
                'ChatGPT',
                wide ? '4-step web setup' : 'Four steps on the web',
                _openAiMark(context, size: 22),
                Icons.chevron_right_rounded,
                () => _showChatGpt(context, open),
                accent: scheme.onSurface,
                vertical: wide,
              );
              final gemini = _choice(
                context,
                'Gemini CLI',
                wide ? 'One terminal command' : 'One command in your terminal',
                _geminiMark(size: 22),
                Icons.chevron_right_rounded,
                () => _showGemini(context),
                accent: _geminiColor,
                vertical: wide,
              );
              final others = _choice(
                context,
                'Other assistants',
                'Codex, Cursor, VS Code & mcp.json',
                Icon(Icons.terminal_rounded, size: 20, color: scheme.primary),
                Icons.chevron_right_rounded,
                () => _showOthers(context, open),
              );
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  _scopeStrip(context),
                  const SizedBox(height: 14),
                  if (wide) ...[
                    IntrinsicHeight(
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Expanded(child: claude),
                          const SizedBox(width: 10),
                          Expanded(child: chatGpt),
                          const SizedBox(width: 10),
                          Expanded(child: gemini),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    others,
                  ] else ...[
                    claude,
                    const SizedBox(height: 8),
                    chatGpt,
                    const SizedBox(height: 8),
                    gemini,
                    const SizedBox(height: 8),
                    others,
                  ],
                  const SizedBox(height: 14),
                  Text(
                    'Try asking',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                          color: scheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final question in examples)
                        ActionChip(
                          avatar: Icon(
                            Icons.copy_rounded,
                            size: 14,
                            color: scheme.primary,
                          ),
                          label: Text(
                            question,
                            style: Theme.of(context).textTheme.bodySmall,
                            overflow: TextOverflow.ellipsis,
                          ),
                          onPressed: () => _copy(question, 'Question'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  _SavedAccessSwitch(access ?? _savedAccess),
                  Text(
                    'Daily limit: 200 lookups / 30 builds · resets 05:30 IST. '
                    'Disconnect anytime in your assistant settings.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                  ),
                ],
              );
            },
          ),
      );

  static Widget _scopeStrip(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    Widget pill(IconData icon, String label, Color color) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.1),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 12, color: color),
              const SizedBox(width: 4),
              Text(
                label,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      color: color,
                      fontWeight: FontWeight.w600,
                    ),
              ),
            ],
          ),
        );
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      children: [
        pill(Icons.check_rounded, 'Read-only', scheme.primary),
        pill(Icons.check_rounded, 'Timetables', AppDesign.success(context)),
        pill(Icons.check_rounded, 'Past papers', AppDesign.success(context)),
        pill(Icons.block_rounded, 'No grades', scheme.error),
      ],
    );
  }

  static Widget _choice(
    BuildContext context,
    String title,
    String subtitle,
    Widget mark,
    IconData trailing,
    VoidCallback onTap, {
    Color? accent,
    bool vertical = false,
  }) {
    final scheme = Theme.of(context).colorScheme;
    final tint = accent ?? scheme.primary;
    final iconBox = Container(
      width: 34,
      height: 34,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: tint.withValues(alpha: 0.12),
        borderRadius: AppDesign.innerBorderRadius(context),
      ),
      child: mark,
    );
    return Material(
      color: scheme.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: AppDesign.cardBorderRadius(context),
        side: BorderSide(color: scheme.outline.withValues(alpha: 0.18)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: EdgeInsets.symmetric(
            horizontal: 12,
            vertical: vertical ? 12 : 9,
          ),
          child: vertical
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        iconBox,
                        const Spacer(),
                        Icon(trailing, size: 16, color: scheme.onSurfaceVariant),
                      ],
                    ),
                    const SizedBox(height: 10),
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                    const SizedBox(height: 1),
                    Text(
                      subtitle,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                    ),
                  ],
                )
              : Row(
                  children: [
                    iconBox,
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            title,
                            style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                          ),
                          Text(
                            subtitle,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                ),
                          ),
                        ],
                      ),
                    ),
                    Icon(trailing, size: 18, color: scheme.onSurfaceVariant),
                  ],
                ),
        ),
      ),
    );
  }

  static List<Widget> _done(BuildContext context) => [
        AppButton(
          label: 'Done',
          variant: AppButtonVariant.ghost,
          onTap: () => Navigator.of(context).pop(),
        ),
      ];

  static Future<void> _showGemini(BuildContext context) =>
      AppDialog.adaptive<void>(
        context: context,
        title: 'Connect Gemini CLI',
        actions: _done(context),
        maxWidth: 560,
        content: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                _geminiMark(size: 28),
                const SizedBox(width: AppDesign.spacingSm + 4),
                const Expanded(child: Text('Run this in your terminal:')),
              ],
            ),
            const SizedBox(height: AppDesign.spacingSm + 4),
            const _CopyBox(text: geminiCliCommand, what: 'Command', monospace: true),
            const SizedBox(height: AppDesign.spacingMd),
            const Text(
              'Then type /mcp auth tabulr in Gemini CLI and sign in with '
              'your BITS Google account.',
            ),
          ],
        ),
      );

  static Future<void> _showClaude(
    BuildContext context,
    Future<void> Function(Uri) open,
  ) {
    final text = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    Widget card({required Widget child}) => Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: AppDesign.cardBorderRadius(context),
            border: Border.all(color: scheme.outline.withValues(alpha: 0.2)),
          ),
          child: child,
        );
    final webCard = card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              _claudeMark(context, size: 22),
              const SizedBox(width: 8),
              Text(
                'Web & desktop',
                style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Opens Claude with Tabulr pre-filled as a custom connector. Confirm once and sign in with your BITS Google account.',
            style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 12),
          AppButton(
            label: 'Open Claude',
            icon: Icons.open_in_new_rounded,
            onTap: () => open(claudeUrl),
          ),
        ],
      ),
    );
    final codeCard = card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Icon(Icons.terminal_rounded, size: 20, color: _claudeColor),
              const SizedBox(width: 8),
              Text(
                'Claude Code',
                style: text.titleSmall?.copyWith(fontWeight: FontWeight.w700),
              ),
            ],
          ),
          const SizedBox(height: 8),
          const _CopyBox(text: claudeCodeCommand, what: 'Command', monospace: true),
          const SizedBox(height: 8),
          Text(
            'Then type /mcp in Claude Code, pick tabulr and sign in.',
            style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
    return AppDialog.adaptive<void>(
      context: context,
      title: 'Connect Claude',
      actions: _done(context),
      maxWidth: 720,
      content: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 520;
          if (wide) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: webCard),
                const SizedBox(width: 12),
                Expanded(flex: 6, child: codeCard),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              webCard,
              const SizedBox(height: 12),
              codeCard,
            ],
          );
        },
      ),
    );
  }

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
      icon: Icons.chat_bubble_outline_rounded,
      maxWidth: 520,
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
    final scheme = Theme.of(context).colorScheme;

    Widget sectionLabel(String label, IconData icon) => Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(
            children: [
              Icon(icon, size: 14, color: scheme.primary),
              const SizedBox(width: 6),
              Text(
                label.toUpperCase(),
                style: text.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0.6,
                ),
              ),
            ],
          ),
        );

    Widget panel(Widget child) => Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: AppDesign.cardBorderRadius(context),
            border: Border.all(color: scheme.outline.withValues(alpha: 0.2)),
          ),
          child: child,
        );

    final editorsAndConfig = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              sectionLabel('One-click editors', Icons.code_rounded),
              Row(
                children: [
                  Expanded(
                    child: AppButton(
                      label: 'VS Code',
                      icon: Icons.open_in_new,
                      variant: AppButtonVariant.secondary,
                      onTap: () => open(vsCodeUrl),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: AppButton(
                      label: 'Cursor',
                      icon: Icons.open_in_new,
                      variant: AppButtonVariant.secondary,
                      onTap: () => open(cursorUrl),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        panel(
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              sectionLabel('Config file (mcp.json)', Icons.data_object_rounded),
              _CopyBox(text: configJson, what: 'Config', monospace: true),
            ],
          ),
        ),
      ],
    );

    final cliCommands = panel(
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          sectionLabel('CLI commands', Icons.terminal_rounded),
          for (final (i, (name, command, signIn)) in commands.indexed) ...[
            if (i > 0) const SizedBox(height: 10),
            Row(
              children: [
                if (name == 'Codex') ...[
                  _openAiMark(context, size: 14),
                  const SizedBox(width: 6),
                ] else if (name == 'Gemini CLI') ...[
                  _geminiMark(size: 14),
                  const SizedBox(width: 6),
                ],
                Text(
                  name,
                  style: text.labelMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    signIn,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.right,
                    style: text.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            _CopyBox(text: command, what: 'Command', monospace: true, compact: true),
          ],
        ],
      ),
    );

    return AppDialog.adaptive<void>(
      context: context,
      title: 'Connect another assistant',
      icon: Icons.terminal_rounded,
      maxWidth: 780,
      actions: _done(context),
      content: LayoutBuilder(
        builder: (context, constraints) {
          final wide = constraints.maxWidth >= 560;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              if (wide)
                Row(
                  children: [
                    Expanded(
                      flex: 4,
                      child: Text(
                        'Remote MCP · HTTP & OAuth.\n'
                        'Leave client ID and secret empty, then sign in with your BITS Google account.',
                        style: text.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    const Expanded(
                      flex: 5,
                      child: _CopyBox(text: _address, what: 'Address', monospace: true),
                    ),
                  ],
                )
              else ...[
                Text(
                  'Remote MCP · HTTP & OAuth. Leave client ID and secret empty, '
                  'then sign in with your BITS Google account.',
                  style: text.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
                ),
                const SizedBox(height: 8),
                const _CopyBox(text: _address, what: 'Address', monospace: true),
              ],
              const SizedBox(height: 14),
              if (wide)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 5, child: editorsAndConfig),
                    const SizedBox(width: 12),
                    Expanded(flex: 6, child: cliCommands),
                  ],
                )
              else ...[
                editorsAndConfig,
                const SizedBox(height: 12),
                cliCommands,
              ],
            ],
          );
        },
      ),
    );
  }
}

/// Minimal geometric four-point star mark for Gemini CLI.
class _GeminiMarkPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final cx = w / 2;
    final cy = h / 2;
    final path = Path()
      ..moveTo(cx, 0)
      ..quadraticBezierTo(cx, cy, w, cy)
      ..quadraticBezierTo(cx, cy, cx, h)
      ..quadraticBezierTo(cx, cy, 0, cy)
      ..quadraticBezierTo(cx, cy, cx, 0)
      ..close();
    final paint = Paint()
      ..shader = const LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [Color(0xFF4285F4), Color(0xFF9B72CB)],
      ).createShader(Offset.zero & size);
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _failed = false);
    try {
      final on = await widget.access.load();
      if (mounted) setState(() => _on = on);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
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
        child: _failed ? ListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Use my saved timetables'),
          subtitle: const Text("Couldn't check whether this is on."),
          trailing: TextButton(onPressed: _load, child: const Text('Try again')),
        ) : SwitchListTile(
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
  const _CopyBox({
    required this.text,
    required this.what,
    this.monospace = false,
    this.compact = false,
  });

  final String text;
  final String what;
  final bool monospace;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.only(left: 10),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest,
        borderRadius: AppDesign.innerBorderRadius(context),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.2),
        ),
      ),
      child: Row(
        crossAxisAlignment:
            text.contains('\n') ? CrossAxisAlignment.start : CrossAxisAlignment.center,
        children: [
          Expanded(
            child: Padding(
              padding: EdgeInsets.symmetric(vertical: compact ? 6 : 8),
              child: SelectableText(
                text,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface,
                  fontFamily: monospace ? 'monospace' : null,
                  fontSize: monospace ? (compact ? 12 : 12.5) : null,
                  height: monospace ? 1.4 : null,
                ),
              ),
            ),
          ),
          IconButton(
            tooltip: 'Copy ${what.toLowerCase()}',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.copy_rounded, size: 16),
            onPressed: () => ConnectAi._copy(text, what),
          ),
        ],
      ),
    );
  }
}
