import 'package:flutter/material.dart';

/// Who is signed in, with the way out, in the shell's top bar.
///
/// Guests get a plain "Sign in" button instead: leaving guest mode is how a
/// guest reaches the sign-in page, and a menu with one item would hide it.
/// Knows nothing about Firebase so previews and tests can build it.
class AccountButton extends StatelessWidget {
  const AccountButton.signedIn({
    super.key,
    required String this.name,
    this.email,
    this.onProfile,
    required VoidCallback onSignOut,
  }) : onAction = onSignOut;

  const AccountButton.guest({super.key, required VoidCallback onSignIn})
    : name = null,
      email = null,
      onProfile = null,
      onAction = onSignIn;

  /// Display name, or the email when the account has none. Null for a guest.
  final String? name;
  final String? email;
  final VoidCallback? onProfile;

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
    return PopupMenuButton<String>(
      tooltip: 'Account',
      position: PopupMenuPosition.under,
      onSelected:
          (value) => value == 'profile' ? onProfile?.call() : onAction(),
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
    );
  }
}
