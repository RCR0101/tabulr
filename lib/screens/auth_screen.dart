import '../widgets/common/app_button_styles.dart';
import '../utils/page_info_helper.dart';
import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import '../services/core/timetable_service.dart';
import '../services/data/auth_service.dart';
import '../services/ui/toast_service.dart';
import '../utils/app_routes.dart';
import '../utils/design_constants.dart';
import '../widgets/disclaimer_widget.dart';
import '../widgets/error_dialog.dart';
import '../widgets/common/tabulr_surface.dart';
import '../widgets/common/tabulr_mark.dart';

class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key, this.signInWithGoogle, this.continueAsGuest});

  final Future<AuthSignInResult> Function()? signInWithGoogle;
  final Future<void> Function()? continueAsGuest;

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

enum _AuthAction { google, guest }

class _AuthScreenState extends State<AuthScreen> {
  final AuthService _authService = AuthService();
  StreamSubscription<void>? _authErrorSubscription;
  _AuthAction? _activeAction;
  bool _guestSaved = false;

  bool get _isLoading => _activeAction != null;

  @override
  void initState() {
    super.initState();
    _authErrorSubscription = _authService.authErrorEvents.listen((_) {
      _showPendingRedirectError();
    });
    _showPendingRedirectError();
    TimetableService.hasGuestTimetables().then((saved) {
      if (mounted && saved) setState(() => _guestSaved = true);
    }).ignore();
  }

