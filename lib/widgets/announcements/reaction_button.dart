import 'package:flutter/material.dart';

class ReactionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final int count;
  final bool isActive;
  final bool secondary;
  final Color activeColor;
  final VoidCallback? onTap;

  const ReactionButton({
    super.key,
    required this.icon,
    required this.label,
    required this.count,
    required this.isActive,
    this.secondary = false,
    required this.activeColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = isActive ? activeColor : scheme.onSurfaceVariant;
    return Semantics(
      selected: isActive,
      child: OutlinedButton.icon(
        onPressed: onTap,
        icon: Icon(icon, size: 16),
        label: Text(count > 0 ? '$label $count' : label),
        style: OutlinedButton.styleFrom(
          foregroundColor: color,
          disabledForegroundColor: color,
          backgroundColor:
              isActive ? activeColor.withValues(alpha: 0.12) : null,
          side: secondary && !isActive
              ? BorderSide.none
              : BorderSide(color: isActive ? activeColor : scheme.outlineVariant),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          minimumSize: const Size(0, 36),
        ),
      ),
    );
  }
}
