import '../services/data/profile_service.dart';
import 'package:flutter/material.dart';

import '../services/data/auth_service.dart';
import '../services/data/student_batch.dart';
import '../utils/branch_constants.dart';
import '../utils/design_constants.dart';
import 'app_tools.dart';
import 'common/app_button.dart';
import 'common/empty_state_widget.dart';

/// "Joined 2025", for a year from `clampedStudentBatch`.
String joinedLabel(int? batch) =>
    batch == null
        ? 'Add the year you joined'
        : 'Joined ${curriculumBatchLabels[batch]}';

/// Opens Profile, then runs [onReturn] once the student is back.
Future<void> openProfile(BuildContext context, VoidCallback onReturn) async {
  await AppTools.of(AppTool.profile).pushOn(Navigator.of(context));
  onReturn();
}

/// The degree a page is showing, in one line. It starts as the one saved in
/// Profile; [onChange] lets the student look at another.
class DegreeCard extends StatelessWidget {
  const DegreeCard({
    super.key,
    required this.branches,
    required this.detail,
    required this.onChange,
  });

  final List<String> branches;
  final String detail;
  final VoidCallback onChange;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
      decoration: AppDesign.cardDecoration(context),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(9),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: AppDesign.innerBorderRadius(context),
            ),
            child: Icon(
              Icons.school_outlined,
              size: AppDesign.iconSizeMd,
              color: scheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: AppDesign.spacingSm + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  [for (final b in branches) branchCodeToName[b] ?? b].join(' + '),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                Text(
                  detail,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          AppButton(
            label: 'Change',
            variant: AppButtonVariant.ghost,
            onTap: onChange,
          ),
        ],
      ),
    );
  }
}

/// Shown in place of a page's branch pickers until a degree is saved in
/// Profile, which every page then opens on.
class SetDegreePrompt extends StatelessWidget {
  const SetDegreePrompt({
    super.key,
    required this.onReturn,
    this.onBrowse,
  });

  /// Runs when the student comes back from Profile.
  final VoidCallback onReturn;

  /// Shows the pickers instead, for looking around.
  final VoidCallback? onBrowse;

  /// Guests have no Profile to save to.
  static bool get canSave {
    try {
      return AuthService().userDocId != null;
    } catch (_) {
      return false; // Firebase isn't up: previews and tests
    }
  }

  /// A branch is saved, but Tabulr has no course list for it.
  static String? get _unlisted {
    try {
      return ProfileService().cached.primaryBranch;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) => EmptyStateWidget(
    icon: Icons.school_outlined,
    title: _unlisted == null
        ? 'Set your branch first'
        : 'No course list for $_unlisted yet',
    subtitle: _unlisted == null
        ? 'Save it once in Profile, and every page opens on your degree.'
        : 'Your branch is saved. You can look at another branch meanwhile.',
    actionLabel: 'Open Profile',
    actionIcon: Icons.badge_outlined,
    onAction: () => openProfile(context, onReturn),
    secondaryLabel: onBrowse == null ? null : 'Just pick a branch here',
    onSecondary: onBrowse,
  );
}