  void _showPendingRedirectError() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final error = _authService.takePendingAuthError();
      if (error != null) _showErrorDialog(error.message, translate: false);
    });
  }

  @override
  void dispose() {
    _authErrorSubscription?.cancel();
    super.dispose();
  }

  Future<void> _signInWithGoogle() async {
    if (_isLoading) return;
    setState(() => _activeAction = _AuthAction.google);

    try {
      final result =
          await (widget.signInWithGoogle ?? _authService.signInWithGoogle)();
      switch (result) {
        case AuthSignInResult.signedIn:
          // AuthWrapper completes account setup before showing the app.
          break;
        case AuthSignInResult.cancelled:
          ToastService.showInfo('Sign-in cancelled.');
          break;
        case AuthSignInResult.redirecting:
          // The browser is leaving this page; do not report a cancellation.
          break;
      }
    } catch (e) {
      final message =
          e is AuthFlowException
              ? e.message
              : 'Couldn\'t sign in with Google. Please try again.';
      _showErrorDialog(message, translate: false);
    } finally {
      // On success AuthWrapper navigates away and disposes this screen before
      // the finally runs, so guard the rebuild.
      if (mounted) {
        setState(() => _activeAction = null);
      }
    }
  }

  Future<void> _continueAsGuest() async {
    if (_isLoading) return;
    setState(() => _activeAction = _AuthAction.guest);

    try {
      await (widget.continueAsGuest ?? _authService.signInAsGuest)();
      // Guest mode set, AuthWrapper will handle navigation
    } catch (e) {
      _showErrorDialog('Could not start guest mode. Please try again.');
    } finally {
      if (mounted) {
        setState(() => _activeAction = null);
      }
    }
  }

  void _showErrorDialog(String message, {bool translate = true}) {
    ErrorDialog.show(context, message, translate: translate);
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    // The colour is the Scaffold's, not a box around the scroll content: that box
    // ended where the content did, leaving a different-coloured band below it.
    return Scaffold(
      backgroundColor: scheme.surfaceContainerLowest,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 860;
            final padding = EdgeInsets.symmetric(
              horizontal: wide ? 40 : 14,
              vertical: wide ? 44 : 24,
            );
            return SingleChildScrollView(
              padding: padding,
              // At least the viewport's height, so the content centres
              // vertically and only scrolls when it truly doesn't fit.
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - padding.vertical,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1120),
                    child:
                        wide
                            ? Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                Expanded(child: _buildBrandStory()),
                                const SizedBox(width: 72),
                                SizedBox(width: 420, child: _buildAuthPanel()),
                              ],
                            )
                            : Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                _buildCompactBrand(),
                                const SizedBox(height: 26),
                                _buildAuthPanel(compact: true),
                              ],
                            ),
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _buildBrandStory() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _logo(),
        const SizedBox(height: 42),
        Text(
          'Plan the semester.\nSee the whole week.',
          style: theme.textTheme.displaySmall?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -1.1,
            height: 1.08,
          ),
        ),
        const SizedBox(height: 18),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Text(
            'Make your timetable, track your CGPA, and find exam rooms and past papers.',
            style: theme.textTheme.bodyLarge?.copyWith(
              color: scheme.onSurfaceVariant,
              height: 1.55,
            ),
          ),
        ),
        const SizedBox(height: 34),
        const _SchedulePreview(),
      ],
    ).motionEntry(duration: AppDesign.motionEmphasized);
  }

  Widget _buildCompactBrand() {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _logo(),
        const SizedBox(height: 24),
        Text(
          'Your academic week,\nunder control.',
          style: theme.textTheme.headlineMedium?.copyWith(
            fontWeight: FontWeight.w700,
            letterSpacing: -.7,
            height: 1.12,
          ),
        ),
      ],
    ).motionEntry();
  }

  Widget _logo() {
    return const TabulrWordmark(height: 44);
  }

  Widget _buildAuthPanel({bool compact = false}) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final shared = AppRoutes.pendingShareCode != null;
    final guestLabel =
        shared ? 'Explore without opening this link' : 'Continue as Guest';
    return TabulrSurface(
      level: compact ? TabulrSurfaceLevel.canvas : TabulrSurfaceLevel.raised,
      padding: EdgeInsets.all(compact ? 14 : 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (shared) ...[
            _sharedLinkNotice(),
          ] else ...[
            Text(
              'Continue to Tabulr',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
                letterSpacing: -.45,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Sign in to save your work, or look around as a guest.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 22),
          Semantics(
            label: 'Sign in with Google',
            button: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: FilledButton.icon(
                key: const ValueKey('google-sign-in-button'),
                onPressed: _isLoading ? null : _signInWithGoogle,
                style: AppButtonStyles.barAction,
                icon:
                    _activeAction == _AuthAction.google
                        ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                        : const Icon(Icons.login_rounded),
                label: Text(
                  _activeAction == _AuthAction.google
                      ? 'Signing in…'
                      : 'Sign in with Google',
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 22),
          Row(
            children: [
              Expanded(child: Divider(color: scheme.outlineVariant)),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 200),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Text(
                    'or continue locally',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
              Expanded(child: Divider(color: scheme.outlineVariant)),
            ],
          ),
          const SizedBox(height: 22),
          Semantics(
            label: guestLabel,
            button: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 52),
              child: OutlinedButton.icon(
                key: const ValueKey('guest-sign-in-button'),
                onPressed: _isLoading ? null : _continueAsGuest,
                style: AppButtonStyles.barAction,
                icon:
                    _activeAction == _AuthAction.guest
                        ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                        : const Icon(Icons.person_outline_rounded),
                label: Text(
                  _activeAction == _AuthAction.guest
                      ? 'Opening Tabulr…'
                      : guestLabel,
                  style: const TextStyle(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          GuestModeDisclaimerWidget(
            customText:
                _guestSaved && !shared
                    ? 'Your guest timetable is still saved in this browser. '
                        'Continue as Guest to open it.'
                    : null,
          ),
          TextButton.icon(
            onPressed:
                () => PageInfoHelper.show(context, PageInfoHelper.signIn),
            icon: const Icon(Icons.help_outline, size: 17),
            label: const Text('What gets saved?'),
          ),
          if (!shared) ...[
            const SizedBox(height: 24),
            Text(
              'YOUR WORKSPACE INCLUDES',
              style: theme.textTheme.labelSmall?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.05,
              ),
            ),
            const SizedBox(height: 12),
            _valueRow(
              Icons.view_week_outlined,
              'Timetables and weekly planning',
            ),
            _valueRow(Icons.school_outlined, 'Grades and degree progress'),
            _valueRow(Icons.event_seat_outlined, 'Exams and campus resources'),
          ],
        ],
      ),
    ).motionEntry(
      duration: AppDesign.motionEmphasized,
      delay: const Duration(milliseconds: 100),
    );
  }

  /// Shown when a `/s/<code>` link was opened: it needs a sign-in, so
  /// skipping that loses it.
  Widget _sharedLinkNotice() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Container(
      key: const ValueKey('shared-link-notice'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.55),
        borderRadius: AppDesign.cardBorderRadius(context),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.35)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.group_add_outlined, color: scheme.primary),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Sign in to open this timetable',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Sign in with Google to add it to your '
                  "timetables. Guest mode can't open shared timetables.",
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurface.withValues(alpha: 0.8),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _valueRow(IconData icon, String label) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 19, color: scheme.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(label, style: theme.textTheme.bodyMedium)),
        ],
      ),
    );
  }
}

