import '../utils/design_constants.dart';
import 'package:flutter/material.dart';

/// Who is signed in, with sign-out; guests get a "Sign in" button. Knows
/// nothing about Firebase, so tests can build it.
class AccountButton extends StatelessWidget {
  const AccountButton.signedIn({
    super.key,
    required String this.name,
    this.email,
    this.onProfile,
    this.onAvailability,
    required VoidCallback onSignOut,
  }) : onAction = onSignOut;

  const AccountButton.guest({super.key, required VoidCallback onSignIn})
    : name = null,
      email = null,
      onProfile = null,
      onAvailability = null,
      onAction = onSignIn;

  /// Display name, or the email when the account has none. Null for a guest.
  final String? name;
  final String? email;
  final VoidCallback? onProfile;
  final VoidCallback? onAvailability;

  /// Sign out, or for a guest, sign in.
  final VoidCallback onAction;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final text = Theme.of(context).textTheme;
    final name = this.name;
    if (name == null) {
      return TextButton.icon(
        onPressed: onAction,
        icon: const Icon(Icons.login_rounded, size: 18),
        label: const Text('Sign in'),
      );
    }
    // Its own Material: a bar's colour would hide the highlight.
    return Material(
      type: MaterialType.transparency,
      child: PopupMenuButton<String>(
      clipBehavior: Clip.antiAlias,
      borderRadius: AppDesign.pillBorderRadius,
      tooltip: 'Account',
      position: PopupMenuPosition.under,
      onSelected: (value) {
        if (value == 'profile') {
          onProfile?.call();
        } else if (value == 'availability') {
          onAvailability?.call();
        } else {
          onAction();
        }
      },
      itemBuilder:
          (_) => [
            PopupMenuItem(
              enabled: false,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    name,
                    style: text.titleSmall?.copyWith(color: scheme.onSurface),
                  ),
                  if (email != null && email != name)
                    Text(
                      email!,
                      style: text.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            const PopupMenuDivider(),
            if (onProfile != null)
              const PopupMenuItem(
                value: 'profile',
                child: ListTile(
                  leading: Icon(Icons.badge_outlined),
                  title: Text('Profile'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            if (onAvailability != null)
              const PopupMenuItem(
                value: 'availability',
                child: ListTile(
                  leading: Icon(Icons.event_seat_outlined),
                  title: Text('Section availability'),
                  contentPadding: EdgeInsets.zero,
                ),
              ),
            const PopupMenuItem(
              value: 'sign_out',
              child: ListTile(
                leading: Icon(Icons.logout_rounded),
                title: Text('Sign out'),
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ],
      child: Padding(
        padding: const EdgeInsets.all(6),
        child: CircleAvatar(
          radius: 16,
          backgroundColor: scheme.primaryContainer,
          foregroundColor: scheme.onPrimaryContainer,
          child: Text(
            name.trim().isEmpty ? '?' : name.trim()[0].toUpperCase(),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ),
      ),
    ),
    );
  }
}
