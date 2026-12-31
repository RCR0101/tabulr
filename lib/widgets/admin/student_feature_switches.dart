import 'package:flutter/material.dart';
import '../../services/data/campus_service.dart';
import '../../services/data/config_service.dart';
import '../../services/data/student_features.dart';
import '../../utils/design_constants.dart';
import 'switch_section.dart';

class StudentFeatureSwitches extends StatefulWidget {
  const StudentFeatureSwitches({super.key, this.coreAccess, this.onAvailability});
  final ValueChanged<Campus>? onAvailability;

  /// Core platform switches (Registration, Calendar Links, Connect AI)
  /// displayed alongside the feature domains in a unified grid.
  final Widget? coreAccess;

  @override
  State<StudentFeatureSwitches> createState() => _StudentFeatureSwitchesState();
}

class _StudentFeatureSwitchesState extends State<StudentFeatureSwitches> with WatchStudentFeatures {
  Campus _campus = CampusService.currentCampus;

  Widget _groupCard(
    BuildContext context, {
    required String title,
    required IconData icon,
    required List<Widget> children,
    Widget? trailing,
  }) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Material(
      shape: RoundedRectangleBorder(
        side: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.45)),
        borderRadius: AppDesign.innerBorderRadius(context),
      ),
      color: scheme.onSurface.withValues(alpha: 0.03),
      child: Padding(
        padding: const EdgeInsets.all(AppDesign.spacingMd),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(icon, size: 17, color: scheme.primary),
                const SizedBox(width: AppDesign.spacingSm),
                Expanded(
                  child: Text(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700),
                  ),
                ),
                if (trailing != null) trailing,
              ],
            ),
            const SizedBox(height: AppDesign.spacingSm + 2),
            Divider(height: 1, color: AppDesign.dividerColor(context)),
            const SizedBox(height: AppDesign.spacingSm + 4),
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: AppDesign.spacingMd,
              children: children,
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final access = StudentFeatures.instance;
    if (!access.confirmed) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: AppDesign.spacingMd,
        children: [
          if (widget.coreAccess != null)
            _groupCard(
              context,
              title: 'Core access · all campuses',
              icon: Icons.tune_rounded,
              children: [widget.coreAccess!],
            ),
          Text(
            'Waiting for a connection to check the other student settings.',
            style: Theme.of(
              context,
            ).textTheme.bodyMedium?.copyWith(color: AppDesign.muted(context)),
          ),
        ],
      );
    }

    Widget control(StudentFeature feature, String title, IconData icon, String on, String off) {
      final campus = feature.byCampus ? _campus : null;
      final scope = campus?.displayName ?? 'all campuses';
      final parent = switch (feature) {
        StudentFeature.sharing when access.paused(StudentFeature.links) => 'Hosted link access',
        StudentFeature.zip when access.paused(StudentFeature.files) => 'File delivery',
        _ => null,
      };
      return SwitchSection(
        pausedBy: parent,
        key: ValueKey(feature.field(campus?.code)),
        title: title,
        icon: icon,
        off: access.paused(feature, campus?.code),
        onText: on,
        offText: off,
        confirmTitle: 'Turn off $title for $scope?',
        confirmMessage: off,
        subject: '$title ($scope) is',
        setOff:
            (value) => ConfigService().setStudentFeatureOff(feature, value, campus: campus?.code),
      );
    }

    final sharingCard = _groupCard(
      context,
      title: 'Sharing · all campuses',
      icon: Icons.ios_share_rounded,
      children: [
        control(
          StudentFeature.sharing,
          'New shares and updates',
          Icons.ios_share,
          'Students can share timetables and busy hours.',
          'Students cannot create or update shares. Existing links keep their current access. Owners can still revoke them.',
        ),
        control(
          StudentFeature.links,
          'Hosted link access',
          Icons.link,
          'Recipients can open active timetable and Free Time links.',
          'Suspend all hosted timetable and Free Time links, including for admins. New shares also pause. Owners can still revoke links. Copies, embedded plans and calendar feeds are separate.',
        ),
      ],
    );

    final drivesCard = _groupCard(
      context,
      title: 'Acad Drives · all campuses',
      icon: Icons.folder_outlined,
      children: [
        control(
          StudentFeature.zip,
          'Bulk ZIP downloads',
          Icons.folder_zip_outlined,
          'Students can save folders and exam packs.',
          'Student ZIP downloads stop. This leaves individual file access unchanged.',
        ),
        control(
          StudentFeature.files,
          'File delivery',
          Icons.file_open_outlined,
          'Students can open individual files and search their contents.',
          'Pause files, signed links, content search and AI file access for everyone, including admins. Worker changes can take about a minute. Listings, bookmarks and reports remain available.',
        ),
      ],
    );

    final submissionControls = [
      control(
        StudentFeature.driveSubmissions,
        'Drive submissions',
        Icons.add_link,
        'Students can suggest Drive folders.',
        'Pause new Drive submissions. Review and file reporting stay available.',
      ),
      control(
        StudentFeature.chamberSuggestions,
        'Chamber corrections',
        Icons.edit_location_alt_outlined,
        'Students can suggest faculty chamber changes.',
        'Pause new chamber suggestions. The directory and review queue remain available.',
      ),
    ];

    final coreCard =
        widget.coreAccess == null
            ? null
            : _groupCard(
              context,
              title: 'Core access · all campuses',
              icon: Icons.tune_rounded,
              children: [widget.coreAccess!],
            );

    final campusControls = [
      control(
        StudentFeature.seating,
        'Exam seating',
        Icons.event_seat_outlined,
        'Show the current room list for ${_campus.displayName}.',
        'Hide current room assignments from students and calendar feeds. Exam dates remain visible. Check the replacement as an admin before restoring access.',
      ),
      control(
        StudentFeature.updates,
        'Course Updates participation',
        Icons.campaign_outlined,
        'Students with a ${_campus.displayName} account can post and react.',
        'Pause posts, votes and verifications. Students can still read, report and delete their own posts.',
      ),
      control(
        StudentFeature.audit,
        'Degree Audit',
        Icons.school_outlined,
        'Show degree progress and projections for ${_campus.displayName}.',
        'Hide degree conclusions and projections for this campus. Academic records and manual planning remain available.',
      ),
    ];

    final campusChips = Wrap(
      spacing: 6,
      runSpacing: 6,
      children: [
        for (final campus in Campus.values)
          ChoiceChip(
            label: Text(campus.displayName),
            selected: _campus == campus,
            visualDensity: VisualDensity.compact,
            onSelected: (_) => setState(() => _campus = campus),
          ),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final twoCol = constraints.maxWidth >= 760;
        final threeCol = constraints.maxWidth >= 960;
        const gap = AppDesign.spacingMd;

        Widget rowPair(Widget a, Widget b) =>
            twoCol
                ? IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: gap,
                    children: [Expanded(child: a), Expanded(child: b)],
                  ),
                )
                : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: gap,
                  children: [a, b],
                );

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: gap,
          children: [
            if (coreCard != null)
              rowPair(
                coreCard,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: gap,
                  children: [sharingCard, drivesCard],
                ),
              )
            else
              rowPair(sharingCard, drivesCard),
            _groupCard(
              context,
              title: 'Student submissions · all campuses',
              icon: Icons.inbox_outlined,
              children: [
                if (twoCol)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppDesign.spacingLg,
                    children: [for (final item in submissionControls) Expanded(child: item)],
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppDesign.spacingMd,
                    children: submissionControls,
                  ),
              ],
            ),
            _groupCard(
              context,
              title: 'Campus settings · ${_campus.displayName}',
              icon: Icons.location_city_outlined,
              trailing: twoCol ? campusChips : null,
              children: [
                if (!twoCol) campusChips,
                if (widget.onAvailability case final open?)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.event_seat_outlined),
                    title: const Text('Section availability'),
                    subtitle: Text('Manage updaters and visibility for ${_campus.displayName}.'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => open(_campus),
                  ),
                if (threeCol)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: AppDesign.spacingLg,
                    children: [for (final item in campusControls) Expanded(child: item)],
                  )
                else
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: AppDesign.spacingMd,
                    children: campusControls,
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}
