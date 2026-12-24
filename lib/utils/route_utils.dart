import 'package:flutter/material.dart';

/// Leaves the current route, running [onLeft] only if it actually goes.
/// [Navigator.maybePop] can't tell, since a guard that refuses also counts as
/// handled.
void popThen(BuildContext context, VoidCallback onLeft) {
  final route = ModalRoute.of(context);
  if (route == null) return;
  route.popped.then((_) => onLeft());
  Navigator.maybePop(context);
}
