import 'package:flutter/material.dart';
import '../utils/design_constants.dart';
import '../utils/page_info_helper.dart';
import '../widgets/course_guide_widget.dart';

class CourseGuideScreen extends StatelessWidget {
  const CourseGuideScreen({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppDesign.appBar(
          context,
          titleWidget: AppDesign.iconTitle(
            context,
            icon: Icons.menu_book_outlined,
            title: 'Course Guide',
            subtitle: 'CDCs & electives by branch',
          ),
          actions: [
            PageInfoHelper.infoButton(context, PageInfoHelper.courseGuide)
          ],
        ),
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1140),
            child: const Padding(
              padding: EdgeInsets.all(AppDesign.spacingMd),
              child: CourseGuideWidget(),
            ),
          ),
        ),
      );
}