/// How full the example week is. Picked at random per visit, so the card
/// shows the range of weeks the app plans rather than one fixed picture.
enum _WeekLoad {
  lite('Lite load', 1, 2),
  balanced('Balanced load', 2, 3),
  heavy('Heavy load', 4, 5);

  const _WeekLoad(this.label, this.minClasses, this.maxClasses);
  final String label;
  final int minClasses;
  final int maxClasses;
}

class _SchedulePreview extends StatefulWidget {
  const _SchedulePreview();

  @override
  State<_SchedulePreview> createState() => _SchedulePreviewState();
}

class _SchedulePreviewState extends State<_SchedulePreview> {
  final _random = Random();
  late final _WeekLoad _load =
      _WeekLoad.values[_random.nextInt(_WeekLoad.values.length)];

  /// Per day, each class as (left, width) fractions of the track, one slot per
  /// class so they never overlap.
  late final List<List<(double, double)>> _days = [
    for (var day = 0; day < 5; day++) _day(),
  ];

  List<(double, double)> _day() {
    final count =
        _load.minClasses +
        _random.nextInt(_load.maxClasses - _load.minClasses + 1);
    final slot = 1 / count;
    return [
      for (var i = 0; i < count; i++)
        () {
          final width = min(slot * .8, .1 + _random.nextDouble() * .08);
          return (i * slot + _random.nextDouble() * (slot - width), width);
        }(),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    const days = ['M', 'T', 'W', 'T', 'F'];

    return Semantics(
      label: 'Example weekly timetable, ${_load.label.toLowerCase()}',
      image: true,
      child: TabulrSurface(
        padding: const EdgeInsets.all(18),
        child: Column(
          children: [
            Row(
              children: [
                Text(
                  'WEEK 04',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 1.1,
                  ),
                ),
                const Spacer(),
                Text(
                  _load.label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: switch (_load) {
                      _WeekLoad.lite => AppDesign.success(context),
                      _WeekLoad.balanced => AppDesign.info(context),
                      _WeekLoad.heavy => AppDesign.warning(context),
                    },
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            for (var index = 0; index < days.length; index++)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 5),
                child: Row(
                  children: [
                    SizedBox(
                      width: 22,
                      child: Text(
                        days[index],
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Expanded(
                      child: SizedBox(
                        height: 24,
                        child: LayoutBuilder(
                          builder: (context, constraints) {
                            final width = constraints.maxWidth;
                            return Stack(
                              children: [
                                Positioned.fill(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      color: scheme.surfaceContainer,
                                      borderRadius: AppDesign.borderRadiusXs,
                                    ),
                                  ),
                                ),
                                for (
                                  var slot = 0;
                                  slot < _days[index].length;
                                  slot++
                                )
                                  Positioned(
                                    left: width * _days[index][slot].$1,
                                    width: width * _days[index][slot].$2,
                                    top: 2,
                                    bottom: 2,
                                    child: DecoratedBox(
                                      decoration: BoxDecoration(
                                        color: AppDesign.timetableColors(
                                          context,
                                        )[(index + slot) %
                                            6].withValues(alpha: .82),
                                        borderRadius: AppDesign.borderRadiusXs,
                                      ),
                                    ),
                                  ),
                              ],
                            );
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
