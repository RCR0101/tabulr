import 'package:flutter/material.dart';

import '../../utils/area_accent.dart';
import '../common/app_dialog.dart';
import '../common/guided_steps.dart';

enum GradeImport { sheet, timetable, compulsory }

/// Every way to fill a record without typing it, best first.
Future<GradeImport?> askHowToImport(BuildContext context) =>
    AppDialog.adaptive<GradeImport>(
      context: context,
      title: 'Import',
      content: Builder(
        builder: (context) {
          final accent = AreaAccent.of(context);
          Widget choice(GradeImport value, IconData icon, String title, String detail) => ChoiceCard(
            title: title,
            detail: detail,
            leading: Icon(icon, color: accent),
            strong: value == GradeImport.sheet,
            onTap: () => Navigator.pop(context, value),
          );
          return Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              choice(
                GradeImport.sheet,
                Icons.picture_as_pdf_outlined,
                'Performance sheet',
                'Every semester and grade at once, from the PDF on ERP',
              ),
              choice(
                GradeImport.timetable,
                Icons.calendar_view_week_outlined,
                'A timetable',
                'Its courses, for you to grade',
              ),
              choice(
                GradeImport.compulsory,
                Icons.school_outlined,
                'Compulsory courses',
                'For your branch and semester',
              ),
            ],
          );
        },
      ),
    );
