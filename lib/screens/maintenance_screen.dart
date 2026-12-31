import '../utils/page_info_helper.dart';
import 'package:flutter/material.dart';
import '../services/ui/toast_service.dart';
import '../widgets/common/app_toast.dart';
import '../utils/design_constants.dart';
import '../widgets/common/app_button.dart';

/// Full-screen "Tabulr is down" state. `MaintenanceGate` decides when to show
/// it.
class MaintenanceScreen extends StatefulWidget {
  final String message;

  /// Invoked when the user taps "Try again". Should re-check the kill switch
  /// and return whether the app is now available.
  final Future<bool> Function() onRetry;

  const MaintenanceScreen({
    super.key,
    required this.message,
    required this.onRetry,
  });

  @override
  State<MaintenanceScreen> createState() => _MaintenanceScreenState();
}

class _MaintenanceScreenState extends State<MaintenanceScreen> {
  bool _checking = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // The app shell, which normally sets up toasts, isn't mounted here.
    AppToast.init(context);
  }

  Future<void> _retry() async {
    if (_checking) return;
    setState(() => _checking = true);
    try {
      final available = await widget.onRetry();
      if (!available && mounted) {
        ToastService.showWarning('Still unavailable. Please check back later.');
      }
    } finally {
      if (mounted) setState(() => _checking = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      body: Center(
        child: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Padding(
              padding: const EdgeInsets.all(AppDesign.spacingXl),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.cloud_off_rounded,
                    size: 64,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(height: AppDesign.spacingLg),
                  Text(
                    RegExp(
                          'maintenance|scheduled|in progress|updating',
                          caseSensitive: false,
                        ).hasMatch(widget.message)
                        ? 'Maintenance in progress'
                        : 'Tabulr is down',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: colors.onSurface,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: AppDesign.spacingSm + 4),
                  Text(
                    widget.message,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                    textAlign: TextAlign.center,
                  ),
                  const SizedBox(height: 28),
                  AppButton(
                    label: _checking ? 'Checking…' : 'Try again',
                    icon: Icons.refresh_rounded,
                    isLoading: _checking,
                    onTap: _checking ? null : _retry,
                  ),
                  TextButton(
                    onPressed:
                        () => PageInfoHelper.show(
                          context,
                          PageInfoHelper.maintenance,
                        ),
                    child: const Text('What can I do?'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
