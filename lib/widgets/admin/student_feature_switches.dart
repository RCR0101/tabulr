import 'package:flutter/material.dart';
import '../../services/data/campus_service.dart';
import '../../services/data/config_service.dart';
import '../../services/data/student_features.dart';
import '../../utils/design_constants.dart';
import 'switch_section.dart';

class StudentFeatureSwitches extends StatefulWidget {
  const StudentFeatureSwitches({super.key});
  @override
  State<StudentFeatureSwitches> createState() => _StudentFeatureSwitchesState();
}

class _StudentFeatureSwitchesState extends State<StudentFeatureSwitches>
    with WatchStudentFeatures {
  Campus _campus = CampusService.currentCampus;

  @override
  Widget build(BuildContext context) {
    final access = StudentFeatures.instance;
    if (!access.confirmed) {
      return const Text(
        'Waiting for a connection to check the other student settings.',
      );
    }
    Widget heading(String text) =>
        Text(text, style: Theme.of(context).textTheme.titleSmall);
    Widget control(
      StudentFeature feature,
      String title,
      IconData icon,
      String on,
      String off,
    ) {
      final campus = feature.byCampus ? _campus : null;
      final scope = campus?.displayName ?? 'all campuses';
      return SwitchSection(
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
            (value) => ConfigService().setStudentFeatureOff(
              feature,
              value,
              campus: campus?.code,
            ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: AppDesign.spacingMd,
      children: [
        const Divider(height: 1),
        heading('Sharing · all campuses'),
        control(
          StudentFeature.sharing,
          'New shares and updates',
          Icons.ios_share,
          access.paused(StudentFeature.links)
              ? 'Resumes when hosted links are back on.'
              : 'Students can share timetables and busy hours.',
          'Students cannot create or update shares. Existing links keep their current access. Owners can still revoke them.',
        ),
        control(
          StudentFeature.links,
          'Hosted link access',
          Icons.link,
          'Recipients can open active timetable and Free Time links.',
          'Suspend all hosted timetable and Free Time links, including for admins. New shares also pause. Owners can still revoke links. Copies, embedded plans and calendar feeds are separate.',
        ),
        heading('Acad Drives · all campuses'),
        control(
          StudentFeature.zip,
          'Bulk ZIP downloads',
          Icons.folder_zip_outlined,
          access.paused(StudentFeature.files)
              ? 'Resumes when file delivery is back on.'
              : 'Students can save folders and exam packs.',
          'Student ZIP downloads stop. This leaves individual file access unchanged.',
        ),
        control(
          StudentFeature.files,
          'File delivery',
          Icons.file_open_outlined,
          'Students can open individual files and search their contents.',
          'Pause files, signed links, content search and AI file access for everyone, including admins. Worker changes can take about a minute. Listings, bookmarks and reports remain available.',
        ),
        heading('Student submissions · all campuses'),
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
        const Divider(height: 1),
        heading('Campus settings'),
        Wrap(
          spacing: 8,
          children: [
            for (final campus in Campus.values)
              ChoiceChip(
                label: Text(campus.displayName),
                selected: _campus == campus,
                onSelected: (_) => setState(() => _campus = campus),
              ),
          ],
        ),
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
      ],
    );
  }
}
